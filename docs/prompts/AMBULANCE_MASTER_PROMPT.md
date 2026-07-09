# Master Prompt — Implement an End-to-End Ambulance Service in PulseDesk

> Paste everything below (from "You are working in…" to the end) into Claude Code inside VS Code, with the `clinic_emr` repo open. It is self-contained: it encodes the real conventions of this codebase so you don't have to re-derive them, the domain research on Indian ambulance operations, the exact data model, the API surface, the Flutter wiring, and the full test matrix. Work in phases, keep every existing test green, and do not stop until the whole feature is usable end-to-end.

---

You are working in **PulseDesk**, a clinical EMR monorepo: a FastAPI + async SQLAlchemy backend and three Flutter apps (patient, doctor, admin) on shared Dart packages. Implement a complete **Ambulance Service** feature — fleet management, patient booking, dispatcher assignment, live tracking, billing, and notifications — end-to-end, with tests, so it is usable from the apps without further work.

## 0. Ground rules (read first)

- **Do not break existing tests.** Baseline green state: backend `pytest` = 60/60, `doctor_app` = 171 tests, `patient_app` = 11 tests, all packages `flutter analyze` clean. Re-run these after every phase.
- **Mirror existing patterns exactly** — do not invent new styles. Study these files before writing code and copy their conventions: `backend/api/src/models.py`, `hospital_models.py`, `schemas.py`, `hospital_schemas.py`, `src/routers/appointments.py` (clinic-isolation + patient force-filter), `src/routers/admin/facilities.py` (admin CRUD via `AdminContext`), `src/routers/billing.py` (Stripe pay-intent + `log_audit`), `src/security.py`, `src/permissions.py`, `src/admin_context.py`, `src/routers/telehealth.py` (WebSocket signaling relay), and `src/seed.py`.
- **Tech constraints:** SQLAlchemy 2.x async, `Mapped[...] = mapped_column(...)`, UUID PKs via `PGUUID(as_uuid=True)`, strict multi-tenant on `clinic_id`, JWT tokens carry `sub`, `sub_type` (`staff`|`patient`), and `clinic_id`. Pydantic v2 (`ConfigDict(from_attributes=True)`). Async Alembic migrations. Tests run on SQLite via `TestClient` with `app.dependency_overrides[get_db]`.
- **Work in the phases in §9.** After each phase run the relevant tests and `flutter analyze`. Commit per phase with clear messages.
- Ask no questions unless truly blocked; the design below is deliberate. Where a decision is optional it is marked **(optional)**.

## 1. Domain research — Indian ambulance operations (build to this reality)

- **Two worlds coexist in India:** government emergency lines — **108** (emergency/trauma, free, GVK/Ziqitza-operated) and **102** (maternal & neonatal) — and **private on-demand aggregators** (RED.Health/StanPlus, Ziqitza, VMEDO) that let users book via app/web/helpline with transparent per-km pricing and 5G-connected vehicles.
- **Vehicle categories to support:** `BLS` (Basic Life Support — stable transport, most common), `ALS` (Advanced Life Support / cardiac — ventilator, defibrillator, ECG, trained paramedic), `ICU` (critical care), `PTV` (Patient Transport Vehicle — non-urgent), `NEONATAL` (newborn), `MORTUARY` (deceased transfer). Model these as an enum-like string set; seed at least BLS, ALS, ICU, PTV.
- **Request types:** `emergency` (dispatch nearest now), `scheduled` (booked for a future time — discharge, inter-hospital transfer, check-up), `non_emergency` transfer.
- **Dispatch lifecycle (state machine)** — model exactly these statuses with a timestamp captured at each transition (this mirrors real CAD systems and enables response-time analytics):
  `requested → assigned → dispatched → en_route_to_pickup → arrived_at_pickup → patient_loaded → en_route_to_destination → completed`, plus terminal `cancelled` (from any pre-completion state). Allow `no_show`/`rejected` **(optional)**.
