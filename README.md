# PulseDesk — Clinical EMR Monorepo

A full-stack clinic management platform: a FastAPI backend with async PostgreSQL, plus three Flutter apps (doctor, patient, admin) built on shared Dart packages.

| App / Service | Purpose |
| --- | --- |
| `apps/doctor_app` | Doctor-facing EMR: visits, prescriptions, AI ambient scribe, drug-safety checks, telehealth (caller) |
| `apps/patient_app` | Patient companion: OTP login, appointment booking, vitals, records, family/proxy accounts, telehealth (callee), Stripe self-pay |
| `apps/admin_app` | Hospital admin console: dashboard, master data, staff, departments, attendance, compliance (PHI access logs), audit console |
| `backend/api` | FastAPI REST + WebSocket API (async SQLAlchemy, Alembic, JWT, rate limiting) |
| `backend/ai-service` | Standalone AI proxy microservice (optional) |

## Architecture

New here? Read **[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)** first — a
ten-minute map of the monorepo, the OTP → JWT auth flow and silent token refresh,
multi-tenant `clinic_id` isolation, migrations and pooler-vs-direct connections,
report storage, and the single-instance WebSocket constraint.

Related: [`docs/MARKET_READINESS.md`](docs/MARKET_READINESS.md) (candid
ship-readiness checklist), [`docs/IMPLEMENTATION_STATUS.md`](docs/IMPLEMENTATION_STATUS.md)
(what's built), [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) (shared
Flutter theme tokens + card components), [`docs/TEST_COVERAGE.md`](docs/TEST_COVERAGE.md)
(what's tested and what isn't), [`docs/DEPLOY_flyio.md`](docs/DEPLOY_flyio.md) and
[`docs/CLOUD_MIGRATION_RUNBOOK.md`](docs/CLOUD_MIGRATION_RUNBOOK.md) (operations),
[`docs/prompts/`](docs/prompts/) (archive of the task prompts used to build it).

## Repository layout

```
clinic_emr/
├── apps/
│   ├── doctor_app/          # Flutter EMR app (180 tests + 1 e2e)
│   ├── patient_app/         # Flutter patient app (31 tests + 1 e2e)
│   └── admin_app/           # Flutter admin console (49 tests)
├── packages/
│   ├── domain/              # clinic_domain — shared Dart models (6 tests)
│   ├── local_cache/         # clinic_local_cache — SQLite wrapper (schema v19)
│   ├── ui_widgets/          # clinic_ui_widgets — shared theme & card components (27 tests, 9 golden)
│   └── api_client/          # clinic_api_client — auth HTTP client, silent token refresh (10 tests)
├── backend/
│   ├── api/                 # FastAPI app (src/, alembic/, tests/) — 225 tests
│   └── ai-service/          # AI proxy microservice — JWT-gated, 8 tests
├── docs/
│   ├── ARCHITECTURE.md            # Start here: 10-minute system map
│   ├── IMPLEMENTATION_STATUS.md   # Detailed status of the 9-step master plan
│   ├── DESIGN_SYSTEM.md           # Shared Flutter theme tokens + card components
│   ├── TEST_COVERAGE.md           # What's tested, by type, and the honest gaps
│   ├── CLOUD_MIGRATION_RUNBOOK.md / DEPLOY_flyio.md
│   └── prompts/                   # Archive of task prompts (process, not product docs)
├── .github/workflows/       # flutter.yml + backend.yml + security.yml CI
└── docker-compose.yml       # API + PostgreSQL 15
```

## Feature highlights

