# PulseDesk — Cloud Migration Runbook (Supabase + Container PaaS)

A phased, low-risk path to run PulseDesk in the cloud **without downtime or data loss**. The strategy is deliberately incremental: each phase is independently shippable, reversible, and gated by tests. Nothing here is a big-bang cutover.

Target architecture: **Supabase** (managed Postgres + object Storage + connection pooler) with the FastAPI backend deployed as a **container on a PaaS** (Fly.io, Render, or Railway). The three Flutter apps simply repoint `API_BASE_URL` at the cloud HTTPS URL.

---

## 0. Where we are today (honest assessment)

| Area | Current state | Cloud-ready? |
| --- | --- | --- |
| Database | Async SQLAlchemy; env-driven engine (`build_engine_options`): pooler-safe (no prepared statements + `NullPool`), bounded direct pool, SSL in prod, direct URL for migrations. | ✅ Connectivity done — human ops (backups/PITR/least-privilege) still pending |
| Migrations | Alembic; `lifespan` does *not* auto-create tables (good). | ✅ — run as a deploy step |
| File storage | Lab reports written to local disk `backend/api/uploads/reports/` (`reports.py`), mounted as a Docker volume. | ❌ **Ephemeral on PaaS — must move to object storage** |
| Auth / OTP | Pluggable `SmsSender` (`src/sms.py`): `MockSmsSender` (dev, logs `MOCK SMS`) + `Msg91SmsSender`/`TwilioSmsSender` (real). `generate_and_store_otp` delivers via the configured sender; prod fails fast if `SMS_PROVIDER` is mock/unset. | ✅ **Done** — needs DLT sender ID + template configured before go-live |
| Realtime | Telehealth signaling + ambulance `tracking_hub` keep state **in process memory**. | ⚠️ Works single-instance; breaks on 2+ instances |
| Rate limiting | slowapi with **in-memory** store. | ⚠️ Works single-instance; per-instance limits otherwise |
| CORS | `allow_origins=["*"]` **with** `allow_credentials=True`. | ❌ Invalid + insecure for prod — lock down |
| Secrets | `.env` (gitignored). `JWT_SECRET` enforced in prod. `docker-compose.yml` sets `JWT_SECRET_KEY` but code reads `JWT_SECRET` (**name mismatch**). | ❌ Fix env names; use platform secret store |
| Health checks | `/health` and `/ready` (DB ping) already exist. | ✅ — wire to the load balancer |
| Observability | Sentry (optional) + JSON logs + correlation IDs + PHI access logging. | ✅ Good foundation |
| Containers | `backend/api/Dockerfile` + `docker-compose.yml` exist. | ✅ — harden for prod |

**Golden rule for "no flaw":** never let a phase depend on state that lives only in one container's memory or local disk. The three things that bite when you scale — local file uploads, in-memory WebSocket rooms, and in-memory rate limiting — are all called out below.

---

## Phase 0 — Pre-flight: stop the bleeding (do before any deploy)

These are prerequisites, not cloud work. Ship them to your current setup first.

1. **Rotate the leaked secrets.** The Supabase Postgres password and Gemini API key were pasted into `backend/api/.env.example` in the working tree. The file has been reverted to placeholders (secrets never entered git history), but the credentials were exposed on disk — **rotate both now**: reset the Supabase database password and regenerate the Gemini key. Move real values only into `.env` (gitignored) / the platform secret store.
2. **Apply the three code fixes** (done in this pass — verify with your local suite):
   - Ambulance tracking WebSocket now authorizes by clinic + patient ownership and is receive-only (was: any valid JWT could subscribe to any trip and spoof messages).
   - `log_audit` is now `async` and awaited consistently (was: a sync `def` with 19 `await` call sites that would `TypeError` if hit).
   - `.env.example` restored to placeholders.
3. **Add secret scanning to CI** (`gitleaks` or `trufflehog`) so this can't recur.
4. **Normalize line endings** — a `.gitattributes` (added) pins LF. Run `git add --renormalize .` once so Linux containers never see stray CRLF/CR.
5. **Fix the `JWT_SECRET` env-name mismatch** in `docker-compose.yml` (it sets `JWT_SECRET_KEY`; the code reads `JWT_SECRET`). A random per-boot key silently invalidates every token on restart.
6. **Verify green:** `DATABASE_URL="sqlite+aiosqlite:///./test.db" pytest` (99 + the 4 new WebSocket auth tests), `flutter analyze` across apps/packages.

