# Claude Code prompt — Real SMS/OTP delivery provider

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit in focused steps, and **stop at the STOP marker**. This run wires real OTP delivery only — no Redis, no deployment, no other phases.

---

You are working in **PulseDesk** (FastAPI + async SQLAlchemy backend). Context: `docs/CLOUD_MIGRATION_RUNBOOK.md`. This run does **one thing**: make OTP codes actually deliver over SMS in production, behind a pluggable provider, while keeping the existing mock behavior for dev/test. Without this, a production deploy cannot log anyone in.

## Why
In `backend/api/src/routers/auth.py`, `generate_and_store_otp(phone, purpose, db)` generates + hashes + stores the OTP but its only "delivery" is `logger.info("MOCK SMS: OTP for … is …")`, and that line is skipped when `ENV=production`. So in production an OTP is created and **never sent anywhere** — login is impossible. The `123456` dev fallback and `DEBUG_OTP_MODE` are also disabled in prod (correct). We need a real sender.

## Ground rules
- Keep the suite green. Baseline: backend `pytest` 118 passing. Add tests; don't weaken existing ones. **Never hit a real SMS network in tests** — inject a fake sender.
- Dev/test behavior must be **unchanged** by default: mock sender that logs `MOCK SMS: …` with a masked phone; `123456` deterministic OTP for tests; `DEBUG_OTP_MODE` still returns `dev_otp`.
- Security/PHI: never log the OTP when `ENV=production`; always mask phone numbers in logs (reuse `_mask_phone`); never leak provider errors or whether a phone exists to the client. Keep the existing `10/minute` rate limits on OTP endpoints.
- Mirror existing conventions (env-driven config, async I/O via `httpx` which is already a dependency, tests via `TestClient` + SQLite). Don't add heavy deps; `httpx` is enough.

## Implement
1. **SMS abstraction** — new module `src/sms.py`:
   - An `SmsSender` protocol/ABC with `async def send_otp(self, phone: str, otp: str) -> None` (or a generic `async def send(self, phone: str, message: str)`), with a bounded timeout.
   - `MockSmsSender` — logs the masked phone (and the OTP only when `ENV != production`), reproducing today's behavior. Default in dev/test.
   - A real adapter — **`Msg91SmsSender`** (India-first; supports DLT sender ID + template/flow) as the primary, using `httpx.AsyncClient`. Structure it so a second provider (e.g. `TwilioSmsSender`) can be added without touching callers. Read credentials/sender-id/template-id from env.
   - A factory `get_sms_sender()` selecting by `SMS_PROVIDER` (`mock` default; `msg91`/`twilio` in prod). Make it injectable as a FastAPI dependency (or a module-level accessor the tests can monkeypatch/override) so tests can supply a fake.
2. **Wire delivery into `generate_and_store_otp`**: after the OTP is stored, send it via the configured sender. Keep the mock `logger.info("MOCK SMS: …")` path for non-prod. On a provider send failure: log masked + a generic error, and surface a generic failure to the caller (e.g. HTTP 502 "Could not send OTP, please try again") — identical for every phone so it can't be used for account enumeration. Do not change the OTP generation/verification logic.
3. **Config / fail-fast**: extend the Phase 1 `validate_production_config` so that `ENV=production` with `SMS_PROVIDER != mock` requires the provider's vars (e.g. `MSG91_AUTH_KEY`, `MSG91_SENDER_ID`, `MSG91_TEMPLATE_ID`). `SMS_PROVIDER=mock` (or unset in dev) requires nothing. Guard against shipping prod with the mock sender: if `ENV=production` and `SMS_PROVIDER=mock`, fail fast with a clear message (a prod build must configure a real provider).
4. **Docs**: add the SMS env vars to the README/runbook env table and mark the runbook's "real SMS provider" blocker (Phase 4 prereq) as addressed. Note the India **DLT** requirement (registered sender ID + approved template) as an operational prerequisite.

## Tests (add these)
- `generate_and_store_otp` calls the injected sender's `send_otp` with the correct phone and the generated OTP (use a fake sender capturing calls); dev path still logs the mock line and uses `123456`.
- Provider selection: `SMS_PROVIDER=mock` → `MockSmsSender`; `SMS_PROVIDER=msg91` → the MSG91 adapter (constructed, not called over the network).
- Failure path: a fake sender that raises → the OTP endpoint returns the generic failure (same response for any phone), and no OTP is leaked in the response or logs.
- Config: `ENV=production` + `SMS_PROVIDER=msg91` with missing keys fails fast at startup; `ENV=production` + `SMS_PROVIDER=mock` fails fast; dev needs no SMS vars.
- Existing auth/OTP tests still pass unchanged (mock default).

## Acceptance criteria
- Default dev/test behavior byte-for-byte unchanged; all 118 existing tests pass plus the new SMS tests.
- In production, requesting an OTP triggers a real provider call (verified via injected fake in tests); no OTP or unmasked phone in prod logs.
- No provider internals or existence signals leak to clients; OTP rate limits intact.
- A prod config without a real SMS provider refuses to start.
- Focused commits (e.g. `feat(sms): pluggable SmsSender + MSG91 adapter`, `feat(auth): deliver OTP via SMS sender`, `feat(config): require SMS provider in prod`, `test(sms): senders + failure + config`, `docs: SMS env vars`).

## STOP
After commits are green, **stop and summarize**: files changed, new env vars, the providers implemented, how dev/test stays on mock, and test counts. Do **not** start Phase 2b (Redis), Phase 3 (data layer), or Phase 4 (deploy) — those are separate reviewed runs.