- **Async backend** — SQLAlchemy 2.x async engine (`asyncpg` for Postgres, `aiosqlite` for local dev), async Alembic migrations. `DATABASE_URL` is auto-coerced (`postgresql://` → `postgresql+asyncpg://`, `sqlite:///` → `sqlite+aiosqlite:///`).
- **AI ambient scribe** — `POST /v1/ai/scribe` accepts recorded encounter audio, runs Gemini multimodal, and returns a structured SOAP note that auto-fills the doctor's visit screen.
- **Drug safety / CDSS** — `/v1/safety/check-prescription` plus an automatic inline severity-coded warning banner in the doctor visit screen on every medicine change.
- **Prescribing UX** — a doctor's own "frequent meds" (derived, modal regimen per drug) and explicit favorites surface as one-tap quick-add chips; a structured dosage builder (frequency/route/timing chips + quantity) with smart defaults (doctor's last-used → curated formulary → blank); server-synced, editable Rx templates (seeded per clinic) plus one-tap repeat-last for chronic care; ranked medicine search (name match beats composition match, pg_trgm-indexed on Postgres); and a branded, letterhead Rx PDF with a signature/tamper-hash state and a QR-coded public verify endpoint. See [docs/PRESCRIBING.md](docs/PRESCRIBING.md).
- **Telehealth** — WebRTC video calls (`flutter_webrtc` + Google STUN) with an in-process WebSocket signaling relay at `/v1/teleconsult/{session_id}/signal?token=JWT`. Doctor is the caller, patient the callee.
- **Ambulance service** — full dispatch domain modeled on Indian EMS (108/102 + private aggregators): a clinic fleet (`BLS`/`ALS`/`ICU`/`PTV`/`NEONATAL`/`MORTUARY`), patient booking with a haversine fare estimate (`base_fare + per_km_rate × km`), and a CAD-style lifecycle `requested → assigned → dispatched → en_route_to_pickup → arrived_at_pickup → patient_loaded → en_route_to_destination → completed` (plus `cancelled`) with a per-status timestamp at each transition. Dispatchers (`can_manage_ambulance`) assign vehicles and advance status; on completion an `InvoiceRecord` is auto-created so the existing Stripe `pay-intent` flow works unchanged. Live location flows through `POST /v1/ambulance/ambulances/{id}/location` (driver/dispatcher extension point) to a polling `GET /requests/{id}/track` and a WebSocket relay at `/v1/ambulance/track/{request_id}/ws?token=JWT`. Patient app: an emergency-red **Ambulance** quick action → booking → live tracking → pay. Admin app: **Fleet Management** + **Dispatch Console**.
- **Self-pay** — `POST /v1/invoices/{id}/pay-intent` creates a Stripe PaymentIntent; the patient app presents the Stripe payment sheet; a signature-verified webhook reconciles paid amounts.
- **WhatsApp notifications** — pluggable multi-channel dispatch (`src/notify.py`) fans appointment-confirmed, invoice-issued, payment-received, and report-ready events out to in-app (always) plus WhatsApp and/or SMS per the patient's `preferred_channel`/opt-out. WhatsApp Cloud API (`src/messaging.py`) is off by default (`WHATSAPP_ENABLED=false`) and needs a Meta-approved template + WABA to go live — see [docs/WHATSAPP_SETUP.md](docs/WHATSAPP_SETUP.md).
- **OPD queue / tokens** — walk-in and appointment-linked token issuing, numbered per `(clinic, doctor, day)`; lifecycle `waiting → called → in_service → completed` (plus `skipped`/`no_show`, both re-queueable). A token can link an existing appointment on issue and a visit on completion, but never auto-creates either. Patients see their own token's live position + a rough wait estimate (`GET /v1/queue/tokens/me`); a "you're up" WhatsApp/SMS/in-app notification fires on call. Live updates via a polling `GET /v1/queue/now-serving` plus a WebSocket relay at `/v1/queue/ws?doctor_id=`. Admin app: **Queue Display** (now-serving + issue-token). Doctor app: a call-next/current-patient control on the day view. Patient app: a "Your token #N" card on the home dashboard.
- **Pharmacy inventory + GST billing** — batch/lot-tracked stock (`PharmacyItem` catalog + `StockBatch` per lot) with FEFO (first-expiry-first-out) dispensing against a signed prescription (`POST /v1/pharmacy/dispense`); each batch is decremented via an atomic conditional `UPDATE` guarded on `quantity >= requested` (mirrors the ambulance assign race guard), so two concurrent dispenses can never oversell one. Low-stock (`GET /v1/pharmacy/stock/low`) and near-expiry (`GET /v1/pharmacy/stock/expiring`) visibility, with a best-effort SMS to Owner/Admin staff when a dispense drops an item to/below its reorder level. Invoice line items carry `hsn_code`/`gst_rate` and a computed, stored CGST+SGST (intra-state) or IGST (inter-state, derived from the clinic's vs patient's registered state) split — `GET /v1/invoices/gst-report?from=&to=` aggregates taxable value + tax by rate for filing. A dispense can optionally raise its own GST-correct invoice; unset `gst_rate` still defaults to 0%/exempt, so every pre-GST invoice keeps working unchanged.
- **Lab ordering and results** — clinic-scoped catalog plus order items track `ordered → sample_collected → in_progress → resulted → verified` (or cancellation). Results retain the ordered test's reference range, calculate normal/low/high/critical flags for numeric `low-high` ranges, can link an existing object-stored report PDF, and notify the patient when results are released. Doctors can choose tests immediately after saving a visit; patients see result flags in the Lab Results tab. `POST /v1/lab/orders` accepts `auto_invoice` to create a single draft invoice from catalog prices.
- **ABDM / ABHA (sandbox-first)** — default-off, consent-gated HIP publishing with verified ABHA OTP enrolment, care-context linking, audited FHIR R4 record bundles, and a fake gateway for tests. See [docs/ABDM.md](docs/ABDM.md) for NHA credentials, HFR/HPR, and go-live prerequisites.
- **Family / proxy accounts** — `GET/POST /v1/patients/{id}/family` and in-app profile switching.
- **Security** — global rate limiting (slowapi), strict `10/minute` limits on OTP/login/registration, PHI access logging on `GET /v1/patients/{id}` (visible in the admin Compliance screen), phone-number masking in logs, JWT in `FlutterSecureStorage`.

