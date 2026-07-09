# Claude Code prompt — Overnight hardening batch (sequential, gated)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. This is an **unattended batch**: work the tasks **in order**, one at a time. Do not ask questions — apply the documented judgment. Stop only at the final STOP.

---

You are working in **PulseDesk** (FastAPI + async SQLAlchemy backend, three Flutter apps). Execute the tasks below **in order**. This runs unattended, so follow these global rules exactly.

## Global rules (apply to every task)
1. **One task at a time, gated.** For each task: implement → run the full backend suite `DATABASE_URL="sqlite+aiosqlite:///./test.db" pytest -q` → it must be **green** → make the task's focused commit(s). Only then move to the next task.
2. **Never break the baseline.** Current baseline: backend `pytest` **154 passing**, plus **5 pre-existing `test_admin_api.py` `MissingGreenlet` errors** that are environmental (Task 5 addresses them). Do not let any task introduce *new* failures. If a task would, revert that task's changes and mark it skipped.
3. **Blocked ≠ stop.** If a task can't be completed safely (unexpected failures you can't resolve, missing infra, risky ambiguity), **revert that task's working changes, leave the tree clean, write a short note on why it was skipped, and continue to the next task.** One blocked task must not halt the batch.
4. **Migrations:** any new Alembic migration must set `down_revision` to the **current head** (run `alembic heads`; do not guess), must `upgrade`+`downgrade` cleanly on SQLite, and be correct for Postgres. Prefer dialect-portable constructs (`sqlite_where=`/`postgresql_where=` for partial indexes).
5. **Discipline:** mirror existing patterns; preserve multi-tenant `clinic_id` isolation and existing auth; no unrelated refactors; add tests for every change; update the README backend test count at the end. Commit per task with clear messages. Keep commits on `main` per this repo's convention.
6. **Final report only** at the very end (see STOP): per-task status (done/skipped + why), commits, and the final test count.

---

