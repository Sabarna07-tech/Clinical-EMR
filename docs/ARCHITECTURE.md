# PulseDesk — Architecture

A ten-minute orientation for a new engineer. It covers how the pieces fit
together and where to look for each concern. It deliberately does **not**
duplicate operational detail: for deployment see
[`DEPLOY_flyio.md`](DEPLOY_flyio.md) and
[`CLOUD_MIGRATION_RUNBOOK.md`](CLOUD_MIGRATION_RUNBOOK.md); for what is built and
what isn't, see [`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md).

---

## 1. Monorepo layout

```
clinic_emr/
├── apps/                 # Three Flutter clients
│   ├── doctor_app/       # The EMR. Pubspec name is `clinic_emr` (not doctor_app).
│   ├── patient_app/      # Patient-facing: OTP login, records, ambulance, telehealth
│   └── admin_app/        # Admin console (no service layer yet — see §7)
├── packages/             # Shared Dart packages, consumed via path: deps
│   ├── domain/           # clinic_domain — plain models, no I/O
│   ├── local_cache/      # clinic_local_cache — SQLite wrapper + migrations
│   ├── ui_widgets/       # clinic_ui_widgets — theme tokens, shared widgets
│   └── api_client/       # clinic_api_client — authenticated HTTP client (§3)
├── backend/
│   ├── api/              # The FastAPI application. Everything below lives here.
│   └── ai-service/       # Optional standalone AI proxy. Unauthenticated (§6).
└── docs/                 # This doc, runbooks, and docs/prompts/ (process archive)
```

The three apps do not depend on each other. They share code only through
`packages/`. A change to a package must keep every app green.

---

## 2. Backend shape: routers ↔ models ↔ schemas

The FastAPI app is a flat, conventional three-layer split under
`backend/api/src/`:

| Layer | File(s) | Role |
|---|---|---|
| **Routers** | `routers/*.py` | One module per domain; owns HTTP + authorization |
| **Models** | `models.py`, `hospital_models.py`, `ambulance_models.py` | SQLAlchemy ORM tables |
| **Schemas** | `schemas.py`, `hospital_schemas.py`, `ambulance_schemas.py` | Pydantic request/response contracts |

Cross-cutting modules sit alongside: `security.py` (JWT, hashing, rate limiter,
dependency guards), `database.py` (engine + URL coercion, §4), `storage.py`
(report files, §4), `sms.py` (OTP delivery), `audit.py`, `permissions.py`,
`drug_interactions.py`, `seed.py`.

Every router is mounted under a `/v1/...` prefix in `main.py` — `auth`,
`doctors`, `patients`, `vitals`, `records`, `reminders`, `staff`, `visits`,
`appointments`, `prescriptions`, `reports`, `notifications`, `billing` (as
`/v1/invoices`), `ai`, `medicines`, `diagnoses`, `clinical_safety` (as
`/v1/safety`), `audit_log`, `telehealth` (as `/v1/teleconsult`), `ambulance` —
plus the `routers/admin/` sub-package under `/v1/admin`.

**Finding the code for a feature:** start at the router matching the URL prefix.
It will name its schema and model. That is the whole map.

---

## 3. Auth and the request flow

### Logging in — OTP, never passwords

There are no passwords. Both staff and patients authenticate by one-time code:

1. `POST /v1/auth/request-otp` (staff) or `/v1/auth/patient/request-otp`.
   A 6-digit code is hashed (bcrypt) into an `OtpChallenge` row, valid **5
   minutes**, and delivered by the configured `SMS_PROVIDER` (`mock` in dev).
2. `POST /v1/auth/verify-otp` (or `/v1/auth/patient/verify-otp`) exchanges the
   code for tokens. Five wrong attempts lock the challenge (`429`); requesting a
   new OTP is always a valid recovery path and resets the counter.

Two anti-enumeration properties are load-bearing, so don't "simplify" them away:

- Login `request-otp` returns an **identical response** whether or not the phone
  is registered. It never reveals account existence.
- For patients, whether a profile must still be created is disclosed **only
  after** the OTP is verified (*reveal-after-verify*). An unregistered but
  verified phone receives a short-lived, scoped `registration_token` (10 min,
  `scope=patient_registration`) that authorizes **only** `patient/register` for
  that exact phone — it carries no `sub`/`clinic_id` and is not a session token.

### Staying logged in — the 15-minute access token

| Token | Lifetime | Notes |
|---|---|---|
| Access (`type=access`) | **15 minutes** | HS256; carries `sub`, `sub_type`, `clinic_id`, `jti` |
| Refresh (`type=refresh`) | **7 days** | Hashed row in `refresh_tokens`; **rotated** on use |
| Registration (`type=registration`) | 10 minutes | Scoped to one phone; not a session |

`POST /v1/auth/refresh` issues a new access **and** a new refresh token, and
revokes the old one by blacklisting its `jti` (`token_blacklist`, checked on
every decode). **Rotation is why refresh must be single-flight on the client** —
two concurrent refreshes would present the same now-revoked token and the second
would fail, logging the user out spuriously.

Clients never see this. `packages/api_client` wraps `http.Client`:

```
request → attach Bearer → send
                            │
                            ├─ 200/4xx  → return to caller
                            └─ 401      → single-flight POST /v1/auth/refresh
                                            ├─ ok   → persist rotated tokens,
                                            │         retry the request ONCE
                                            └─ fail → clear tokens,
                                                      onSessionExpired() → login
```

Exactly one retry: a second `401` is returned to the caller, so there is no retry
loop. Bodies that can't be replayed (multipart streams are consumed on send) go
through `sendRetryable(client, factory)`, which rebuilds the request per attempt.
The package is app-agnostic — base URL and logger are injected — and each app
owns a `sharedAuthHttpClient` singleton in its `lib/core/api_client.dart`.