See [docs/IMPLEMENTATION_STATUS.md](docs/IMPLEMENTATION_STATUS.md) for the per-step breakdown and known deferrals.

## Prerequisites

| Tool | Version |
| --- | --- |
| Flutter | 3.44.0 (stable — matches CI) |
| Dart | bundled with Flutter |
| Python | 3.12 |
| PostgreSQL | 15 (optional — SQLite is the dev default) |
| Docker / Docker Compose | optional, for the containerized stack |
| Android Studio / emulator or a device | for running the apps |

## Backend setup (local development)

```bash
cd backend/api

# 1. Create and activate a virtualenv
python -m venv .venv
.venv\Scripts\activate          # Windows
# source .venv/bin/activate     # macOS/Linux

# 2. Install dependencies
pip install -r requirements.txt

# 3. Configure environment
copy .env.example .env          # Windows (cp on macOS/Linux)
# Edit .env — defaults to SQLite (sqlite:///./clinic_emr.db), no Postgres needed

# 4. Apply migrations
alembic upgrade head

# 5. Seed demo data (clinic, doctor, slots, sample patients)
python -m src.seed

# 6. Run the API
uvicorn src.main:app --reload --port 8000
```

- Swagger UI: http://localhost:8000/docs
- OpenAPI contract: `backend/api/openapi.yaml`

### Environment variables (backend/api/.env)

