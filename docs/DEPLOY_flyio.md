# Deploying PulseDesk to Fly.io (single instance, Mumbai)

Phase 4 of `docs/CLOUD_MIGRATION_RUNBOOK.md`. This is the **human** runbook — the
repo ships the artifacts ([backend/api/fly.toml](../backend/api/fly.toml),
[backend/api/Dockerfile](../backend/api/Dockerfile),
[scripts/smoke_test.sh](../scripts/smoke_test.sh)); **you** run every `fly`
command on your own account. Nothing here is executed automatically.

> ### ⚠️ Single instance only
> The telehealth signaling hub, ambulance `/v1/ambulance/track/{id}/ws` rooms,
> and the slowapi rate limiter keep state **in process memory**. Running more
> than one machine (or `WEB_CONCURRENCY > 1`) breaks them. `fly.toml` pins
> `min = max = 1` machine and `WEB_CONCURRENCY = 1`. **Do not scale out** until
> Phase 2b (Redis rate limiting) + Phase 5 (Redis WebSocket fan-out) are done.

---

## 0. Prerequisites

- Phase 3 human ops done or in progress: Supabase **backups + PITR**, a
  **restore drill**, separate **staging/prod** projects, a **least-privilege**
  app DB role. See the runbook's Phase 3 checklist.
- India **DLT** for SMS: registered sender ID + approved OTP template (needed for
  real prod OTP; staging can defer using `DEBUG_OTP_MODE=True`).

Install and log in:

```bash
# macOS/Linux
curl -L https://fly.io/install.sh | sh
# Windows (PowerShell): iwr https://fly.io/install.ps1 -useb | iex

fly version
fly auth login
```

Create **two** apps (no deploy yet):

```bash
fly apps create pulsedesk-staging
fly apps create pulsedesk-prod
```

`backend/api/fly.toml` defaults to `pulsedesk-staging`; production is targeted
with `-a pulsedesk-prod` on each command.

---

## 1. Secrets (`fly secrets set` — never commit values)

Set these **per app** (run once for `pulsedesk-staging`, once with
`-a pulsedesk-prod`). Secrets are injected into both the running machine **and**
the `release_command` machine. `WEB_CONCURRENCY` is already in `fly.toml` (not a
secret).

Run from `backend/api/` so Fly picks up this app's `fly.toml`:

```bash
cd backend/api

# ── Core ──────────────────────────────────────────────────────────────────────
fly secrets set -a pulsedesk-staging \
  ENV=production \
  JWT_SECRET='<openssl rand -hex 32>' \
  CORS_ORIGINS='https://admin.yourdomain.com'          # web origins allowed to call the API

# ── Database (Supabase) ───────────────────────────────────────────────────────
#   App  -> transaction POOLER (Supavisor, 6543)
#   Migr -> DIRECT connection (5432)   [release_command uses this]
fly secrets set -a pulsedesk-staging \
  DATABASE_URL='postgresql://<user>:<pass>@<host>.pooler.supabase.com:6543/postgres' \
  DIRECT_DATABASE_URL='postgresql://<user>:<pass>@<host>:5432/postgres' \
  DB_POOLED=true \
  DB_SSL=require

# ── Object storage (report files) ─────────────────────────────────────────────
fly secrets set -a pulsedesk-staging \
  STORAGE_BACKEND=supabase \
  STORAGE_BUCKET='<staging-reports-bucket>' \
  SUPABASE_URL='https://<project>.supabase.co' \
  SUPABASE_KEY='<service-role-key>'

# ── SMS / OTP ─────────────────────────────────────────────────────────────────
fly secrets set -a pulsedesk-staging \
  SMS_PROVIDER=msg91 \
  MSG91_AUTH_KEY='<msg91-auth-key>' \
  MSG91_SENDER_ID='<DLT-sender-id>' \
  MSG91_TEMPLATE_ID='<DLT-approved-template-id>'

# ── Payments / AI / Observability ─────────────────────────────────────────────
fly secrets set -a pulsedesk-staging \
  STRIPE_SECRET_KEY='<sk_...>' \
  STRIPE_PUBLISHABLE_KEY='<pk_...>' \
  STRIPE_WEBHOOK_SECRET='<whsec_...>' \
  GEMINI_API_KEY='<gemini-key>' \
  SENTRY_DSN='<sentry-dsn>'            # optional but recommended

# ── STAGING ONLY (temporary): return dev_otp so login works without DLT ───────
fly secrets set -a pulsedesk-staging DEBUG_OTP_MODE=True
```

| Secret | Purpose |
| --- | --- |
| `ENV=production` | Enables prod behavior + startup fail-fast validation |
| `JWT_SECRET` | JWT signing key (`openssl rand -hex 32`) |
| `CORS_ORIGINS` | Comma-separated allowlist of web origins that may call the API |
| `DATABASE_URL` | App DB — Supabase **pooler** (6543); pooler-safe engine (no prepared statements, NullPool) |
| `DIRECT_DATABASE_URL` | **Direct** DB (5432) used by `alembic upgrade head` in the release step |
| `DB_POOLED=true` | Forces pooler-safe mode for the app connection |
| `DB_SSL=require` | Enforce TLS to the DB (also on by default in prod) |
| `STORAGE_BACKEND=supabase` | Report files go to object storage (survive redeploys) |
| `STORAGE_BUCKET` | Object-storage bucket name |
| `SUPABASE_URL` / `SUPABASE_KEY` | Supabase project URL + service key for storage |
| `SMS_PROVIDER=msg91` | Real OTP delivery (mock is rejected in prod) |
| `MSG91_AUTH_KEY` / `MSG91_SENDER_ID` / `MSG91_TEMPLATE_ID` | MSG91 auth + DLT sender/template |
| `STRIPE_SECRET_KEY` / `STRIPE_PUBLISHABLE_KEY` / `STRIPE_WEBHOOK_SECRET` | Payments |
| `GEMINI_API_KEY` | AI scribe / report interpretation |
| `SENTRY_DSN` | Error tracking (optional) |
| `DEBUG_OTP_MODE=True` | **Staging only, temporary.** Returns `dev_otp` in the OTP response. **Must be UNSET in production.** |

