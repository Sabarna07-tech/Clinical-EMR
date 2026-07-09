# Claude Code prompt — Close patient OTP enumeration without breaking onboarding

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained; touches backend + the patient Flutter app. Keep both suites green, commit focused, **stop at the STOP marker**.

---

You are working in **PulseDesk**. Goal: remove the **account-enumeration oracle** on patient login while **preserving new-patient onboarding**. Do NOT simply strip `registration_required` — that breaks the app's routing. Instead, move the new-vs-existing signal to **after OTP verification**, so registration status is only revealed to a caller who has proven possession of the phone.

## Background
`src/routers/auth.py` `patient_request_otp` returns `registration_required: true/false` (+ `clinic_id`) **before** any verification, letting anyone probe which phone numbers have accounts. The patient Flutter app (`patient_auth_provider.dart`, `patient_login_screen.dart`) branches on `registration_required` to route new users to the registration screen. Staff `request-otp` was already made non-enumerating in a prior run; this run does the patient side correctly.

## Design (recommended: reveal-after-verify)
Unify to: **enter phone → always receive an OTP → verify → the (now-authenticated) response says whether a profile must be completed.**
1. **`patient/request-otp`**: always attempt to send an OTP and return an identical generic response (`{"message": "If this number can receive OTP, a code has been sent."}`) with **no** `registration_required` / `clinic_id` pre-auth signal. Keep the existing `10/minute` rate limit (mitigates SMS abuse from sending to unknown numbers). Preserve `DEBUG_OTP_MODE` `dev_otp` for dev.
   - Because we now OTP unregistered numbers, ensure a challenge is created keyed by phone alone (no account needed) — reuse `generate_and_store_otp`.
2. **`patient/verify-otp`**: on a **correct** OTP, if a `Patient` exists for that phone → return the patient + tokens as today. If **no** patient exists → return an authenticated "registration required" state — e.g. `200 {"registration_required": true, "registration_token": <short-lived scoped JWT>}` — where the token authorizes **only** completing registration for that verified phone. This moves the signal behind proof-of-possession.
3. **`patient/register`** (profile completion): accept the `registration_token` (or continue to accept the existing path) to create the patient for the verified phone, then issue normal tokens. Ensure a number can't be used to hijack an existing account (if a patient already exists, registration must fail/º login instead).
   - If a short-lived scoped token is too invasive, an acceptable simpler variant: keep `register` as-is but only allow it immediately after a successful verify for that phone (server-side one-shot marker). Pick the cleaner option and document it.

*(Alternative if the above is too large: split into explicit `patient/login/request-otp` (generic) vs `patient/register/request-otp`, and have the app present a Login/Register choice. Only take this route if the reveal-after-verify change proves too risky; note the decision.)*

## Flutter (patient app) — keep onboarding working
- Update `patient_auth_provider.dart` / `patient_login_screen.dart` so the flow is: submit phone → enter OTP → on verify, if `registration_required` route to the registration screen (now using the post-verify signal / `registration_token`), else proceed logged-in.
- Remove reliance on the pre-verify `registration_required` from `request-otp`.
- Keep `flutter analyze` clean and the patient app tests green; update/extend tests that asserted the old pre-verify branch.

## Ground rules
- Backend baseline `pytest` currently 165 — keep green; add tests. Patient app tests must stay green (`flutter analyze` + `flutter test`).
- Preserve multi-tenant behavior and the staff flow (already hardened) — don't regress it.
- No secrets/PHI in logs; keep phone masking.

## Tests
- Backend: `request-otp` for a registered vs unregistered patient phone → identical status+body, both create an OTP challenge, both attempt send (or both skip identically) — no enumeration. Verify with a correct OTP on an unregistered phone → `registration_required: true` + a registration token; on a registered phone → patient + tokens. A registration token cannot be used to overwrite an existing account. Existing patient login/registration e2e still passes (adjust the intentional response-shape changes).
- Flutter: a widget/provider test that a new phone routes to registration after verify, and an existing phone logs in.

## Acceptance criteria
- `patient/request-otp` no longer reveals registration status pre-verification; responses identical for known/unknown numbers.
- New-patient onboarding still works (routing now driven by the post-verify signal).
- Existing-patient login unchanged from the user's perspective.
- Backend 165+ green; patient app analyze/test green; README test count updated.
- Focused commits (e.g. `fix(auth): move patient registration signal behind OTP verification`, `feat(patient_app): OTP-first login/registration routing`, `test: patient OTP no-enumeration + onboarding`).

## STOP
After green, **stop and summarize**: the new patient auth flow, how the enumeration oracle is closed, the registration-token (or one-shot) mechanism chosen, Flutter changes, and test counts. Do not start feature work (auto-dispatch / FCM).