| Variable | Required | Purpose |
| --- | --- | --- |
| `DATABASE_URL` | yes in production (dev defaults to SQLite) | App DB URL. `postgresql://…` or `sqlite:///./clinic_emr.db` — async driver added automatically. In prod point this at the Supabase **pooler** (6543). |
| `DIRECT_DATABASE_URL` | no (falls back to `DATABASE_URL`) | Direct (5432) URL used **only for migrations** (`alembic upgrade head`). Never the pooler. |
| `DB_POOLED` | no (auto-detected for `:6543`/`pooler.supabase.com`) | `true` to treat the DB as the Supabase transaction pooler: disables prepared statements (asyncpg + SQLAlchemy) and uses `NullPool`. |
| `DB_SSL` | no (default: **on** in production for Postgres) | `false`/`disable` to turn off TLS (rejected in prod for Postgres). SQLite ignores it. |
| `DB_POOL_SIZE` / `DB_MAX_OVERFLOW` / `DB_POOL_TIMEOUT` / `DB_POOL_RECYCLE` | no (defaults `5` / `10` / `30` / `300`) | Bounded pool sizing for a **direct** Postgres connection (ignored when pooled or SQLite). |
| `JWT_SECRET` | required in production | Token signing key (`openssl rand -hex 32`) |
| `CORS_ORIGINS` | required in production | Comma-separated browser origin allowlist (e.g. `https://app.example.com`). Dev defaults to `http://localhost:8000,http://127.0.0.1:8000` |
| `STORAGE_BACKEND` | no (default `local`) | Report file storage: `local` (dev, on-disk under `uploads/reports/`) or `supabase`/`s3` (object storage) |
| `STORAGE_BUCKET` | required if `STORAGE_BACKEND != local` | Object-storage bucket name |
| `SUPABASE_URL` / `SUPABASE_KEY` | required if `STORAGE_BACKEND != local` | Supabase project URL + service key for object storage |
| `SMS_PROVIDER` | no in dev (default `mock`); **must be real in production** | OTP delivery backend: `mock` (dev — logs `MOCK SMS: …`) / `msg91` / `twilio` |
| `MSG91_AUTH_KEY` / `MSG91_SENDER_ID` / `MSG91_TEMPLATE_ID` | required if `SMS_PROVIDER=msg91` | MSG91 auth key + DLT sender ID + DLT-approved template id (optional `MSG91_OTP_VAR`, default `OTP`) |
| `TWILIO_ACCOUNT_SID` / `TWILIO_AUTH_TOKEN` / `TWILIO_FROM` | required if `SMS_PROVIDER=twilio` | Twilio credentials + sender number |
| `SMS_TIMEOUT_SECONDS` | no (default `10`) | Per-request timeout for the SMS provider HTTP call |
| `WHATSAPP_ENABLED` | no (default `false`) | Turns on WhatsApp delivery for appointment/invoice/payment/report notifications. Off by default — needs nothing else set |
| `WHATSAPP_PROVIDER` | no in dev (default `mock`); **must be `cloud` if `WHATSAPP_ENABLED=true` in production** | `mock` (dev — logs) / `cloud` (WhatsApp Cloud API / Meta Graph API) |
| `WHATSAPP_TOKEN` / `WHATSAPP_PHONE_ID` | required if `WHATSAPP_PROVIDER=cloud` | Meta Graph API system-user access token + WhatsApp phone number id — see [docs/WHATSAPP_SETUP.md](docs/WHATSAPP_SETUP.md) |
| `WHATSAPP_TEMPLATE_<EVENT>` | no (defaults to the event key, e.g. `appointment_confirmed`) | Per-event Meta-approved template name override |
| `WHATSAPP_TIMEOUT_SECONDS` | no (default `10`) | Per-request timeout for the WhatsApp Cloud API call |
| `GEMINI_API_KEY` | for AI features | Ambient scribe + report interpretation |
| `STRIPE_SECRET_KEY` | for payments | Server-side Stripe key (use `sk_test_…` in dev) |
| `STRIPE_PUBLISHABLE_KEY` | for payments | Returned to the patient app with the pay-intent |
| `STRIPE_WEBHOOK_SECRET` | for payments | Webhook signature verification |
| `STRIPE_CURRENCY` | no (default `inr`) | PaymentIntent currency |
| `RATE_LIMIT_DEFAULT` | no (default `1000/minute`) | Global slowapi rate limit |
| `WEB_CONCURRENCY` | no (default `1`) | Uvicorn worker count in the container. Keep at `1` until the in-memory WS rooms + rate limiter move to Redis (Phase 2/5) |
| `ENV` | no (`production` in prod) | `production` disables mock-OTP logging + the `123456` fallback, enables DB SSL by default, and makes `JWT_SECRET`, `DATABASE_URL`, `CORS_ORIGINS`, a real `SMS_PROVIDER` + its keys (plus `STORAGE_BUCKET`/`SUPABASE_*` when object storage is on) required, and refuses a Postgres DB with `DB_SSL` disabled (fail-fast at startup) |

> **India DLT note:** MSG91 (and any Indian SMS route) requires a **DLT-registered sender ID** and an **approved template** whose variable carries the OTP. Register these on the DLT portal before enabling `SMS_PROVIDER=msg91`; unregistered sends are rejected by the carrier.

> **WhatsApp note:** like DLT for SMS, WhatsApp Business requires **pre-approved message templates** and a registered WhatsApp Business Account (WABA) — a one-time human setup in Meta Business Manager. See [docs/WHATSAPP_SETUP.md](docs/WHATSAPP_SETUP.md) before setting `WHATSAPP_ENABLED=true` in production.

### Running in a container (Phase 1)

The API ships as a hardened image: pinned `python:3.12-slim`, dependencies in a
cached layer, and it runs as a **non-root** user. No secrets are baked in — all
config comes from runtime env (see the table above).

```bash
docker compose up --build
# db: PostgreSQL 15 on :5432 (postgres/postgres, db clinic_emr)
# api: served on :8000 as a non-root user
```

**Migrations are a gated release step — they do not run on app boot.** Apply
them once per deploy, before shifting traffic, using the `release` command
(which runs `alembic upgrade head`):

```bash
# local (postgres from compose must be up):
docker compose run --rm api release
# on a PaaS: set `release` (i.e. alembic upgrade head) as the platform's
# "release command", run against the direct 5432 connection.
```

Then seed demo data if you want it: `docker compose run --rm api python -m src.seed`.

Health probes for the load balancer:

- Liveness → `GET /health`
- Readiness (pings the DB) → `GET /ready`

Worker count is `WEB_CONCURRENCY` (default `1`). Keep it at `1` until the
in-memory WebSocket tracking rooms (ambulance tracking, teleconsult signaling,
the queue room) and the slowapi rate limiter are moved to Redis — see Phase 2 /
Phase 5 in [docs/CLOUD_MIGRATION_RUNBOOK.md](docs/CLOUD_MIGRATION_RUNBOOK.md).