> **Never** set `DEBUG_OTP_MODE` on `pulsedesk-prod`. If it was ever set, remove
> it: `fly secrets unset -a pulsedesk-prod DEBUG_OTP_MODE`.

---

## 2. Deploy — staging first, then prod

The `release_command` (`/app/docker-entrypoint.sh release` → `alembic upgrade
head`) runs automatically **before** traffic shifts, against
`DIRECT_DATABASE_URL` (5432). Ensure that direct endpoint is reachable from Fly
(Supabase direct connections are public over SSL).

```bash
cd backend/api

# 2a. STAGING
fly deploy                              # builds Dockerfile, runs release migrations, boots 1 machine in bom
fly status                              # confirm 1 machine, health checks passing

# 2b. Verify staging (see §3). Only proceed when green.

# 2c. PRODUCTION
fly deploy -a pulsedesk-prod
fly status -a pulsedesk-prod
```

If the `release_command` fails (e.g. a bad migration), the deploy aborts and the
**old** version keeps serving — fix forward or roll back (§4).

---

## 3. Smoke test

```bash
# Staging — full OTP login via dev_otp (DEBUG_OTP_MODE=True on staging):
scripts/smoke_test.sh https://pulsedesk-staging.fly.dev --full

# Production — health/readiness + side-effect-free auth reachability (no SMS, no data):
scripts/smoke_test.sh https://pulsedesk-prod.fly.dev
```

The script asserts `GET /health = ok`, `GET /ready = ready` (real DB ping — 503
if the DB is unreachable), and exercises the OTP endpoint. `--full` registers a
throwaway doctor and completes login using the returned `dev_otp`; it will FAIL
loudly if `dev_otp` is absent (i.e. if `DEBUG_OTP_MODE` is not set) — which is
exactly what you want in prod.

Manual end-to-end (staging): OTP login → book ambulance → assign → advance
lifecycle → invoice → Stripe test pay → live tracking (WS).

---

## 4. Rollback

```bash
fly releases -a pulsedesk-prod                 # list versions
fly releases rollback -a pulsedesk-prod        # revert to the previous release
# or pin a specific prior image:
fly deploy -a pulsedesk-prod --image <registry.fly.io/pulsedesk-prod@sha256:...>
```

- Keep migrations **backward-compatible** (additive) so rolling the app back
  does not require a schema downgrade.
- If a release included a breaking migration, run the matching Alembic
  **downgrade** against `DIRECT_DATABASE_URL` before/after rolling back the app:
  `fly ssh console -a pulsedesk-prod -C "alembic downgrade -1"` (only if the
  downgrade is defined and safe). Prefer forward fixes.

---

## 5. Point the apps at the deployed API

For each Flutter app, set the backend URL and rebuild:

```env
# apps/doctor_app/.env  and  apps/patient_app/.env  (and admin_app if applicable)
API_BASE_URL="https://pulsedesk-prod.fly.dev"
```

```bash
cd apps/doctor_app  && flutter pub get && flutter build apk   # or ipa / web
cd apps/patient_app && flutter pub get && flutter build apk
```

Use the **staging** URL in staging builds. Mobile clients don't send an
`Origin`, so CORS doesn't gate them, but `CORS_ORIGINS` is still required by the
prod fail-fast check (set it to your web origins).

---

## 6. Staging vs production

| | Staging (`pulsedesk-staging`) | Production (`pulsedesk-prod`) |
| --- | --- | --- |
| `ENV` | `production` | `production` |
| Backends | Real (separate Supabase project + bucket, separate DB) | Real |
| `DEBUG_OTP_MODE` | `True` (temporary — verify login without DLT) | **UNSET** |
| SMS / DLT | May use a test template; can defer DLT | DLT sender + template **approved** |
| Data | Disposable | Real PHI — backups/PITR mandatory |

Staging mirrors prod config so a green staging deploy is a real signal. Use a
**separate Supabase project/bucket** for staging so smoke-test data never
touches production PHI.

---

## 7. Go-live checklist

- [ ] All prod secrets set (§1); `DEBUG_OTP_MODE` **unset** on prod.
- [ ] MSG91 **DLT** sender ID + OTP template approved.
- [ ] Supabase **backups + PITR** on; **restore drill** rehearsed (Phase 3 ops).
- [ ] Least-privilege app DB role in use for `DATABASE_URL`; migrations use the
      direct URL.
- [ ] Staging deploy + `smoke_test.sh --full` **passed**; manual E2E passed.
- [ ] `fly status` shows exactly **1** machine in `bom`, health checks green.
- [ ] Rollback rehearsed on staging (`fly releases rollback`).
- [ ] Flutter apps repointed to the prod URL and rebuilt.
- [ ] Sentry receiving events; `/health` + `/ready` wired to alerting.

> Scaling past one instance is **blocked** until Phase 2b (Redis rate limiting)
> and Phase 5 (Redis WebSocket fan-out). Until then: 1 machine, `WEB_CONCURRENCY=1`.
