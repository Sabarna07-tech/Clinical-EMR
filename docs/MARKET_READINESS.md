# Market Readiness Snapshot (2026-07-10)

A candid checklist for "can we ship this?" — distinct from
[`IMPLEMENTATION_STATUS.md`](IMPLEMENTATION_STATUS.md) (the phased build-out
log) and [`CLOUD_MIGRATION_RUNBOOK.md`](CLOUD_MIGRATION_RUNBOOK.md) (the
detailed deploy playbook, which this doc points to rather than repeats).

## Production-ready

- **Auth**: OTP login, anti-enumeration on login `request-otp` (identical
  response for registered/unregistered numbers), reveal-after-verify patient
  registration, 15-min access / 7-day rotating refresh tokens. Refresh rotation
  now revokes the old row (`revoked_at`) in addition to the JTI blacklist, and
  `/refresh` no longer collapses genuine DB/infra errors into a misleading 401.
- **Session persistence**: `packages/api_client`'s `AuthHttpClient` gives
  silent 401→refresh→retry, single-flight refresh, and clean logout-on-failure
  to `doctor_app` and `patient_app`. **`admin_app` has not adopted it yet** —
  its sessions still break at the 15-minute access-token mark (see Known Gaps).
- **Multi-tenant isolation**: `clinic_id` scoping on every clinical table,
  `org_id`/`branch_id` scoping on the admin side, both covered by dedicated
  cross-tenant tests (`test_multi_tenant_access.py`, `test_admin_api.py`'s
  cross-org test, `test_pagination.py`'s isolation test).
- **List-endpoint bounds**: every list endpoint (vitals, records, visits,
  patient prescriptions, appointments, staff, reports, reminders, billing,
  ambulance, audit log, patients, doctors) now has a hard page-size cap and a
  stable `order_by`. Previously two endpoints (vitals, records) were fully
  unbounded — a real perf/DoS exposure at scale.
- **AI service auth**: `backend/ai-service` now requires a JWT bearer token
  (reusing the main API's `JWT_SECRET`), mandatory in production. It had none
  before this batch.
- **UI resilience**: `packages/ui_widgets`' `AsyncStateView` gives a consistent
  loading/empty/error-with-retry treatment; adopted on one primary screen per
  app (admin staff invites, patient records, doctor appointment inbox) as a
  reference pattern for the rest.
- **Test depth**: backend 186, ai-service 8, doctor_app 171, patient_app 23,
  admin_app 2, `api_client` 10, `domain` 6, `ui_widgets` 5. Every persona now
  has at least one happy-path integration test (patient book→pay, doctor
  visit→prescription→sign, admin branch/staff CRUD) plus cross-tenant and
  not-found/validation negative cases.

## Known gaps found *while* hardening (fixed)

Two latent bugs surfaced only because this batch added the first tests to
exercise these exact paths — worth knowing about since the pattern may recur:

- `POST /v1/invoices/`, `POST /v1/prescriptions/`, and
  `PATCH /v1/prescriptions/{id}/sign` all returned their ORM object after a
  bare `await db.refresh(x)`, which doesn't eager-load the relationship
  (`line_items` / `items`) that the response schema serializes. Pydantic's
  lazy-load then hit the DB outside an async context and 500'd
  (`MissingGreenlet`). Fixed by re-fetching through each router's existing
  eager-load helper instead.
- `vitals.py` and `visits.py` extracted `clinic_id` from the JWT as a raw
  string and filtered a UUID column with it directly, which crashes SQLite's
  UUID bind processor. `records.py`/`appointments.py` already had the fix;
  applied the same pattern here.

**Not yet fixed, flagged as follow-up**: `prescriptions.py`'s
`revise`/`resend`/`dispense` endpoints share the exact same
refresh-then-return shape as `create`/`sign` (which were broken) — likely the
same bug, but no test yet exercises those three to confirm or fix against.

## Outstanding — human-only items (cannot be automated by an agent)

These require access to real infrastructure, third-party dashboards, or a
judgment call only a human can make. None of this batch's work unblocks them;
none of them block continued development against SQLite/dev config.

1. **Rotate the leaked Gemini key** (and the Supabase DB password — both were
   briefly pasted into `backend/api/.env.example` on disk; never committed to
   git history, but exposure on disk alone warrants rotation). See
   `CLOUD_MIGRATION_RUNBOOK.md` line 33.
2. **Supabase backups + PITR**: enable automated daily backups and
   Point-in-Time Recovery, then **rehearse an actual restore** into a scratch
   project. Record RPO/RTO. Currently unconfigured.
3. **Least-privilege DB role**: create an application role scoped to the
   schema instead of using the Supabase admin/owner credentials.
4. **DLT sender ID + approved template**: `SmsSender` (`Msg91SmsSender`) is
   code-complete, but Indian carriers require a registered DLT sender ID and
   pre-approved message template before OTP SMS will actually deliver in
   production.
5. **Redis** for Phase 2b (global rate limiting) and Phase 5 (WebSocket fan-out
   for telehealth signaling + ambulance tracking across instances). Explicitly
   **not added in this batch** per instruction — the deployment must stay
   pinned to one Fly.io machine / `WEB_CONCURRENCY=1` until this lands.
6. **CORS / JWT deploy config**: `docker-compose.yml` sets `JWT_SECRET_KEY`
   but the code reads `JWT_SECRET` — a name mismatch that silently falls back
   to a random per-boot key, invalidating every token on restart. Also lock
   down `allow_origins=["*"]` to an explicit `CORS_ORIGINS` allowlist before
   any real web origin depends on cookies/credentials.

## Explicitly out of scope for this batch (per instruction)

No deployment, no Redis, no scaling past one instance. `admin_app` service-layer
extraction (13 screens still call a hand-rolled, non-injectable `AdminApiClient`
directly) is the next planned engineering pass, not an ops item — see
`docs/prompts/PROMPT_admin_app_services_and_session.md`.