## Flutter apps setup

All three apps depend on the local packages via `path:` — run `flutter pub get` inside each app you work on.

Each app reads its backend URL from a `.env` file in the app root (loaded by `flutter_dotenv`):

```env
API_BASE_URL="http://localhost:8000"
```

> **Android emulator note:** the emulator cannot reach `localhost` on your machine — use `API_BASE_URL="http://10.0.2.2:8000"`. A physical device needs your LAN IP (e.g. `http://192.168.1.x:8000`) and the API started with `uvicorn src.main:app --host 0.0.0.0 --port 8000`.

```bash
# Doctor app
cd apps/doctor_app && flutter pub get && flutter run

# Patient app
cd apps/patient_app && flutter pub get && flutter run

# Admin app
cd apps/admin_app && flutter pub get && flutter run
```

### Demo credentials (after `python -m src.seed`)

| Role | Login | OTP |
| --- | --- | --- |
| Doctor | phone `1234567890` | `123456` (mock OTP — also printed in the API log as `MOCK SMS: …`) |
| Patient | register in the patient app, then OTP login | `123456` in dev |

The `123456` fallback and OTP logging are disabled when `ENV=production`.

## API surface (prefix `/v1`)

`/auth`, `/doctors`, `/patients`, `/vitals`, `/records`, `/reminders`, `/staff`, `/visits`, `/appointments`, `/prescriptions` (incl. `frequent`, `favorites`, `dosage-options`, `templates` + `templates/{id}/apply`, `repeat-last`, `{id}/download` branded PDF, `{id}/verify`), `/reports`, `/lab` (test catalog, order lifecycle, results), `/notifications`, `/invoices` (incl. `pay-intent` + Stripe webhook + `gst-report`), `/ai` (scribe, interpret), `/medicines` (ranked search), `/diagnoses`, `/safety` (CDSS), `/audit-logs`, `/teleconsult` (sessions + WebSocket signaling), `/ambulance` (types, estimate, requests, assign, status, cancel, location, track + WebSocket tracking relay), `/queue` (tokens, `tokens/me`, call, status, now-serving + WebSocket relay), `/pharmacy` (items, stock receive/low/expiring, dispense), and `/admin/*` (orgs, branches, departments, facilities, staff, master-data, compliance, ambulances + ambulance-requests dispatch view).

Explore everything interactively at http://localhost:8000/docs.

---

# Development Testing Guide

## 1. Automated tests

### Backend (pytest — 274 tests)

```bash
cd backend/api
.venv\Scripts\activate
pytest                            # full suite
pytest -x -q                      # stop at first failure, quiet
pytest tests/test_auth_api.py     # one file
pytest -k "telehealth or billing" # by keyword
```

Tests run against an in-memory/temporary SQLite database — no Postgres or external services required. Stripe/Gemini-dependent paths are exercised with mocks.

Test files:

