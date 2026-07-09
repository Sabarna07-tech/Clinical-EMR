# Claude Code prompt — Fix: prescription tamper-verification + vitals clinic_id UUID

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Two independent tasks; do them in order, each gated on a green suite and its own commit. **Stop at the STOP marker.**

---

You are working in **PulseDesk** (FastAPI + async SQLAlchemy backend). Baseline: backend `pytest` **165 passing, 0 errors**. Keep it green; add tests; no unrelated refactors; preserve multi-tenant `clinic_id` isolation. Update the README test count at the end.

## Task 1 — Actually verify the prescription tamper hash (integrity)
**Problem:** `src/routers/prescriptions.py` computes `content_hash = _compute_content_hash(order.items)` when a doctor **signs** an order, but that hash is **never recomputed or compared anywhere** — so the advertised tamper detection detects nothing. If a signed order's items were altered by any path/bug, no consumer notices.

**Fix:**
1. Add a helper, e.g. `_verify_content_hash(order) -> bool`, that recomputes `_compute_content_hash(order.items)` and compares to the stored `order.content_hash` (only meaningful once `status != 'draft'` / after signing).
2. **Verify at every consumption point** of a signed order — `download_prescription`, `resend_to_pharmacy`, `mark_dispensed` (and any endpoint that treats the order as authoritative). On mismatch: refuse with `409 Conflict` (detail like "Prescription integrity check failed") and write an `audit_logs` entry (`action="prescription_tamper_detected"`, include order id) so it's traceable. Do **not** expose hash internals in the client error.
3. **Guard immutability:** ensure there's no API path that mutates items/fields of a non-`draft` order. If one exists, block it (edits must go through `revise`, which already versions). While here, make `revise_prescription` reject revising an order whose status is terminal in a way that shouldn't be revised (e.g. already `cancelled`/`dispensed`) — or explicitly document why it's allowed; pick the safe default (only revise `signed`/`sent_to_pharmacy`).
4. Keep `_compute_content_hash` deterministic and order-insensitive to item list ordering if it isn't already (sort items by a stable key before hashing) so a benign reordering doesn't false-positive.

**Tests:** sign → download/dispense succeeds and passes verification; simulate tampering (mutate a signed order's item in the DB/session, or force a hash mismatch) → download/dispense/resend returns `409` and writes the tamper audit row; a normal signed order dispenses fine; revise on a disallowed status is rejected.
**Commits:** `feat(prescriptions): verify content_hash at consumption (tamper detection)`, `test(prescriptions): tamper detection + revise status guard`.

## Task 2 — Fix vitals `clinic_id` string-vs-UUID binding
**Problem:** `src/routers/vitals.py` `_get_context` returns `clinic_id` as a **str** (unlike the now-fixed `appointments.py`/`ambulance.py`, which return `UUID`). The patient-vitals path binds that str against the UUID `clinic_id` column (e.g. `VitalSign.clinic_id == clinic_id` at ~line 84), the same pattern that produced 500s in appointments on SQLite/asyncpg.

**Fix:**
1. Make `vitals.py` `_get_context` return `clinic_id` as a `UUID` (`UUID(str(token.get("clinic_id")))`), matching `appointments.py`/`ambulance.py`. Verify every use in the file still type-checks (comparisons, patient/staff lookups).
2. **Quick consistency sweep (don't mass-rewrite):** grep the other routers for helpers that pass a raw `str` token `clinic_id` into a `Model.clinic_id == ...` filter. For any that a test doesn't already cover, add a coercion **only where it's actually a str bound to the UUID column**, mirroring `records.py`'s `_clinic_uuid`. If a router is already green and passes the value through safely, leave it — the goal is correctness, not churn. Note in the summary which routers you touched and which you deliberately left.

**Tests:** a patient lists their own vitals (the previously-suspect path) → `200` with correct rows, proving no str/UUID bind error; cross-patient/cross-clinic access still rejected.
**Commits:** `fix(vitals): return clinic_id as UUID to avoid str/UUID bind error`, `test(vitals): patient vitals list + isolation`.

## Acceptance criteria
- Tampered signed prescriptions are refused (`409`) at download/dispense/resend and produce a tamper audit row; clean ones flow normally.
- No API path mutates a non-draft order's items; `revise` status guard in place.
- Vitals `_get_context` returns `UUID`; the patient-vitals path works; isolation intact.
- All 165 existing tests pass plus the new ones; README test count updated.
- Focused commits as listed.

## STOP
After it's green, **stop and summarize**: the consumption points now verifying the hash, the tamper-audit action name, the revise guard decision, which routers Task 2 touched vs left, and the final test count. Do not start feature work (auto-dispatch / FCM) — that's a separate track.
