# Implementation Status — Master Plan Execution (2026-06-12)

All nine steps of the master implementation plan were executed. Summary of what
changed, how it was verified, and what configuration each feature needs.

## Step 1 — Monorepo import migration ✅
- All doctor app imports now use the shared packages (`clinic_domain`,
  `clinic_ui_widgets`, `clinic_local_cache`); duplicate `models/`, `theme/`,
  `widgets/`, `database_helper.dart`, and shared `utils/` files were deleted.
- Drifted files were reconciled **into** the packages first (defensive
  `?.toString()` parsing fixes from the app; `abhaId` from the package merged
  into `Patient` in both directions).
- Local SQLite schema bumped to **v19** adding `patients.abha_id`.
- Verified: `flutter analyze` clean + 171/171 tests in `apps/doctor_app`;
  all three packages analyze clean.

## Step 2 — Async PostgreSQL backend ✅
- `database.py` now uses `create_async_engine` / `async_sessionmaker`;
  `postgresql://` URLs are auto-coerced to `postgresql+asyncpg://`,
  `sqlite:///` to `sqlite+aiosqlite:///` (local dev default).
- Every router/helper converted to `async def` + `await db.execute(select(...))`;
  bulk updates use `update(...).values(...)`; nested response models use
  `selectinload` (prescription items, invoice line items).
- Alembic `env.py` rewritten for async migrations (`alembic upgrade head` works).
- `requirements.txt`: `sqlalchemy[asyncio]`, `asyncpg`, `aiosqlite`, `greenlet`.
- Verified: 60/60 backend tests pass.

## Step 3 — Patient app wired to real API ✅
- `ApiPatientRepository` is the default repository (login, booking → 
  `/v1/appointments`, vitals → `/v1/vitals`, records, consents already wired);
  JWT stored in `FlutterSecureStorage`.
- New: family/proxy accounts — repository methods for
  `GET/POST /v1/patients/{id}/family`, a functional Family & Proxy Accounts
  screen (list, add member, switch profile), and profile switching in
  `PatientAuthProvider` (`switchActiveProfile` / `switchBackToPrimaryProfile`).

## Step 4 — Admin console screens ✅
- Implemented: Dashboard (live metrics + recent access activity), Master Data
  (services + tariffs), Compliance (paginated PHI access logs), Attendance &
  Shifts, Audit Console (`/v1/audit-logs` with entity filter), and a new
  Departments CRUD screen (route `/departments` + drawer entry).

## Step 5 — AI ambient scribe ✅
- Backend: `POST /v1/ai/scribe` (multipart audio → Gemini multimodal →
  structured SOAP JSON). Requires `GEMINI_API_KEY`.
- Doctor app: "Scribe Encounter" mic button on the visit screen (`record`
  package, AAC); response auto-populates symptoms, diagnosis, advice,
  investigations, notes, and prescription rows.

## Step 6 — Drug safety / CDSS ✅
- Backend endpoints already existed (`/v1/safety/check-prescription`,
  allergies CRUD, `/check-interactions`).
- New: automatic inline safety check in the doctor visit screen — every
  medicine add/remove (manual, smart-parse, scribe, repeat-last) triggers a
  silent check and renders a severity-coded warning banner above the
  prescription list. Manual check dialog retained.

## Step 7 — Telehealth (WebRTC) ✅
- Backend: `/v1/teleconsult` router — session lifecycle
  (`POST /sessions`, `/start`, `/end`, lookup by appointment) plus a WebSocket
  signaling relay at `/v1/teleconsult/{session_id}/signal?token=JWT`.
- Doctor app: TelehealthScreen (caller; side notes panel on wide layouts),
  "Start Teleconsult" action on appointments.
- Patient app: TelehealthScreen (callee), "Join video call" on booked
  appointments. Both use `flutter_webrtc` + Google STUN.

## Step 8 — Patient self-pay (Stripe) ✅
- Backend: `POST /v1/invoices/{id}/pay-intent` (PaymentIntent for outstanding
  balance; drafts auto-move to `issued`) and `POST /v1/invoices/webhook/stripe`
  (signature-verified; `payment_intent.succeeded` reconciles `paid_amount` /
  status).
- Patient app: Payments screen lists invoices and launches the Stripe payment
  sheet (`flutter_stripe`); Android switched to `FlutterFragmentActivity` +
  MaterialComponents themes as the SDK requires.
- Env: `STRIPE_SECRET_KEY`, `STRIPE_PUBLISHABLE_KEY`, `STRIPE_WEBHOOK_SECRET`,
  optional `STRIPE_CURRENCY` (default `inr`).

## Step 9 — Security hardening ✅
- Global rate limiting via `SlowAPIMiddleware` (default
  `RATE_LIMIT_DEFAULT=1000/minute`) plus strict `10/minute` limits on OTP,
  login, and patient-registration endpoints.
- PHI access trail: `log_patient_access` in `admin_context.py`; every
  `GET /v1/patients/{id}` writes an `AccessLog` row (who, IP, user-agent) —
  visible in the admin Compliance screen.
- Log redaction: phone numbers masked in auth logs; mock OTP value is only
  logged outside production (`ENV != production`).

## Known deferrals
- SQLCipher encryption of the local cache (dependency swap of `sqflite` →
  `sqflite_sqlcipher`) — flagged in the plan as device-deployment dependent.
- ABDM sandbox OTP flows: `abha_id` storage and `/abha/link` endpoint exist;
  real `/v0.5/users/auth/*` gateway calls still mock the verification step.
- The Stripe webhook does not write to `audit_logs` (schema requires a
  `staff_id`); reconciliation is logged via the application logger instead.

## Environment variables (backend)
| Variable | Purpose |
| --- | --- |
| `DATABASE_URL` | Postgres (`postgresql://…` auto-upgraded to asyncpg) or SQLite |
| `JWT_SECRET` | Required in production |
| `GEMINI_API_KEY` | AI summary + ambient scribe |
| `STRIPE_SECRET_KEY` / `STRIPE_PUBLISHABLE_KEY` / `STRIPE_WEBHOOK_SECRET` | Payments |
| `STRIPE_CURRENCY` | Optional, default `inr` |
| `RATE_LIMIT_DEFAULT` | Optional, default `1000/minute` |

## Verification snapshot
| Target | Result |
| --- | --- |
| `backend/api` pytest | 60/60 pass |
| `alembic upgrade head` (async) | ✅ |
| `apps/doctor_app` analyze / test | clean / 171 pass |
| `apps/patient_app` analyze / test | clean / 11 pass |
| `apps/admin_app` analyze | no errors (15 pre-existing-style info lints) |
| packages (domain, local_cache, ui_widgets) analyze | clean |