| File | Covers |
| --- | --- |
| `tests/test_auth_api.py` / `test_auth_scenarios.py` | OTP request/verify, JWT, rate-limit behavior |
| `tests/test_e2e_doctor_flow.py` | Full doctor flow: patient → visit → prescription → invoice |
| `tests/test_admin_api.py` | Admin endpoints (orgs, staff, master data, compliance) |
| `tests/test_multi_tenant_access.py` | Cross-clinic data isolation |
| `tests/test_ai_router.py` | Scribe/interpret endpoints (mocked Gemini) |
| `tests/test_ambulance_api.py` | Fleet CRUD, booking, fare estimate, assignment, lifecycle state machine, ownership/tenant isolation, tracking, notifications/audit (28 tests) |
| `tests/test_ambulance_models.py` | Ambulance models/defaults/constraints, schemas, WebSocket tracking relay (11 tests) |
| `tests/test_queue_api.py` | Token issuing + sequential numbering (per doctor+day, resets next day), lifecycle transitions (valid/illegal), my-token position/wait math, now-serving, clinic/patient isolation, pagination cap, WebSocket auth + broadcast (30 tests) |
| `tests/test_pharmacy_api.py` | FEFO batch consumption + expired-batch exclusion, atomic stock guard (incl. a simulated concurrency race), pharmacy_status lifecycle, GST CGST/SGST/IGST math, gst-report aggregation + isolation (19 tests) |
| `tests/test_cors.py` | CORS allowlist: listed origins get `Access-Control-Allow-Origin`, unlisted ones don't (3 tests) |
| `tests/test_config_validation.py` | Fail-fast production config: `DATABASE_URL` / `CORS_ORIGINS` / object-storage vars / real SMS provider / WhatsApp provider+credentials when enabled / DB SSL (17 tests) |
| `tests/test_database_config.py` | Engine options: SQLite untouched, Postgres bounded pool, Supavisor pooled disables prepared statements, SSL in prod, migration URL selection (10 tests) |
| `tests/test_health.py` | Liveness/readiness probes: `/health` ok, `/ready` 200 when DB up and 503 (no error leak) when down (3 tests) |
| `tests/test_reports_storage.py` | Pluggable report storage: LocalStorage + DispatchStorage units, upload/download/delete round-trips (local + injected object backend), clinic isolation, legacy bare-path back-compat (6 tests) |
| `tests/test_sms.py` | Pluggable OTP delivery: provider selection, mock logging (masked, prod-suppressed), sender wiring in `generate_and_store_otp`, generic send-failure (no leak) (7 tests) |
| `tests/test_messaging.py` | Pluggable WhatsApp channel: provider selection (mock/cloud), mock logs template name + masked phone but never rendered params, cloud sender requires credentials, SMS `send_template` extension (6 tests) |
| `tests/test_notify.py` | Multi-channel dispatch: in-app + WhatsApp/SMS fan-out, opt-out, `preferred_channel` (whatsapp/sms/both/none), `preferred_language` passed to the WhatsApp send, a channel failure caught/logged/non-propagating, one router-level test proving a WhatsApp outage doesn't fail the triggering request (12 tests) |
| `tests/test_hospital_models.py` / `test_schemas.py` | Models and Pydantic schemas |
| `tests/test_pagination.py` | List-endpoint bounds: default cap, hard cap enforced (422 over-limit), stable `order_by`, isolation intact (9 tests) |
| `tests/test_persona_integration_flows.py` | One happy-path integration per persona: doctor visit→prescription→sign; patient book→invoice→pay (2 tests) |
| `tests/test_prescription_lifecycle.py` | Prescription revise/resend/dispense and invoice pay/cancel actually serialize their nested items/line_items (not just status code); cross-clinic 404 (6 tests) |
| `tests/test_prescribing_ux.py` | Frequent meds (modal regimen, isolation, empty history), favorite star/unstar + upsert, structured dosage persistence + vocab endpoint, template CRUD/apply/seeding, repeat-last clone-as-draft, ranked medicine search, branded Rx PDF + verify endpoint (16 tests) |
| `tests/test_uuid_bind_smoke.py` | Guardrail coverage for the JWT-id → UUID coercion sweep: previously-untested list/get endpoints (invoices, patient allergies, `/patients/me`, reminders, reports) return 200 for staff and patient tokens instead of crashing on a raw-string UUID bind (10 tests) |

> The suite reads `DATABASE_URL`; point it at SQLite to run locally, e.g. `DATABASE_URL="sqlite+aiosqlite:///./test.db" pytest` (the checked-in `.env` targets Postgres).

### Flutter — analyze + unit/widget tests

```bash
# Doctor app: 186 tests (incl. widget/interaction coverage for staff login,
# Add Visit + CDSS, the appointment request inbox, and the prescribing UX
# quick-add chips + structured dosage builder)
cd apps/doctor_app && flutter analyze && flutter test

# Patient app: 31 tests (incl. OTP-first auth routing, booking, records,
# ambulance widget/interaction coverage, AsyncStateView error+retry)
cd apps/patient_app && flutter analyze && flutter test

# End-to-end (integration_test): one happy path per app, driving the real
# app widget tree with the backend stubbed via injected fakes. Needs a real
# Android/iOS/desktop target — see docs/TEST_COVERAGE.md for the run command
# and CI wiring.
cd apps/patient_app && flutter test integration_test/app_test.dart
cd apps/doctor_app && flutter test integration_test/app_test.dart

# Admin app: analyze + 49 tests (typed services, login/session flow,
# ambulance + branches widget tests; 15 pre-existing info lints, no errors)
cd apps/admin_app && flutter analyze && flutter test

# Shared domain: model round-trip tests + dosage-defaults resolver (11 tests)
cd packages/domain && flutter test

# Shared API client: silent token refresh/retry, single-flight, session expiry (10 tests)
cd packages/api_client && flutter analyze && flutter test

# Shared UI widgets: card components, AsyncStateView, component gallery (27
# tests; 9 are golden-image tests tagged 'golden' and run locally only —
# see docs/DESIGN_SYSTEM.md)
cd packages/ui_widgets && flutter analyze && flutter test --exclude-tags=golden

# Shared packages: analyze each
cd packages/domain && flutter pub get && flutter analyze
cd packages/local_cache && flutter pub get && flutter analyze
cd packages/ui_widgets && flutter pub get && flutter analyze

# AI service (standalone, shares backend/api's .venv): JWT-gated, 8 tests
cd backend/ai-service && ../api/.venv/Scripts/python.exe -m pytest tests/ -q
```