## Task 1 — Prevent appointment double-booking
*(If a prior run already added this — an app-level slot-conflict `409` plus a partial unique index on appointments — verify it's present and tests exist, then mark Task 1 "already done" and continue.)*

**Problem:** `src/routers/appointments.py` `create_appointment` validates patient+doctor existence but never checks the doctor+date+time is free, and `Appointment` (models.py) has no constraint — so the same slot can be booked repeatedly and concurrent requests race.

**Fix (defense in depth):**
- App check: before insert, reject with `409` if an appointment with the same `clinic_id`, `doctor_id`, `appointment_date`, `appointment_time` exists whose `status` is not in (`cancelled`, `rejected`). Keep clinic isolation + patient-books-self rule.
- DB guard: new migration adding a **partial unique index** on `(clinic_id, doctor_id, appointment_date, appointment_time)` `WHERE status NOT IN ('cancelled','rejected')` (dialect-portable). A concurrent insert that trips it must be caught (`IntegrityError`) and returned as the same `409`, mirroring the existing IntegrityError handling.
- Cancelled/rejected slots remain re-bookable.

**Tests:** double-book → 201 then 409; re-book after cancel → 201; different time/doctor → both 201; other clinic same slot → no conflict; migration up/down clean on SQLite.
**Commits:** `feat(appointments): reject double-booking (409 + partial unique index)`, `test(appointments): double-booking + re-book after cancel`.

---

## Task 2 — Make the Stripe webhook idempotent
**Problem:** `src/routers/billing.py` `stripe_webhook` verifies the signature (good) but is **not idempotent** — a redelivered `payment_intent.succeeded` re-applies `amount_received` (the `min(total)` cap limits but doesn't prevent mis-reconciliation of partial payments); there's no processed-event dedup.

**Fix:**
- New table (migration) e.g. `processed_stripe_events(event_id PRIMARY KEY/unique, type, received_at)`.
- At the top of the handler, after `construct_event`, attempt to record `event["id"]`; if it already exists, **short-circuit** and return `{"received": True}` without re-applying. Use the unique constraint + `IntegrityError` (or an existence check) so concurrent duplicate deliveries are safe.
- Keep signature verification and the existing reconciliation logic otherwise unchanged.

**Tests (mock Stripe `construct_event`):** a `payment_intent.succeeded` event applies once; **re-delivering the same event id** does not change `paid_amount` a second time; a different event id still applies; invalid signature still 400.
**Commits:** `feat(billing): idempotent Stripe webhook via processed-event dedup`, `feat(migration): processed_stripe_events table`, `test(billing): webhook idempotency`.

---

## Task 3 — Atomic ambulance assignment (concurrency-safe, portable)
**Problem:** `src/routers/ambulance.py` `assign_ambulance` does check-then-set on `ambulance.status == "available"` then sets `on_trip`. Two concurrent dispatchers can both pass the check and double-assign one vehicle.

**Fix (portable, no row locks — works on SQLite + Postgres):**
- Replace the read-modify-write with an **atomic conditional UPDATE**: `UPDATE ambulances SET status='on_trip' WHERE id=:id AND clinic_id=:clinic AND status='available'` and inspect `rowcount`. If `rowcount == 0`, the vehicle was not available (or not this clinic's) → `409`/`404` as appropriate. Only proceed to attach the ambulance to the request when the conditional update won the race.
- Keep the request-status guard (`req.status == "requested"`), audit log, notification, and the rest of the flow intact. Do the ambulance flip and the request update in one transaction.

**Tests:** normal assign still works; assigning an already-`on_trip`/`maintenance` vehicle → 409; a simulated "already taken" (pre-set status) → 409, and the request is not left half-assigned. (No need to spin real threads — assert the conditional-update path via state.)
**Commits:** `fix(ambulance): atomic conditional assignment to prevent double-dispatch`, `test(ambulance): assignment race guard`.

---

## Task 4 — Idempotency/consistency sweep on ambulance status transitions (small)
**Only if quick and low-risk; otherwise skip-and-note.** Verify the ambulance lifecycle `PATCH /requests/{id}/status` frees the vehicle exactly once on `completed`/`cancelled` and can't be driven from a terminal state (the `VALID_TRANSITIONS` map should already prevent this). Add a test that a second `completed`/`cancelled` transition is rejected (`409`) and does not create a second invoice or double-free a vehicle. If the current code already guarantees this, just add the regression test.
**Commit:** `test(ambulance): terminal-state transitions are rejected (no double invoice)`.

---

## Task 5 — Green the baseline: fix the 5 `test_admin_api.py` `MissingGreenlet` errors
**Problem:** 5 admin tests error with SQLAlchemy `MissingGreenlet` (a lazy attribute/relationship access happening outside the async greenlet context — often ORM lazy-load after commit with `expire_on_commit`, or the test seeding via the sync session while the endpoint accesses relationships async). They fail even at baseline.

**Fix:** reproduce, find the exact lazy-load/async-context trigger, and resolve it the least-invasive way — e.g. eager-load with `selectinload`/`joinedload` on the offending query, or access needed attributes inside the async session, or align the admin test harness with the working pattern in `test_ambulance_api.py` (async_sessionmaker + NullPool; seed via the sync `TestingSessionLocal`). If the root cause is a real endpoint bug (relationship lazy-loaded after the response), fix the endpoint; if it's purely test-harness, fix the harness. **Guardrail:** if after genuine effort the cause is an unfixable platform-only quirk, document the finding precisely and skip — do not hack tests to false-green.
**Commit:** `fix(tests/admin): resolve MissingGreenlet (eager-load / async-context)` (or a documented skip note).

---

## Task 6 — Add secret scanning to CI (Phase 0 leftover)
**Problem:** the `.env.example` secret leak earlier had no automated guard. Add **gitleaks** to CI so committed secrets are caught.

**Fix:** add a gitleaks job to the existing GitHub Actions (`.github/workflows/backend.yml` or a new `security.yml`) running on push/PR to `main`, using the official gitleaks action with a sensible default config; ensure `.env` stays gitignored and `.env.example` holds only placeholders. Don't block on historical findings if they're just the placeholder file — tune the config so the pipeline is green on the current clean tree.
**Commit:** `ci(security): add gitleaks secret scanning`.

---

## STOP (final report)
After all tasks, **stop** and produce one summary: for each task — **done / already-done / skipped (why)** — the commits made, any migrations (ids + down_revision), the final backend test count (update the README to match), and whether the 5 admin errors are resolved. List anything you deliberately deferred. Do not deploy, do not add Redis, do not scale past one instance.
