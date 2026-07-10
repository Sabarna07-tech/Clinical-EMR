# UUID-bind audit + decision (2026-07-10)

## The bug class

Several routers filter a `postgresql.UUID(as_uuid=True)` column using a value
pulled straight off a decoded JWT — `token.get("clinic_id")`, `token.get("sub")`,
or a router-local `_get_context()` helper returning them unconverted. JWT
payloads are JSON, so those values are always plain `str`, never `uuid.UUID`,
even though the claim names a UUID primary/foreign key. Binding a raw string
against a UUID column crashes SQLite's bind processor
(`AttributeError: 'str' object has no attribute 'hex'`) and is fragile on
asyncpg. This had already been fixed reactively three times — `vitals.py`,
`visits.py`, then four `prescriptions.py` read endpoints — always after a
previously-untested code path was finally exercised. This pass eliminates the
class instead of the next instance of it.

## Type-level fix: evaluated and rejected

Before sweeping the routers, we tested whether the column type itself could be
made tolerant of a mixed `str`/`UUID` bind, which would make the whole class
impossible by construction. Verified empirically (throwaway script, not from
memory):

- `sqlalchemy.dialects.postgresql.UUID(as_uuid=True)` — crashes on a raw string.
- SQLAlchemy's own generic `sqlalchemy.Uuid(as_uuid=True)` — **same crash**,
  identical traceback.
- `Uuid(as_uuid=False)` — accepts a raw string, but then crashes on a real
  `uuid.UUID` object instead. It just flips which type crashes; nothing built
  in tolerates both.

Making the type itself tolerant would require a custom `TypeDecorator` applied
to every UUID column in `models.py`, `hospital_models.py`, and
`ambulance_models.py` — dozens of columns, a far larger blast radius than the
actual bug, which is confined to a handful of router-level JWT-extraction call
sites. It also isn't obviously migration-free: swapping the column type
touches the Alembic-visible schema surface even if storage is unchanged, and
we have no way to prove it's risk-free against the Postgres/asyncpg path
without a live Postgres run.

**Decision: reject the type-level fix.** Do the coercion sweep instead — fix
it at the one place the bad value is produced (the JWT boundary), not at the
column type. This matches the prompt's own fallback instruction: prefer the
type fix only if it's low-risk and migration-free; otherwise stick with
coercion and document why.

## The shared coercion helper

`security.as_uuid(value: str | UUID | None) -> UUID | None` (`backend/api/src/security.py`):

```python
def as_uuid(value: str | UUID | None) -> UUID | None:
    if value is None:
        return None
    return value if isinstance(value, UUID) else UUID(str(value))
```

Idempotent — safe to call on a value that's already a real `UUID` (or `None`),
so every call site can wrap unconditionally instead of guessing whether a
prior branch already converted it. `security.py` itself was consolidated to
use it in three places that previously had ad-hoc `UUID(x) if isinstance(x, str) else x`
logic: `create_refresh_token`, `get_current_staff_user`, `get_current_patient_user`.

## Audit results

Every file in `src/routers/` (19 files) plus the `admin/` subpackage was read
in full and checked for "a JWT-derived value reaches a SQLAlchemy filter/`==`/FK
assignment against a UUID column."

### Genuine bugs found and fixed (5 files, 6 call sites)

| File | Endpoint | Fix |
| --- | --- | --- |
| `billing.py` | `GET /v1/invoices/` (`list_invoices`) | `actual_clinic_id`/`patient_id` coerced via `as_uuid` before the query |
| `billing.py` | `GET /v1/invoices/{id}` (`get_invoice`) | `actual_clinic_id = as_uuid(token.get("clinic_id"))` |
| `clinical_safety.py` | `GET /v1/safety/patient/{id}/allergies` (`get_patient_allergies`) | `actual_clinic_id = as_uuid(token.get("clinic_id"))` |
| `patients.py` | `GET /v1/patients/me` (`get_me`) | `patient_id = as_uuid(token.get("sub"))` |
| `reminders.py` | `GET /v1/reminders/` (`list_reminders`) | `actual_clinic_id`/`patient_id` coerced via `as_uuid` |
| `reports.py` | `GET /v1/reports/` (`list_reports`) | had a local `_clinic_uuid()` helper doing the right thing for `clinic_id` already; `patient_id` was still raw. Removed the redundant local helper in favor of `as_uuid` everywhere in the file (3 call sites: `list_reports`, `get_report`, `download_report`) and added the missing `patient_id` coercion |

### Ad-hoc sprinkles consolidated to the shared helper (no behavior change)

Already fixed in earlier sessions with inline `UUID(str(...))` /
`isinstance(x, str)` guards instead of a shared helper. Consolidated for "one
canonical coercion":

- `vitals.py` — `_get_context()`, plus `recorded_by` assignment.
- `prescriptions.py` — `list_prescriptions`, `get_prescription`,
  `list_prescription_versions`, `download_prescription` (5 inline
  `UUID(str(token.get(...)))` sites).

### Confirmed already safe (no changes)

- `visits.py`, `records.py`, `appointments.py`, `ambulance.py` — already used
  `as_uuid`/equivalent coercion from prior fixes.
- `auth.py` — `logout` already guarded correctly.
- `notifications.py`, `telehealth.py` — only ever do pure Python
  string-equality comparisons (`str(x) != str(y)`), never pass a raw token
  value into a SQLAlchemy `.filter()`.
- `staff.py`, `doctors.py`, `medicines.py`, `diagnoses.py`, `audit_log.py`,
  `ai.py` — zero `token.get(...)` usage; rely on
  `Depends(get_current_staff_user)` returning a real ORM `ClinicStaff` object.
- `admin/*.py` — `AdminContext`/`get_admin_context` derive `org_id`/`branch_id`
  entirely from real ORM `Branch`/`ClinicStaff` objects, never the raw JWT
  dict — architecturally immune to this bug class by construction.
- Patient-side pure-Python permission checks (`verify_patient_access`, the
  local `_verify_patient_access` in `patients.py`) do string equality only and
  never touch the DB — safe as-is, untouched.

## Guardrail tests added

`backend/api/tests/test_uuid_bind_smoke.py` (10 tests) — one per previously
**zero-coverage** endpoint from the table above, hitting each with a staff
token and, where the endpoint accepts one, a patient token too:

- `list_invoices` (staff token; patient token + `patient_id` filter)
- `get_invoice` (staff token)
- `get_patient_allergies` (staff token)
- `get_me` (patient token — the only caller type it accepts)
- `list_reminders` (staff token; patient token)
- `list_reports` (staff token + `patient_id` filter; patient token)
- `get_report` (staff token)

Verified these tests actually catch the regression they guard against: with
the `list_invoices` coercion temporarily reverted, both invoice tests failed
with the exact `AttributeError: 'str' object has no attribute 'hex'` bind
crash; restoring the fix made them pass again.

## Result

- Backend suite: 202/202 passing (192 baseline + 10 new smoke tests).
- No router passes a raw JWT string into a UUID-column filter/value anymore —
  every extraction path goes through `as_uuid`.
- No schema migration; no auth/tenant-logic changes; only the type of the id
  used in queries changed.