> The authenticated HTTP client (silent 15-minute access-token refresh + retry)
> lives once in `packages/api_client` and is shared by every app; its behavior is
> verified centrally there rather than duplicated per app.

Run a single test file: `flutter test test/screens/add_visit_screen_test.dart`.

### Expected green state

| Target | Result |
| --- | --- |
| `backend/api` pytest | 225/225 pass |
| `backend/ai-service` pytest | 8/8 pass (JWT auth: dev-optional, prod-mandatory) |
| `alembic upgrade head` | succeeds (async) |
| doctor_app analyze / test | clean / 180 pass |
| patient_app analyze / test | clean / 31 pass |
| doctor_app / patient_app `integration_test` | 1 e2e happy path each (device/emulator required) |
| admin_app analyze / test | no errors (info lints only) / 49 pass |
| all 4 packages analyze | clean |
| packages/domain test | ambulance model round-trips pass (6) |
| packages/api_client test | silent refresh, single-flight, session expiry (10) |
| packages/ui_widgets test | 18 pass in CI (`--exclude-tags=golden`); 27 pass locally incl. 9 golden |

## 2. Manual end-to-end testing

Start the backend first (`uvicorn src.main:app --reload --port 8000`) and seed (`python -m src.seed`). Watch the API console — mock OTPs and PHI access logs print there.

### 2.1 Auth & OTP

1. Doctor app → login with phone `1234567890` → enter OTP `123456` (or copy from the API log).
2. Patient app → register a new patient → verify with OTP → you should land on the home screen with a JWT stored in secure storage.
3. **Rate limit check:** request OTP 11 times within a minute → the 11th returns HTTP 429.

### 2.2 Core clinical flow (doctor app)

1. Add a patient → open patient → **Add Visit**.
2. Enter symptoms/diagnosis, add medicines manually or via smart-parse.
3. **CDSS:** add a medicine the patient is allergic to (seed adds sample allergies) → a severity-coded warning banner appears above the prescription list without any manual action.
4. Save visit → verify the prescription and visit appear in history.

### 2.3 AI ambient scribe (needs `GEMINI_API_KEY`)

1. In Add Visit, tap the **Scribe Encounter** mic button and dictate a short consultation ("Patient complains of fever for three days, prescribing paracetamol 500 mg twice daily…").
2. Stop recording → the SOAP response auto-populates symptoms, diagnosis, advice, investigations, notes, and prescription rows.
3. Without a key, the endpoint returns an error — the UI should surface it gracefully, not crash.

### 2.4 Appointments & booking

1. Patient app → book an appointment against a seeded doctor slot.
2. Doctor app → confirm the appointment appears.
3. Admin app → dashboard metrics reflect the new appointment.

### 2.5 Telehealth (two devices/emulators)

1. Doctor app (device A) → open the appointment → **Start Teleconsult** (creates a session and the WebRTC offer).
2. Patient app (device B, same backend) → the appointment shows **Join video call** → join; the patient answers the offer.
3. Verify two-way audio/video, mic and camera toggles, and that ending the call on one side shows "peer left" on the other.
4. Emulators have no real camera — use a physical device for genuine A/V, or verify the signaling/connection state on emulators.

### 2.6 Payments (Stripe test mode)

1. Set `STRIPE_SECRET_KEY=sk_test_…`, `STRIPE_PUBLISHABLE_KEY=pk_test_…` in the backend `.env` and restart.
2. Doctor app → create an invoice for the patient.
3. Patient app → **Payments & Invoices** → tap **Pay ₹…** → Stripe payment sheet opens.
4. Use test card `4242 4242 4242 4242`, any future expiry, any CVC → payment succeeds.
5. Webhook reconciliation requires forwarding: `stripe listen --forward-to localhost:8000/v1/invoices/webhook/stripe` (set the printed signing secret as `STRIPE_WEBHOOK_SECRET`). After the event, the invoice status flips to `paid`.

### 2.7 Family / proxy accounts (patient app)

1. Profile → **Family & Proxy Accounts** → add a family member.
2. Switch to that profile → bookings/vitals now act on the member; switch back to the primary profile.

### 2.8 Admin console & compliance

