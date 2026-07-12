# Prescribing UX

How PulseDesk's e-prescribing closes the gap with Indian doctor-Rx apps:
favorites/frequent meds, a structured dosage builder, server-synced
templates + repeat-last, ranked medicine search, and a branded Rx PDF.
Ground rules preserved throughout: additive-only changes to
`PrescriptionItem`/`PrescriptionOrder`, multi-tenant (`clinic_id`) isolation,
UUID coercion at every token boundary, and the existing signing/tamper-hash/
CDSS flow.

## Doctor prescribing profile: frequent meds + favorites

- **`GET /v1/prescriptions/frequent?doctor_id=&limit=`** — aggregates *this
  doctor's own* prescription history (`PrescriptionOrder.doctor_id` →
  `PrescriptionItem`, clinic-scoped), groups by `medicine_name`, and returns
  the top N by use count. Each entry carries the doctor's **modal** (most
  common) `dosage`/`frequency`/`duration`/`route`/`timing`/`quantity`/
  `instructions` for that drug — computed in Python via `collections.Counter`
  over the full regimen tuple per medicine, not a DB-side `GROUP BY`/`mode()`,
  so it works identically on SQLite and Postgres.
- **`DoctorFavoriteMedicine`** (`doctor_favorite_medicines` table) — explicit,
  doctor-curated shortcuts with their own default regimen.
  `POST /v1/prescriptions/favorites` upserts (starring the same medicine name
  twice updates the regimen instead of duplicating); `GET .../favorites`
  lists; `DELETE .../favorites/{id}` unstars (owner-only).
- **doctor_app**: "Your frequent meds" and "Favorites" render as quick-add
  chips above the medicine list in `add_visit_screen.dart`'s Prescription
  tab. One tap adds a fully-populated `Medicine` row (no dialog) and re-runs
  the inline CDSS check. Favorites use an `InputChip` with a delete ("×")
  affordance that calls `DELETE .../favorites/{id}`.

## Structured dosage builder

- Controlled vocabularies for **frequency**, **route**, and **timing** are
  served from `GET /v1/prescriptions/dosage-options` — plain constants
  (`FREQUENCY_OPTIONS`/`ROUTE_OPTIONS`/`TIMING_OPTIONS` in
  `routers/prescriptions.py`), matched to the doctor_app's pre-existing chip
  wording (`OD`/`BD`/`Stat`, `Eye drop`/`Ear drop`, etc.) rather than
  replaced, to avoid an unrequested UX rename.
- `PrescriptionItem` gained two **additive** nullable columns: `timing`
  (e.g. "After food") and `quantity` (e.g. "10 tablets"). All existing
  columns stay plain strings — the vocab is a client-side picker/chip
  convenience, not a DB enum, so a value outside the list still round-trips.
- **Default resolution** (`packages/domain/lib/utils/dosage_defaults.dart`,
  `resolveDosageDefaults`): when a medicine is selected in the Add Medicine
  dialog, defaults are filled in this order — (1) the doctor's own modal
  regimen for that exact drug from `/prescriptions/frequent`, else (2) the
  curated offline formulary's `commonFrequency`/`commonDuration`
  (`packages/local_cache`'s `medicine_master` table, matched by brand name via
  `DatabaseHelper.searchMedicineMaster`), else (3) blank. Only empty fields
  are filled — the doctor's manual edits are never overwritten.
- **Bug fixed in passing**: the Add Medicine dialog previously stuffed the
  route-chip text into `Medicine.instructions` and sent `medicine_name` as a
  fake `composition` to both the create-prescription payload and the CDSS
  safety-check payload. `Medicine` now has real `composition`/`route`/
  `timing`/`quantity` fields, populated correctly end to end.

## Prescription templates + repeat-last