- **Operational features that matter:** nearest-available assignment using live GPS, ETA, per-status timestamping (requested/dispatched/at-scene/loaded/at-hospital), destination hospital pre-notification, and transparent fare = base fare + per-km rate (ALS > BLS). Response-time benchmarks: urban < 8 min, suburban < 15, rural < 20 — expose the timestamps so these can be computed later.
- Sources: RED.Health, Ziqitza, GoAid, NHM 108/102 documentation, EMS CAD workflow references.

## 2. Architecture decision — where it lives & how it's served

**Placement.** Ambulance is a first-class clinical-operations domain that spans all three apps, so:

- **Backend:** new module `src/ambulance_models.py` (sharing `Base`), `src/ambulance_schemas.py`, and a patient/dispatcher router `src/routers/ambulance.py` mounted at `/v1/ambulance`. Fleet CRUD goes in the admin package: `src/routers/admin/ambulances.py` mounted under `/v1/admin` (mirror `facilities.py` using `AdminContext`). Live tracking uses a WebSocket relay modeled on `telehealth.py`, at `/v1/ambulance/track/{request_id}/ws?token=JWT`.
- **Patient app (`apps/patient_app`):** the demand side. Add an "Ambulance" quick-action on the home dashboard and a booking flow: request form → pick vehicle type + fare estimate → confirm → **live tracking screen** (status timeline + map/location + driver contact) → pay. Reuse the existing `http` + `FlutterSecureStorage` service pattern and provider pattern.
- **Admin app (`apps/admin_app`):** the supply side. A **Fleet Management** screen (register/list/edit ambulances, mark availability) and a **Dispatch Console** (incoming requests, assign an ambulance, advance status, watch fleet). Mirror the admin master-data/facilities screens.
- **Doctor app (`apps/doctor_app`):** **(optional, light)** allow a doctor/front-desk to raise an ambulance request on a patient's behalf (e.g., inter-hospital transfer) reusing the same backend endpoints. Keep minimal.
- **Driver:** no separate driver app in scope. Driver/vehicle location is updated through a simple authenticated endpoint (`POST /v1/ambulance/ambulances/{id}/location`) that a future driver app or a dispatcher can call; seed/tests simulate it. Note this clearly as the extension point.

**Roles & permissions.** Add a `can_manage_ambulance` permission flag (dispatcher capability) and reuse the admin gate for fleet CRUD. Add a `"Driver"` `ClinicStaff` role for crew assignment. Extend `StaffPermissions` in `schemas.py` to include `can_manage_ambulance: bool = False` and its `to_map()`.

## 3. Data model — new tables (in `src/ambulance_models.py`)

Follow the column/typing conventions in `models.py` (UUID PK, `clinic_id` FK + index, timezone-aware `created_at`/`updated_at`, `JSON` for flexible fields, `Numeric` for money/coords). Every tenant-scoped row carries `clinic_id`.

1. **`Ambulance`** (`ambulances`) — the vehicle/fleet unit.
   - `id`, `clinic_id` (FK→clinics, indexed), `branch_id` (FK→branches, nullable), `registration_number` (String, vehicle plate, unique per clinic — `UniqueConstraint("clinic_id","registration_number")`), `vehicle_type` (String: BLS/ALS/ICU/PTV/NEONATAL/MORTUARY), `status` (String: `available`|`on_trip`|`maintenance`|`offline`, default `available`), `driver_id` (FK→clinic_staff, nullable), `driver_name` (String, nullable), `driver_phone` (String, nullable), `current_lat`/`current_lng` (Numeric(10,7), nullable), `last_location_at` (DateTime, nullable), `capacity` (Integer, default 1), `equipment` (JSON, default dict), `base_fare` (Numeric(10,2), default 0), `per_km_rate` (Numeric(10,2), default 0), `is_active` (Boolean, default True), `created_at`, `updated_at`.