1. Admin app → login as admin staff → Dashboard shows live metrics and recent access activity.
2. Open a patient record from the doctor app, then check Admin → **Compliance**: a PHI access-log row (who, IP, user-agent) must appear for that `GET /v1/patients/{id}`.
3. Exercise Master Data (services/tariffs), Departments CRUD, Attendance, and the Audit Console with the entity filter.

### 2.9 Ambulance service

1. Patient app → home dashboard → **Ambulance** (emergency-red) quick action.
2. Choose Emergency, enter pickup + contact, pick a vehicle type → the live fare estimate updates → **Request Ambulance Now**.
3. Admin app → **Dispatch Console** → the new request appears → **Assign** an available ambulance → step it through the lifecycle with the → button.
4. Back in the patient app **Track Ambulance** screen: the status timeline advances, driver/ETA/location update (polling every 5s; a WebSocket relay is also available), and on completion a **Pay ₹…** button appears (auto-created invoice → existing Stripe `pay-intent`).
5. Admin app → **Fleet Management** → register a vehicle and toggle availability.

### 2.10 API-level smoke test (no apps needed)

Use Swagger at `/docs`: request OTP (`POST /v1/auth/otp/request`), verify (`POST /v1/auth/otp/verify`), click **Authorize** with the returned bearer token, then hit `/v1/patients`, `/v1/appointments`, etc. For ambulance: `GET /v1/ambulance/types` → `POST /v1/ambulance/requests` → (as a dispatcher) `PATCH /v1/ambulance/requests/{id}/assign` → advance `/status` to `completed` → the request gains an `invoice_id`.

## 3. Continuous integration

Three GitHub Actions workflows run on push/PR to `main`:

- **Flutter CI** (`.github/workflows/flutter.yml`) — pinned Flutter 3.44.0 with caching; analyze + test for doctor_app, patient_app, and ui_widgets (golden-image tests excluded — see [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md)), analyze for domain/local_cache, analyze + test for api_client. These are the **push/PR-blocking** jobs. A separate `integration_tests` job boots an Android emulator (KVM) and runs each app's `integration_test/app_test.dart` e2e happy path, but runs nightly (`schedule`) or on manual `workflow_dispatch` only, with `continue-on-error: true` — it's deliberately not part of the push gate (device-only tests + an occasionally-flaky emulator-provisioning step shouldn't red every push; see [docs/TEST_COVERAGE.md](docs/TEST_COVERAGE.md)).
- **Backend CI** (`.github/workflows/backend.yml`) — Python 3.12, `pip-audit` dependency scan, `pytest`.
- **Security** (`.github/workflows/security.yml`) — `gitleaks` secret scanning (default ruleset + `.gitleaks.toml` allowlists).

Keep both green before merging.

## 4. Troubleshooting

| Symptom | Fix |
| --- | --- |
| App can't reach API from emulator | Use `http://10.0.2.2:8000` in the app's `.env`; rebuild the app |
| `429 Too Many Requests` during testing | You hit the auth rate limit (10/min) — wait a minute or raise `RATE_LIMIT_DEFAULT` |
| OTP never arrives | There is no real SMS in dev — read `MOCK SMS:` from the API console or use `123456` |
| Stripe sheet fails to open | Check both Stripe keys; Android requires `FlutterFragmentActivity` + MaterialComponents theme (already configured in patient_app) |
| Scribe returns 500 | `GEMINI_API_KEY` missing/invalid in backend `.env` |
| `alembic upgrade head` fails on Postgres | Verify `DATABASE_URL` and that the DB exists; the async driver is added automatically — don't write `+asyncpg` yourself |
| Local SQLite schema errors in the apps | Local cache is at schema v19 — uninstall/reinstall the app to rebuild the device DB |
| Telehealth peers never connect across networks | Only a STUN server is configured; symmetric NATs need a TURN server (not included) |

## Known deferrals

- SQLCipher encryption of the on-device cache (`sqflite` → `sqflite_sqlcipher` swap).
- ABDM sandbox OTP: `abha_id` storage and `/abha/link` exist, but gateway verification is mocked.
- The Stripe webhook logs reconciliation via the app logger rather than `audit_logs` (schema requires a `staff_id`).

## Additional docs

- [docs/IMPLEMENTATION_STATUS.md](docs/IMPLEMENTATION_STATUS.md) — detailed status of all 9 master-plan steps
- [README.REFACTOR.md](README.REFACTOR.md) — history of the monorepo extraction
- [backend/api/openapi.yaml](backend/api/openapi.yaml) — OpenAPI 3.1 contract
