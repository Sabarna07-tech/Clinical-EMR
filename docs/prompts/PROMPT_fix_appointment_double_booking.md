# Claude Code prompt — Fix: prevent appointment double-booking

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit focused, **stop at the STOP marker**.

---

You are working in **PulseDesk** (FastAPI backend). This run closes a booking-integrity gap: two patients can currently reserve the **same doctor at the same date+time**.

## Problem
`src/routers/appointments.py` → `create_appointment` validates that the patient and doctor exist, then inserts the row. It never checks whether that doctor+date+time is already taken, and there's no DB constraint (`Appointment` in `models.py` has none for this). So the same slot can be booked repeatedly, and concurrent requests race.

## Fix (defense in depth: app check + DB constraint)
1. **Application-level conflict check** in `create_appointment`: before insert, query for an existing appointment with the same `clinic_id`, `doctor_id`, `appointment_date`, `appointment_time` whose `status` is **not** a terminal/free state (`cancelled`, `rejected`). If found → `409 Conflict` with a clear "slot already booked" detail. Preserve existing clinic isolation and the patient-can-only-book-self rule.
2. **DB-level guard (partial unique index)** via a new Alembic migration: a **unique index** on `(clinic_id, doctor_id, appointment_date, appointment_time)` that applies only to active rows — i.e. `WHERE status NOT IN ('cancelled','rejected')`. Use a partial index so a slot freed by cancellation can be re-booked. Alembic supports both dialects: pass `sqlite_where=` and `postgresql_where=` so it works on the SQLite test DB and on Postgres. Set `down_revision` to the current head (run `alembic heads` to confirm; do not guess).
3. **Race safety:** wrap the insert so a concurrent insert that trips the unique index raises `IntegrityError`, caught and returned as the same `409` (mirror the existing `IntegrityError → 409` handling already in `create_appointment`). This makes the DB the final arbiter even under concurrency (also addresses the appointment half of the concurrency finding).
4. **(Optional, only if low-risk)** validate that `appointment_time` corresponds to an active `DoctorSlot`/`SlotOverride` for that weekday; if this adds much complexity or risks existing tests, skip it and note it as a follow-up rather than force it.

## Ground rules
- Keep the suite green (baseline backend `pytest` 154; note the 5 pre-existing `test_admin_api.py` `MissingGreenlet` errors are environmental and unrelated — don't chase them here, but don't add new failures). Add tests.
- `alembic upgrade head` must succeed on SQLite (dev/test) and be correct for Postgres; provide a working `downgrade`.
- No unrelated refactors; keep the endpoint contract otherwise stable.

## Tests (add these)
- Booking the same doctor+date+time twice → first `201`, second `409`.
- A slot **cancelled** (or rejected) can be re-booked → `201` (proves the partial index / status filter works).
- Different time or different doctor → both `201` (no false conflict).
- Cross-tenant: same date/time in a different clinic does not conflict.
- Migration: `alembic upgrade head` then `downgrade` runs clean on SQLite.

## Acceptance criteria
- Double-booking is impossible at both the app layer (clear `409`) and the DB layer (partial unique index), while cancelled slots remain re-bookable.
- Concurrent duplicate inserts resolve to `409`, not a 500 or a duplicate row.
- All 154 existing tests pass plus the new ones; migration up/down clean on SQLite.
- Update the README backend test count to the new total.
- Focused commits (e.g. `feat(appointments): reject double-booking (409 + partial unique index)`, `feat(migration): partial unique index on active appointment slots`, `test(appointments): double-booking + re-book after cancel`, `docs(readme): test count`).

## STOP
After it's green, **stop and summarize**: the conflict rule, the partial-index definition and how cancelled slots stay re-bookable, migration id + down_revision, whether you did the optional slot validation, and the test count. Do not start the Stripe webhook idempotency finding — that's the next run.
