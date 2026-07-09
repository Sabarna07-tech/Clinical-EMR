# Claude Code prompt — Fix: OTP permanent-lockout + login enumeration

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit focused, **stop at the STOP marker**. Auth-flow correctness/security only.

---

You are working in **PulseDesk** (FastAPI backend, `src/routers/auth.py`). This run fixes two related auth issues in the OTP flow. Do not change token issuance, JWT, or the SMS provider work.

## Problem 1 — permanent OTP lockout (correctness, Medium)
In `generate_and_store_otp`, when an existing **unconsumed** `OtpChallenge` has `attempts >= 5`, the function raises `429` — but it **never accounts for expiry** and never resets that row. Because the lookup filters only on `consumed_at IS NULL`, an expired-but-unconsumed challenge keeps matching, so after 5 failed verifies the user can **never request a fresh OTP** (every `request-otp` keeps hitting the same locked row). That's a permanent lockout until the DB row is manually cleared.

The intended design: the 5-attempt lockout lives on **verify** (to stop brute force) and forces the user to *request a new code*. So **requesting** a new OTP must always be a valid recovery path (already rate-limited to `10/minute` by slowapi).

**Fix:** `generate_and_store_otp` must always be able to mint a fresh code:
- If an unconsumed challenge exists, **reset** it — new `code_hash`, new `expires_at`, `attempts = 0` — whether or not it was expired. Do **not** `429` here.
- Keep the brute-force guard on **verify** (`attempts >= 5 → 429`), which now works because a new request clears it.
- Rely on the existing `10/minute` request-otp rate limit for abuse protection. (Optionally add a matching per-route limit to `verify-otp` if none exists.)

## Problem 2 — account enumeration on login (security, Low–Med)
`request-otp` returns `404 "Phone number not registered"` when the phone isn't a known staff member (and the patient login path likely mirrors this). That lets an attacker enumerate which phone numbers have accounts.

**Fix:** the **login** OTP-request endpoints (staff `request-otp` and patient `request-otp`) must return an **identical generic response** whether or not the phone is registered — e.g. `200 {"message": "If this number is registered, an OTP has been sent."}` — and simply skip generation/send when there's no account. Keep responses and status codes indistinguishable. Reuse the same anti-enumeration stance already applied to send-failures.
- Scope: **login** request-otp endpoints only. Leave explicit **registration** endpoints (`patient/register`, `doctor/register`) as-is — registration inherently reveals uniqueness and is a separate, accepted tradeoff; don't change their contracts.
- Keep `DEBUG_OTP_MODE` behavior for dev (still return `dev_otp` when set) and the mock/`123456` dev path intact.
- Note (don't over-engineer): a timing side-channel remains (real accounts incur SMS latency). Acceptable for now; a later hardening could equalize timing.

## Ground rules
- Keep the suite green (baseline backend `pytest` 151). Add tests; don't weaken existing ones. Watch for existing tests that assert the old `404` on unregistered login — update them to the new generic contract intentionally, and note the change.
- No unrelated refactors. Preserve multi-tenant `clinic_id` scoping in the lookups.

## Tests (add these)
- **Lockout recovery:** drive 5 failed verifies (→ `429`), then a fresh `request-otp` succeeds and a new correct OTP verifies successfully. Prove the user is not permanently locked.
- **Expired challenge:** an expired unconsumed challenge is replaced by a new `request-otp` (no stale `429`).
- **Enumeration:** login `request-otp` for a registered vs unregistered phone returns the **same** status + body; an unregistered phone creates no `OtpChallenge` and triggers no SMS send.
- Existing OTP/auth tests still pass (adjust only the ones that encoded the old `404`).

## Acceptance criteria
- After 5 failed verifies + expiry, a user can always recover via a new `request-otp`; no permanent lockout path remains.
- Login `request-otp` responses are identical for registered/unregistered numbers; verify brute-force lockout still holds.
- All existing tests pass (with the intentional `404→generic` test updates) plus the new ones.
- Update the README backend test count to the new total (it was stale at 144; set it to the current number).
- Focused commits (e.g. `fix(auth): OTP request always recovers from verify lockout`, `fix(auth): non-enumerating login OTP requests`, `test(auth): lockout recovery + enumeration`, `docs(readme): backend test count`).

## STOP
After it's green, **stop and summarize**: the lockout fix, the enumeration change and which endpoints it touched (and which it deliberately didn't), test count, and any tests whose expected response you changed. Do not start the appointment double-booking or webhook idempotency findings — separate runs.