---

## Phase 1 — Make it 12-factor & container-clean (no new infra)

1. **Production Dockerfile**: multi-stage, non-root user, pinned base (`python:3.12-slim`), `uvicorn` workers behind the platform's proxy. Do **not** bake secrets; read all config from env. Copy only what's needed; run `alembic upgrade head` as a *release command*, not in `lifespan`.
2. **Lock down CORS**: replace `allow_origins=["*"]` with an env-driven allowlist (`CORS_ORIGINS`) and keep `allow_credentials=True` only against that explicit list (browsers reject `*` + credentials anyway).
3. **Config audit**: one canonical env var per concern; document them (table below). Enforce `ENV=production`, a strong `JWT_SECRET`, and fail fast if required vars are missing.
4. **Health checks**: point the platform's liveness probe at `/health` and readiness at `/ready`.

Deliverable: the same app, containerized, running locally via `docker compose up` with prod-shaped config. No behavior change.

---

## Phase 2 — Externalize state (the "no flaw at scale" phase)

This is the most important phase and the one most teams skip. Do it **before** running more than one instance.

1. **Lab reports → object storage. ✅ Done (Phase 2a).** File writes in `reports.py` now go through a small `StorageBackend` abstraction (`src/storage.py`) with `LocalStorage` (dev default, unchanged) and `SupabaseStorage`/S3 (prod). The opaque stored ref lives in `reports.file_path`: object refs are scheme-prefixed `supabase:<bucket>/<key>`, local refs stay bare paths so **legacy rows keep downloading** via the local backend (no migration required for reads). `get_storage()` is a FastAPI dependency: it *writes* via the configured `STORAGE_BACKEND` and *reads/deletes* by routing on the ref scheme. Downloads **stream through the app** behind the existing auth + clinic-isolation checks — no signed/public URLs, no PHI in logs. Selected via `STORAGE_BACKEND` (`local` default; `supabase`/`s3` in prod, requiring `STORAGE_BUCKET` + `SUPABASE_URL`/`SUPABASE_KEY`, enforced by the prod fail-fast check). *To fully retire local disk in prod, backfill/migrate any existing on-disk files into the bucket; new uploads already go straight to object storage.*
2. **Introduce managed Redis** (Upstash, Supabase's partner, or the PaaS add-on) for:
   - **Rate limiting** — point slowapi at Redis (`storage_uri`) so limits are global, not per-instance.
   - **WebSocket fan-out** (Phase 5) — reserve it now.
   - Optionally OTP challenge / session caching.
3. **Background work**: move SMS/notification sends off the request path into a queue/worker (RQ, Celery, or the platform's cron/worker) so a slow provider can't stall API requests.

---

## Phase 3 — Managed data layer (Supabase, hardened)

### Code — connectivity ✅ Done

`src/database.py` builds the async engine from the environment via a pure,
unit-tested `build_engine_options(database_url, env)`:

- **Two URLs.** The app connects via `DATABASE_URL` → point it at the Supabase
  **pooler** (Supavisor, **6543**) in prod. Migrations use `DIRECT_DATABASE_URL`
  → the **direct** connection (**5432**); it falls back to `DATABASE_URL` so dev
  is unaffected. `alembic/env.py` uses the direct URL. **Never migrate through
  the pooler.**
- **Pooler-safe (the key footgun).** When pooled (`DB_POOLED=true`, or auto-detected
  from `:6543`/`pooler.supabase.com`), prepared statements are disabled in both
  asyncpg (`statement_cache_size=0`) **and** the SQLAlchemy asyncpg adapter
  (`prepared_statement_cache_size=0`), with **`NullPool`** so Supavisor owns
  pooling. This prevents the intermittent `prepared statement "__asyncpg_..."
  does not exist` failures that transaction pooling otherwise causes.
- **Direct pool.** A non-pooled Postgres connection uses a bounded pool:
  `DB_POOL_SIZE` (5) / `DB_MAX_OVERFLOW` (10) / `DB_POOL_TIMEOUT` (30) /
  `pool_pre_ping` / `DB_POOL_RECYCLE` (300).
- **SSL.** On by default in production for Postgres (asyncpg SSL context via
  `DB_SSL`); startup **fails fast** if `ENV=production` + Postgres + `DB_SSL`
  explicitly disabled. SQLite gets **none** of these options — local dev is
  unchanged and needs no new env vars.

**Decision:** with transaction pooling, `NullPool` is the safe default (let
Supavisor pool). Use the direct 5432 connection + a bounded SQLAlchemy pool only
for long-lived single-instance workloads or migrations.

### Human ops checklist (Supabase dashboard / infra — NOT done by code)

These must be performed by a human in the Supabase console / infra and verified;
nothing here is automated by this repo:

- [ ] **Backups + PITR:** enable automated daily backups **and** Point-In-Time
  Recovery. **Rehearse a restore** into a scratch project — an untested backup is
  not a backup. Record RPO/RTO.
- [ ] **Separate environments:** distinct Supabase projects (or at least
  databases) for `staging` and `production`. Never run an unproven migration
  against prod first.
- [ ] **Least privilege:** create an application DB role scoped to the schema
  (not the Supabase superuser) for `DATABASE_URL`; keep the superuser only for
  migrations if strictly required.
- [ ] **Record connection strings:** app → pooler (6543) as `DATABASE_URL`;
  migrations → direct (5432) as `DIRECT_DATABASE_URL`. Store both in the platform
  secret store, never in git.

---

## Phase 4 — Deploy the backend, single instance (lowest ops)

Start with **one instance** to sidestep the in-memory realtime/rate-limit issue while everything else stabilizes.

1. **Pick the PaaS** (all support Docker + WebSockets):
   - **Fly.io** — native, persistent WebSockets, regions close to India (e.g. `bom`/Mumbai), simple secrets. Great default here.
   - **Render** — easiest UX, managed WebSockets, built-in health checks and preview envs.
   - **Railway** — fastest to stand up; good for staging.
2. **Wire secrets** via the platform store: `DATABASE_URL` (Supavisor URL), `JWT_SECRET`, `GEMINI_API_KEY`, `STRIPE_*`, `SMS_*`, `CORS_ORIGINS`, `ENV=production`, `SENTRY_DSN`.
3. **Real SMS/OTP provider ✅ Done.** OTP delivery goes through a pluggable `SmsSender` (`src/sms.py`): `MockSmsSender` (dev/test, logs `MOCK SMS`) and `Msg91SmsSender` (India-first, primary) / `TwilioSmsSender`, selected by `SMS_PROVIDER` and injected as a FastAPI dependency. `generate_and_store_otp` sends after storing; a provider failure returns a single generic error (no OTP/enumeration leak). Prod fails fast if `SMS_PROVIDER` is `mock`/unset or a provider's keys are missing. **Operational prerequisite:** MSG91 needs a **DLT-registered sender ID + approved OTP template** (the template variable, default `OTP`, carries the code) — configure `MSG91_AUTH_KEY`/`MSG91_SENDER_ID`/`MSG91_TEMPLATE_ID` before go-live.
4. **Migrations as a gated release step**: `alembic upgrade head` runs on deploy, before traffic shifts, against the direct (5432) connection.
5. **Point the apps**: set each Flutter app's `.env` `API_BASE_URL` to the HTTPS cloud URL. Rebuild.
6. **Smoke test in staging** end-to-end: OTP login → book ambulance → assign → advance lifecycle → invoice → Stripe test pay → live tracking (WS). Then promote to prod.

Rollback: keep the previous image; PaaS instant-rollback + a no-op migration downgrade path.

---

## Phase 5 — Scale-out hardening (only when you need >1 instance)

1. **WebSockets across instances**: replace the in-memory `tracking_hub` and telehealth signaling hub with **Redis pub/sub** fan-out (publish location/status to a channel; each instance relays to its local sockets), *or* offload realtime to **Supabase Realtime**/Ably/Pusher. This is the prerequisite for horizontal scale — a subscriber on instance A must receive a ping that lands on instance B.
2. **Rate limiting on Redis** (from Phase 2) so limits are global.
3. **Enable autoscaling** / 2+ instances behind the load balancer with `/ready` gating and rolling deploys. Add sticky sessions only if a component still needs affinity.
4. **CDN** in front of object-store report downloads.

---

## Phase 6 — Production operations & PHI compliance

- **Observability**: Sentry (already wired) + centralized logs (platform or Grafana/Loki) + uptime checks on `/health` + DB metrics + alerts on error rate, latency, and pool saturation. Keep phone-number masking (already present) — no PHI in logs.
- **CI/CD**: GitHub Actions (the repo already has `flutter.yml` + `backend.yml`) → build image → run pytest + `pip-audit` → deploy to **staging** → manual promote to **prod**; migrations as a gated job with a documented rollback trigger (see the `deploy-checklist` skill).
- **Security**: secret rotation schedule, TLS everywhere, least-privilege DB role, encrypted backups, dependency scanning, and a pass on the `security-review` skill before go-live.
- **DR**: PITR + periodic restore drills; define RPO/RTO. For PHI, confirm data residency (Supabase region) and retention/deletion policies — the `retention_policies` / `deletion_requests` models already exist to back this.

---

## Environment variables (single source of truth)

| Var | Phase | Notes |
| --- | --- | --- |
| `DATABASE_URL` | 3 | App DB URL → Supavisor **pooled** (6543) in prod. SSL enforced. |
| `DIRECT_DATABASE_URL` | 3 | Direct (5432) URL for Alembic migrations. Falls back to `DATABASE_URL` (dev). |
| `DB_POOLED` | 3 | `true` forces pooler-safe mode (auto-detected for `:6543`/`pooler.supabase.com`). |
| `DB_SSL` | 3 | DB TLS. On by default in prod; `disable` rejected in prod for Postgres. |
| `DB_POOL_SIZE` / `DB_MAX_OVERFLOW` / `DB_POOL_TIMEOUT` / `DB_POOL_RECYCLE` | 3 | Bounded pool sizing for a **direct** Postgres connection (defaults 5/10/30/300). |
| `JWT_SECRET` | 0 | Strong 32-byte secret in the platform store. Fix the `JWT_SECRET_KEY` mismatch in compose. |
| `ENV` | 1 | `production` disables mock OTP + `123456`. |
| `CORS_ORIGINS` | 1 | Explicit comma-separated allowlist. |
| `REDIS_URL` | 2 | Rate limiting now; WS fan-out in Phase 5. |
| `STORAGE_BACKEND` | 2a | `local` (default, dev) or `supabase`/`s3` (prod). Selects the report file backend. |
| `STORAGE_BUCKET` | 2a | Object-storage bucket name. Required when `STORAGE_BACKEND != local`. |
| `SUPABASE_URL` / `SUPABASE_KEY` | 2a | Supabase project URL + service key for object storage. Required when `STORAGE_BACKEND != local`. |
| `SMS_PROVIDER` | 4 | `mock` (dev) / `msg91` / `twilio`. Prod refuses to start on `mock`. |
| `MSG91_AUTH_KEY` / `MSG91_SENDER_ID` / `MSG91_TEMPLATE_ID` | 4 | Required when `SMS_PROVIDER=msg91` (DLT sender ID + approved template). |
| `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN` / `TWILIO_FROM` | 4 | Required when `SMS_PROVIDER=twilio`. |
| `GEMINI_API_KEY`, `STRIPE_*`, `SENTRY_DSN` | 4 | Rotate the leaked Gemini key first. |

---

## Do-this-first checklist (the first PR)

- [ ] Rotate Supabase password + Gemini key; confirm `.env.example` has only placeholders.
- [ ] Run `git add --renormalize .` (with the new `.gitattributes`) and verify the suite stays green.
- [ ] Fix `JWT_SECRET` name in `docker-compose.yml`; lock down CORS via `CORS_ORIGINS`.
- [ ] Add `gitleaks` to CI.
- [ ] Confirm the three code fixes pass locally: `pytest` (incl. the 4 new WS auth tests) + `flutter analyze`.

Once these are green, Phase 1 (production Dockerfile) is the natural next step.