`api_auth_repository` in each app deliberately stays on a plain client: it *is*
the thing that calls `/refresh`, so routing it through the client would recurse.

### Multi-tenancy

Almost every table carries a `clinic_id`, and the JWT carries the caller's.
Isolation is enforced in the routers, with `security.verify_patient_access()` as
the shared guard: a `patient` token may only touch its own `sub`; a `staff` token
may only touch rows in its own `clinic_id`. `tests/test_multi_tenant_access.py`
exists to keep this honest — cross-clinic reads must 403, not 404-by-accident.

---

## 4. Data and storage

**Migrations.** Alembic owns the schema (`backend/api/alembic/`). There is no
`create_all` in the app path. Migrations run over the **direct** connection, not
the pooler, because DDL and prepared statements don't survive transaction
pooling; `alembic/env.py` uses `DIRECT_DATABASE_URL`, which falls back to
`DATABASE_URL` so local dev is unaffected.

**Pooler vs direct.** `database.py` coerces the URL to an async driver
(`postgresql://` → `postgresql+asyncpg://`, `sqlite:///` → `sqlite+aiosqlite:///`)
and then branches on how it's connecting:

| Target | Behavior |
|---|---|
| SQLite (dev/tests) | left alone — default pool |
| Postgres, direct (`:5432`) | bounded SQLAlchemy pool, prepared statements on |
| Postgres, Supavisor pooled (`:6543` / `pooler.supabase.com`) | `NullPool` + prepared statements **disabled** on both asyncpg and the SQLAlchemy adapter |

That last row is not a micro-optimization: with a transaction pooler, a cached
prepared statement can vanish between checkouts, producing
`prepared statement "__asyncpg_..." does not exist`.

**Report files.** `storage.py` is a small strategy: `STORAGE_BACKEND` picks the
*write* backend (`local` on disk, or `supabase`/`s3` object storage), while
reads and deletes route on the stored path, so legacy bare local paths keep
working after a switch. Clinic isolation is enforced on download.

---

## 5. Realtime

Three WebSocket endpoints:

- **Telehealth signalling** — `WS /v1/teleconsult/{session_id}/signal`
- **Ambulance tracking** — `WS /v1/ambulance/track/{request_id}/ws`
- **Queue live updates** — `WS /v1/queue/ws?doctor_id=`, one room per
  `(clinic_id, doctor_id)`; any authenticated clinic member (staff or patient)
  may subscribe — it's a waiting-room display, not a per-patient secret — so
  isolation comes entirely from the room key being namespaced by the caller's
  *own* `clinic_id` claim, not from per-connection ownership checks. A
  `GET /v1/queue/now-serving` polling endpoint covers clients that don't hold a
  socket open; none of the three Flutter apps currently open the queue socket
  either — they poll, same as ambulance tracking's Flutter side.

All three authenticate via a `?token=` **query parameter**, because browsers and
the Dart WebSocket client can't set an `Authorization` header on the handshake.
This is why `ApiTelehealthService`/`ApiAmbulanceService` still read the access
token straight from `SecureTokenStore` for URI construction, rather than letting
the HTTP client attach it.

**Single-instance constraint.** All three features keep their WS rooms in
*process memory*, and the slowapi rate limiter is likewise per-process. The deployment is
therefore pinned to one machine and one uvicorn worker (`fly.toml`:
`min_machines_running = 1`, `max_machines_running = 1`, autoscaling off). Do not
scale out until rooms and rate-limit state move to a shared backend (Redis).
This is the single biggest constraint on the current deployment.

---

## 6. The AI service

`backend/ai-service/` is a standalone FastAPI proxy for Gemini calls, deployed
separately (dev: port `8001`). It has **no authentication at all** — no JWT, no
bearer. That is deliberate and it is why `doctor_app/lib/services/ai_proxy_client.dart`
is *not* routed through `AuthHttpClient`: attaching the app's access token would
leak it to a service that neither needs nor validates it. The proxy is currently
gated behind a `useProxy = false` flag; the in-app `/v1/ai/*` routes on the main
API are what actually run.

---

## 7. Where things are heading

`admin_app` is the last app that has not adopted `packages/api_client`, so its
sessions still break at the 15-minute access-token expiry. It has no `services/`
layer: its 13 screens talk to a single hand-rolled `AdminApiClient`
(`lib/core/api_client.dart`) that reads `jwt_token` from secure storage, attaches
the bearer header itself, and has no refresh path. It also hardcodes
`http://localhost:8000` instead of reading `ApiConfig`/`.env` like the other two
apps.

Extracting a proper service layer, pointing it at `clinic_api_client`, and giving
it test coverage is the next planned piece of work.

---

## 8. Running the tests

Every suite is expected green. Current counts:

| Target | Command | Tests |
|---|---|---|
| Backend | `cd backend/api && pytest` | 167 |
| `doctor_app` | `cd apps/doctor_app && flutter test` | 171 |
| `patient_app` | `cd apps/patient_app && flutter test` | 22 |
| `packages/api_client` | `cd packages/api_client && flutter test` | 10 |
| `packages/domain` | `cd packages/domain && flutter test` | 6 |
| `admin_app` | `cd apps/admin_app && flutter test` | 2 |

`packages/local_cache` and `packages/ui_widgets` are analyze-only. Run
`flutter analyze` in every app and package; it should be clean everywhere.

The backend suite needs no Postgres and no network: it runs against a temporary
SQLite database, and Stripe/Gemini/SMS paths are exercised through injected
fakes. See the root [`README.md`](../README.md) for setup and the per-file test
map.