- **`PrescriptionTemplate`** (`prescription_templates` table): `clinic_id` +
  nullable `doctor_id` (null = clinic-wide, set = personal), `name`,
  `condition`, and `items` (JSON list of item-default dicts — a child table
  wasn't worth it since items are only ever read/written whole). Full CRUD
  under `/v1/prescriptions/templates`.
- **Seeded, not lost**: every new clinic (`POST /v1/auth/doctor/register`)
  gets the same four templates the doctor_app's static
  `PrescriptionTemplates` class (`packages/ui_widgets/lib/utils/templates.dart`)
  always shipped — Fever, Cold & Cough, Diabetes, Hypertension — as
  clinic-wide server rows (`_seed_default_prescription_templates` in
  `routers/auth.py`). The static Dart list is left in place (it's used
  elsewhere and deleting it wasn't asked for); the new server templates are
  the syncable, editable source of truth going forward.
- **`POST /v1/prescriptions/templates/{id}/apply?visit_id=&patient_id=`** —
  creates a **draft** `PrescriptionOrder` pre-filled from the template, for
  an *existing* visit.
- **`POST /v1/prescriptions/repeat-last?patient_id=&visit_id=`** — clones a
  patient's most recent (non-cancelled) order into a new **draft** attached
  to `visit_id`, for one-tap chronic-care repeats.
  - Deviation from the literal task spec: `visit_id` is a **required** query
    param, not optional. `PrescriptionOrder.visit_id` is a non-null FK, and
    every other order-creating endpoint (`create_prescription`,
    `apply_template`) already requires one — cloning onto the *source*
    order's (past) visit instead would silently misattribute the new draft.
  - **doctor_app integration nuance**: `add_visit_screen.dart` builds a new
    visit that doesn't exist server-side until "Save Visit" is tapped, so it
    can't call this endpoint (no `visit_id` yet). Its "Repeat last Rx" button
    instead fetches the patient's latest order via the existing
    `GET /v1/prescriptions?patient_id=&limit=1` and populates the in-memory
    medicine list — the same "manipulate the draft locally, submit once on
    Save" pattern the pre-existing static-template dropdown already uses.
    The dedicated `/repeat-last` and `/templates/{id}/apply` endpoints are
    fully implemented, tested, and ready for any flow that already has a
    visit (e.g. adding a prescription to a past/existing visit).

## Medicine search: ranking + performance

- `GET /v1/medicines/search?q=` now ranks results — exact/prefix match on
  `name` (rank 0/1), then a `name` substring match (2), then
  `short_composition1` (3), then the newly-added `short_composition2` (4) —
  via a SQLAlchemy `case()` expression in `ORDER BY`, so a brand-name hit
  never gets buried under an incidental salt-name match. Still capped at 20.
- **Index**: alembic revision `8d4f2c6b0e55` adds a `pg_trgm` extension +
  three GIN indexes (`name`, `short_composition1`, `short_composition2`) —
  guarded to `dialect.name == "postgresql"`, a no-op on SQLite dev.

## Branded Rx output

- **Decision**: the backend now renders the branded PDF (via
  [reportlab](https://www.reportlab.com/), pure-Python, no native deps),
  replacing the old bare-HTML `/download` response — not the client's
  `pdf_service.dart`. Rationale in `backend/api/src/prescription_pdf.py`'s
  module docstring: `/download` needs one canonical, signed artifact
  regardless of which client asks (doctor app, patient app, a pharmacy
  portal, a browser), and the signing/tamper-hash state that must appear on
  it lives server-side. `pdf_service.dart` is untouched — it still serves a
  genuinely different job: fully offline, on-device print/share straight from
  local SQLite data with no connectivity required.
- **Letterhead**: `Clinic` gained a `logo_url` column. `_resolve_letterhead()`
  prefers a linked `Branch`/`HospitalOrganization` (multi-branch/hospital
  deployments) and falls back to the bare `Clinic` row — the common
  single-clinic `doctor_register` case, which has no Branch/Org. Doctor
  qualifications/specialization/registration number are read from
  `ClinicStaff.permissions` (where `doctor_register` already stashes them —
  an existing, if slightly unusual, convention this reuses rather than adding
  parallel columns).
- **Content**: clinic/doctor letterhead, patient + date, a structured Rx
  item table (medicine + composition, dosage, frequency, timing, route,
  duration, qty), advice/per-item instructions, and a signature block that
  differs by state — a draft shows a "not valid for dispensing" notice;
  signed shows "Digitally signed by Dr. X on <date>" plus the tamper-detection
  hash — with a QR code linking to the verify endpoint.
- **`GET /v1/prescriptions/{id}/verify`** — public, unauthenticated (the
  point of a QR on a printed/PDF Rx is to work for a pharmacist or patient
  without a clinic login). Returns only `order_id`/`status`/`version`/
  `signed`/`signed_at`/`tamper_detected` — no patient/medicine data — and
  re-derives the content hash to flag post-signing tampering. Safe because
  `order_id` is an unguessable random UUID and the response carries no PHI;
  documented here as a deliberate tradeoff.

## Testing

- Backend: `backend/api/tests/test_prescribing_ux.py` (16 tests) plus the
  existing `test_prescription_lifecycle.py` (unaffected, still 6/6).
- Migrations: all five new alembic revisions verified upgrade+downgrade
  clean on SQLite in isolation (stamped at the pre-existing head, then
  up/down through just these five — see the backend commit message for why
  running the *entire* chain from scratch on SQLite doesn't work today: an
  unrelated, pre-existing migration bug (`sa.text("now()")`, Postgres-only
  syntax) blocks it, confirmed via `git stash` to predate this change).
- Frontend: `packages/domain/test/dosage_defaults_test.dart` (5 tests) and
  `apps/doctor_app/test/screens/prescribing_ux_test.dart` (2 widget tests —
  quick-add chips + one-tap add, and the structured dosage builder's new
  fields). The pre-existing `add_visit_flow_test.dart` continues to pass
  unmodified.