2. **`AmbulanceRequest`** (`ambulance_requests`) — the dispatch/booking record (core entity).
   - `id`, `clinic_id` (FK, indexed), `patient_id` (FK→patients, indexed, nullable to allow front-desk guest bookings — but default to the booking patient), `requested_by_type` (String: `patient`|`staff`), `requested_by_id` (UUID), `ambulance_id` (FK→ambulances, nullable until assigned, indexed), `vehicle_type` (String, requested category), `request_type` (String: `emergency`|`scheduled`|`non_emergency`, default `emergency`), `priority` (String: `critical`|`high`|`normal`, default `normal`), `status` (String, the §1 lifecycle, default `requested`, indexed), `pickup_address` (String), `pickup_lat`/`pickup_lng` (Numeric(10,7), nullable), `destination_facility_id` (FK→branches, nullable), `destination_address` (String, nullable), `destination_lat`/`destination_lng` (Numeric(10,7), nullable), `contact_phone` (String), `chief_complaint`/`notes` (Text, nullable), `scheduled_at` (DateTime, nullable — required when `request_type=scheduled`), `distance_km` (Numeric(10,2), nullable), `estimated_fare` (Numeric(10,2), nullable), `final_fare` (Numeric(10,2), nullable), `invoice_id` (FK→invoices, nullable), `cancellation_reason` (String, nullable), and **per-status timestamps**: `requested_at`, `assigned_at`, `dispatched_at`, `arrived_at`, `loaded_at`, `completed_at`, `cancelled_at` (all DateTime, nullable except `requested_at`). `created_at`, `updated_at`.

3. **`AmbulanceLocationPing`** (`ambulance_location_pings`) — time-series tracking during a trip.
   - `id`, `request_id` (FK→ambulance_requests, indexed), `ambulance_id` (FK→ambulances, indexed), `lat`/`lng` (Numeric(10,7)), `recorded_at` (DateTime, default now). Keep it append-only.

4. **`AmbulanceStatusEvent`** (`ambulance_status_events`) **(optional but recommended)** — immutable transition log: `id`, `request_id` (FK, indexed), `from_status`, `to_status`, `changed_by` (UUID, nullable), `created_at`. (If you skip this, still write an `audit_logs` entry per transition via `log_audit`.)

