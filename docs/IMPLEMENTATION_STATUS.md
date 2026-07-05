# Implementation Status — Master Plan Execution (2026-06-12)

All nine steps of the master implementation plan were executed, followed by a
tenth feature (ambulance service, 2026-07-06). Summary of what changed, how it
was verified, and what configuration each feature needs.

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

## Step 10 — Ambulance service ✅ (2026-07-06)
- **Data layer**: `src/ambulance_models.py` — `Ambulance` (fleet unit, unique
  `(clinic_id, registration_number)`, live coords, fare rates), `AmbulanceRequest`
  (booking + CAD lifecycle with a per-status timestamp column each),
  `AmbulanceLocationPing` (append-only GPS series), `AmbulanceStatusEvent`
  (immutable transition log). Migration `a7c3e91f4d20` (down_revision
  `1df882c4cbb0`). Seed adds a `Driver`, a 4-vehicle fleet (BLS/ALS/ICU/PTV),
  and one sample `requested` booking (idempotent).
- **API**: `src/routers/ambulance.py` at `/v1/ambulance` — `GET /types`,
  `POST /estimate` (haversine), `POST/GET /requests`, `GET /requests/{id}`,
  `PATCH /requests/{id}/assign` (dispatcher), `PATCH /requests/{id}/status`
  (validated state machine; auto-invoice on `completed`, frees the vehicle),
  `PATCH /requests/{id}/cancel` (patient self-cancel until `patient_loaded`),
  `POST /ambulances/{id}/location`, `GET /requests/{id}/track`, and a WebSocket
  relay `/track/{request_id}/ws?token=JWT`. Admin fleet router
  `src/routers/admin/ambulances.py` at `/v1/admin` mirrors `facilities.py`
  (`AdminContext`, `PaginatedResponse`, `log_admin_action`, branch scoping).
  New permission flag `can_manage_ambulance` on `StaffPermissions`.
- **Billing/notifications/audit**: reused — `InvoiceRecord`/`InvoiceLineItem`
  on completion, `NotificationMessage` on each transition, `log_audit` /
  `log_admin_action` for every mutation.
- **Flutter**: shared `clinic_domain` models (`Ambulance`, `AmbulanceRequest`,
  `AmbulanceVehicleType` + fare/tracking); patient app service + provider +
  `RequestAmbulanceScreen`/`AmbulanceTrackingScreen` + emergency-red home quick
  action; admin app Fleet Management + Dispatch Console. `local_cache` left
  untouched (ambulance data is fetched live, not cached).
- **Driver extension point**: no dedicated driver app in scope — location is
  posted through the authenticated `POST /v1/ambulance/ambulances/{id}/location`
  endpoint (a future driver app or the dispatcher console calls it).
- **Tests**: backend `test_ambulance_api.py` (28) + `test_ambulance_models.py`
  (11) → suite **60 → 99**; patient app **11 → 19**; admin app +2 widget tests;
  `packages/domain` ambulance round-trip tests.

## Known deferrals
- SQLCipher encryption of the local cache (dependency swap of `sqflite` →
  `sqflite_sqlcipher`) — flagged in the plan as device-deployment dependent.
- Ambulance nearest-available auto-assignment (GPS-ranked) and real map tiles
  are not wired — assignment is dispatcher-driven and tracking shows
  coordinates/ETA; the timestamps needed for response-time analytics are stored.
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
| `backend/api` pytest | 99/99 pass |
| `alembic upgrade head` (async) | ✅ |
| `apps/doctor_app` analyze / test | clean / 171 pass |
| `apps/patient_app` analyze / test | clean / 19 pass |
| `apps/admin_app` analyze / test | no errors (15 pre-existing-style info lints) / 2 pass |
| `packages/domain` test | ambulance model round-trips pass |
| packages (domain, local_cache, ui_widgets) analyze | clean |