Add SQLAlchemy `relationship`s where the existing code does (e.g., `Ambulance.requests`). Import the new models where Alembic autogenerate/`Base.metadata` will see them (they share `Base`, and tests build the schema from `Base.metadata`, so ensure the module is imported — add it to `src/main.py`'s router imports chain or import in `models` aggregation as the codebase already does for `hospital_models`).

## 4. Migration

- Create one Alembic revision `add_ambulance_service` with **`down_revision = "1df882c4cbb0"`** (current head — verify with `alembic heads`; the chain is `94a6b1265b3c → b509e6820beb → 2f5d4250edd6 → 1df882c4cbb0`). Use the async migration style already in `alembic/versions/`.
- Create all four tables with FKs, indexes, and the unique constraint. Provide a correct `downgrade()` that drops them in reverse dependency order.
- Confirm `alembic upgrade head` succeeds on both SQLite (dev) and the Postgres path.

## 5. Pydantic schemas (`src/ambulance_schemas.py`)

Mirror `hospital_schemas.py` (Base/Create/Response split, `ConfigDict(from_attributes=True)`, reuse `PaginatedResponse[T]`). Include:

- `AmbulanceBase/Create/Update/Response`.
- `AmbulanceRequestCreate` (patient-facing: vehicle_type, request_type, pickup + destination, contact_phone, chief_complaint, scheduled_at?), `AmbulanceRequestResponse` (full record incl. status, timestamps, fare, assigned ambulance summary), `AmbulanceRequestStatusUpdate` (target status + optional note), `AmbulanceAssignRequest` (ambulance_id).
- `FareEstimateRequest` (vehicle_type, distance_km OR pickup+destination coords) and `FareEstimateResponse` (base_fare, per_km_rate, distance_km, estimated_fare).
- `AmbulanceLocationUpdate` (lat, lng) and `TrackingResponse` (status, latest lat/lng, ETA, ambulance/driver contact).
- `VehicleTypeInfo` (type, label, base_fare, per_km_rate, availability count) for the "choose a type" screen.

Add `can_manage_ambulance` to `StaffPermissions` and its `to_map()`.

## 6. Backend endpoints

### 6a. Patient / dispatcher router — `src/routers/ambulance.py`, prefix `/v1/ambulance` (mount in `main.py`)
Use `get_current_user_token` + the `_get_context(token) → (user_type, user_id, clinic_id)` helper pattern from `appointments.py`; force `clinic_id` from the token; patients may only see/act on their own requests.

- `GET /types` — available vehicle types for the clinic with fare rates and current availability counts.
- `POST /estimate` — fare estimate (compute `distance_km` via haversine from pickup/destination coords when provided; `estimated_fare = base_fare + per_km_rate * distance_km`).
- `POST /requests` — create a booking (patient books for self; staff may book for a patient). Sets `status=requested`, `requested_at=now`, computes `estimated_fare`. Emits a `NotificationMessage` to the patient. Writes `log_audit`.
- `GET /requests` — list; patients get only their own (force-filter like `appointments.list`), staff get clinic-wide with `status`/`patient_id`/`request_type` filters + pagination.
- `GET /requests/{id}` — single, with tenant + patient-ownership checks.
- `PATCH /requests/{id}/assign` — **dispatcher only** (`can_manage_ambulance`): attach an available `ambulance_id`, set `status=assigned`, `assigned_at`, flip ambulance `status=on_trip`. Reject if ambulance not `available` or wrong clinic.
- `PATCH /requests/{id}/status` — **dispatcher/driver**: advance to the next valid lifecycle status; **validate transitions** against the §1 state machine (reject illegal jumps with 409/422); stamp the matching timestamp; on `completed` set `completed_at`, compute `final_fare`, free the ambulance (`status=available`), and **auto-create an `InvoiceRecord`** (see §7); on `cancelled` require/record `cancellation_reason`, set `cancelled_at`, free the ambulance. Emit a `NotificationMessage` and `log_audit` on each transition; append `AmbulanceLocationPing`/`AmbulanceStatusEvent`.
- `PATCH /requests/{id}/cancel` — patient may cancel own request while pre-`dispatched` (business rule: allow cancel until `patient_loaded`); frees ambulance; records reason.
- `POST /ambulances/{id}/location` — authenticated location update (driver/dispatcher): update `current_lat/lng/last_location_at`, and if the ambulance is on an active request, append an `AmbulanceLocationPing`.
- `GET /requests/{id}/track` — polling fallback: latest location, status, ETA, driver contact.
- `WS /track/{request_id}/ws?token=JWT` — WebSocket relay for live location/status, modeled on `telehealth.py` signaling (in-process connection registry keyed by `request_id`; auth the token; broadcast pings/status to subscribers). Polling endpoint must remain as a fallback.

### 6b. Admin fleet router — `src/routers/admin/ambulances.py`, mounted under `/v1/admin`
Mirror `admin/facilities.py` exactly: `AdminContext` dependency, `PaginatedResponse`, `log_admin_action`, branch scoping (`is_super_admin` sees org-wide, else own branch).

- `GET /ambulances` (paginated, filter by `status`/`vehicle_type`/`branch_id`), `POST /ambulances`, `PATCH /ambulances/{id}`, `PATCH /ambulances/{id}/status` (maintenance/offline/available), `POST /ambulances/{id}/assign-driver`.
- `GET /ambulance-requests` — dispatch-console view across the branch/org with status filters (read model for admin).
- Register both routers: add `ambulances_router` to `src/routers/admin/__init__.py` and include it in `main.py` (`app.include_router(admin_routers.ambulances_router, prefix="/v1/admin")`); add `app.include_router(ambulance.router, prefix="/v1/ambulance", tags=["ambulance"])`.

Add `can_manage_ambulance` handling to `permissions.py` usage (reuse `require_permission("can_manage_ambulance")`); Doctors implicitly pass (existing behavior).

## 7. Billing, notifications & audit integration (reuse, don't rebuild)

- **Billing:** on `completed`, create an `InvoiceRecord` (+ `InvoiceLineItem` like "Ambulance BLS transport — 12.4 km") using the `billing.py` conventions, link `invoice_id` back on the request. The existing Stripe pay-intent flow (`POST /v1/invoices/{id}/pay-intent`) then works unchanged from the patient app.
- **Notifications:** insert `NotificationMessage` rows on create/assign/dispatch/arrival/completion so the patient app's notifications screen reflects trip progress.
- **Audit:** call `log_audit(...)` for every state-changing action (create/assign/status/cancel) exactly as `billing.py` does; fleet CRUD uses `log_admin_action` via `AdminContext`.

## 8. Seed data (`src/seed.py`)

Extend the existing seed: register 3–4 ambulances for the seeded clinic (mix of BLS/ALS/ICU/PTV with realistic `base_fare`/`per_km_rate`, a `"Driver"` staff member, `status=available`, sample coordinates near the clinic city), and one sample `AmbulanceRequest` in `requested` state so the dispatch console isn't empty on first run. Keep it idempotent like the current seed.

## 9. Flutter work

**Shared `packages/domain`:** add models `ambulance.dart`, `ambulance_request.dart` (with `status`, timestamps, fare), `ambulance_vehicle_type.dart`, mirroring existing model classes (`fromJson`/`toJson`, `clinic_domain.dart` exports). Run `flutter analyze` for the package.

**`packages/local_cache`:** if you cache ambulance data locally, bump the SQLite schema version (currently v19 → v20) in `database_helper.dart` and add the migration step following the existing pattern; otherwise leave untouched and note it.

**Patient app (`apps/patient_app`):**
- `lib/services/api_ambulance_service.dart` — HTTP client mirroring `api_billing_service.dart` (base URL from `ApiConfig`, bearer token from `FlutterSecureStorage`): `getTypes`, `estimateFare`, `createRequest`, `listRequests`, `getRequest`, `cancelRequest`, `track` (+ optional WS subscribe).
- `lib/providers/ambulance_provider.dart` — state for current/active request and history (follow `patient_dashboard_provider.dart`).
- Screens: `request_ambulance_screen.dart` (form: emergency vs scheduled, pickup, destination hospital, vehicle-type picker with live fare estimate, contact) → `ambulance_tracking_screen.dart` (status timeline, driver name/phone + call button, live location via polling/WS, cancel button, "Pay" once invoice exists) and an entry in `patient_records`/history. Add an **"Ambulance" `QuickActionTile`** to `home_dashboard_screen.dart` (red/emergency styling, `Icons.emergency`/`local_hospital`) navigating to `RequestAmbulanceScreen`.
- Wire payment to the existing billing flow when the trip completes.

**Admin app (`apps/admin_app`):**
- Fleet Management screen (list/register/edit ambulances, toggle availability) and Dispatch Console (incoming requests, assign ambulance, advance status, view fleet) — mirror the existing admin master-data/facilities screens and their service layer.

**Doctor app (optional):** a single "Request ambulance for this patient" action reusing the same backend.

Keep `.env`/`ApiConfig` usage unchanged. Ensure `flutter analyze` stays clean and all existing widget tests pass.

## 10. Tests — write these (this is a hard requirement)

### Backend (`backend/api/tests/test_ambulance_api.py`, plus model/schema tests)
Follow the `TestClient` + SQLite + `setup_function`/`teardown_function` + `dependency_overrides[get_db]` pattern from `tests/test_e2e_doctor_flow.py` and `test_admin_api.py`. Cover:

1. **Fleet CRUD (admin):** create/list/update ambulance; unique `registration_number` per clinic enforced (409); pagination; branch scoping (branch-admin can't see/edit another branch's vehicles); non-admin gets 403.
2. **Booking:** patient creates a request → 201, `status=requested`, `estimated_fare` computed; scheduled request without `scheduled_at` → 422; staff books for a patient; cross-clinic patient_id rejected (404); patient cannot book for another patient (403).
3. **Fare estimate:** haversine distance + `base_fare + per_km_rate*km` correct for known coordinates; per-type rate differences (ALS > BLS).
4. **Assignment:** dispatcher assigns available ambulance → `status=assigned`, ambulance flips to `on_trip`; assigning an unavailable/maintenance ambulance → 409; assigning another clinic's ambulance → 404/403; user without `can_manage_ambulance` → 403.
5. **Lifecycle state machine:** valid full progression `requested→…→completed` each stamps the right timestamp; **illegal transitions rejected** (e.g., `requested→completed`, or advancing a `cancelled` request) → 409/422; on `completed` an `InvoiceRecord` is created and `invoice_id` set and ambulance freed; on `cancel` reason recorded and ambulance freed.
6. **Ownership & isolation:** patient A cannot GET/track/cancel patient B's request (403); listing as patient returns only own; multi-tenant isolation (reuse `test_multi_tenant_access.py` style) — clinic X can't see clinic Y's requests/ambulances.
7. **Location & tracking:** `POST /ambulances/{id}/location` updates coords and appends a ping during an active trip; `GET /requests/{id}/track` returns latest location + status; **(optional)** a WebSocket connect/auth test modeled on any telehealth signaling test.
8. **Notifications & audit:** creating/assigning/completing writes `NotificationMessage` and `audit_logs` rows.
9. **Model/schema tests** (`test_ambulance_models.py` / extend `test_schemas.py`): table columns, defaults, constraints; schema validation (required fields, enum-like values, `StaffPermissions.can_manage_ambulance`).

Target: add ~20–30 backend tests; **final suite must be green (≥ 80/80).**

### Flutter
- `apps/patient_app/test/` — unit test for `ApiAmbulanceService` (mock `http.Client`, assert request shapes and response parsing) and a widget test for `RequestAmbulanceScreen` (vehicle-type selection updates the fare estimate) and `AmbulanceTrackingScreen` (renders status timeline from a fake request). Keep the app's tests green (11 → grows).
- `packages/domain/test/` — `fromJson`/`toJson` round-trip for the new models.
- `apps/admin_app` — at minimum `flutter analyze` clean; add a widget test for the dispatch console if feasible.

## 11. Definition of done (verify before declaring complete)

- `alembic upgrade head` succeeds; `python -m src.seed` populates ambulances + a sample request.
- Backend `pytest` fully green including all new ambulance tests; no regressions in the original 60.
- `flutter analyze` clean for all apps/packages; patient_app + doctor_app tests green including new ones.
- Manual smoke via Swagger `/docs`: book → estimate → assign → advance through lifecycle → invoice created → pay-intent works; `/v1/admin/ambulances` CRUD works; tracking endpoint returns live location.
- Patient app: "Ambulance" quick action → book → track → pay works against the running backend. Admin app: register a vehicle and dispatch a request.
- Update `README.md` (API surface list + a short "Ambulance" feature paragraph + testing notes) and `docs/IMPLEMENTATION_STATUS.md`.

## 12. Suggested execution order (phase-gate, test after each)

1. **Backend data layer** — models, schemas, migration, seed; run migration on SQLite + verify `Base.metadata` builds in tests.
2. **Backend API** — patient/dispatcher router + admin fleet router + permissions + billing/notification/audit hooks + register routers.
3. **Backend tests** — full matrix in §10; get to green.
4. **Live tracking** — location endpoint + polling `/track` + WebSocket relay + its tests.
5. **Shared domain models** (+ local_cache bump if used) — analyze clean.
6. **Patient app** — service, provider, screens, home quick action, payment wiring + tests.
7. **Admin app** — fleet management + dispatch console + tests/analyze.
8. **Doctor app (optional)** + docs update + final full-suite run.

Proceed autonomously through all phases. At the end, print a summary of new files, new endpoints, migration id, and the final test counts for every target.
