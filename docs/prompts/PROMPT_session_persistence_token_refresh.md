# Claude Code prompt — Session persistence: silent token refresh + retry (patient_app reference)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep suites green, commit focused, **stop at the STOP marker**. This run implements it fully in **patient_app** as the reference; doctor_app and admin_app are explicit follow-ups (same client), not this run.

---

You are working in **PulseDesk**. Fix a **market-critical** session bug: access tokens expire after **15 minutes** (`ACCESS_TOKEN_EXPIRE_MINUTES=15`), but no Flutter service reacts to a `401` — so every user's session silently breaks mid-use. The backend already exposes `POST /v1/auth/refresh` (takes `{"refresh_token": …}`) and the apps store `refresh_token` in `FlutterSecureStorage`; nothing uses it reactively.

## Goal
Introduce a single **authenticated HTTP client** that transparently keeps the session alive: attach the access token, and on a `401` automatically refresh once and retry the original request; if refresh fails, clear tokens and signal a logout. Wire **all patient_app services** through it. No user-visible session breakage within the 7-day refresh window.

## Implement (patient_app)
1. **`lib/core/auth_http_client.dart`** — an `AuthHttpClient` wrapping `http.Client` (or a thin interceptor) that:
   - Reads the access token from `FlutterSecureStorage` (`jwt_token`) and sets `Authorization: Bearer …`.
   - Sends the request; if the response is **401**, performs a **single** refresh: `POST /v1/auth/refresh` with the stored `refresh_token`; on success, persist the new `jwt_token` (and rotated `refresh_token` if returned), then **retry the original request once** with the new token.
   - **Single-flight refresh:** concurrent 401s must trigger only **one** refresh call (use a shared `Future`/lock), and all waiters retry with the refreshed token — no thundering herd, no double-refresh.
   - If refresh fails (401/expired/invalid), clear `jwt_token`+`refresh_token` and surface an auth-expired signal (e.g. throw a typed `SessionExpiredException` or invoke an injected `onSessionExpired` callback) so the app can route to login.
   - Never logs tokens; safe for `GET/POST/PATCH/DELETE` and the multipart report upload path (`api_patient_repository.dart` streams multipart — ensure retry re-creates the request body, since a consumed stream can't be replayed).
2. **Route every patient_app service through it** — `api_patient_repository`, `api_billing_service`, `api_ambulance_service`, `api_telehealth_service`, `abdm_service`, etc. Replace their hand-rolled header/`http.Client` usage with the shared client. Keep each service's public API unchanged so screens/providers don't change.
3. **Wire the logout signal** into the auth provider so a failed refresh cleanly logs the user out (clears state, routes to login) instead of showing broken/empty screens.
4. **Do not** change the backend. (Note for a later backend run: `/refresh` should ideally rotate + revoke the old refresh token; confirm current behavior and note if hardening is needed — but don't change it here.)

## Tests (patient_app)
- A request that first returns `401` then succeeds after refresh → the client refreshes once, retries, returns the success (assert with a mock `http.Client`/handler and a fake storage).
- **Refresh failure** → tokens cleared + `SessionExpiredException`/callback fired; no infinite retry loop.
- **Single-flight:** two concurrent 401s trigger exactly **one** `/refresh` call.
- A normal `200` path does not call refresh.
- Multipart upload ret/replay works after a 401 (body re-created).
- Keep `flutter analyze` clean; existing patient_app tests (22) still pass.

## Acceptance criteria
- Within the 7-day refresh window, no patient_app request fails purely due to a 15-minute access-token expiry; the refresh+retry is transparent.
- Exactly one refresh under concurrent 401s; failed refresh logs out cleanly.
- All patient_app services use the shared client; service public APIs unchanged; screens/providers untouched except the logout wiring.
- Patient app tests green (22 + new); `flutter analyze` clean.
- Focused commits (e.g. `feat(patient_app): AuthHttpClient with silent refresh + retry`, `refactor(patient_app): route services through AuthHttpClient`, `test(patient_app): token refresh, single-flight, logout-on-failure`).

## STOP
After green, **stop and summarize**: the client's refresh/retry/single-flight design, the session-expired signal, which services were migrated, multipart handling, and test counts. Note that **doctor_app** (35 services) and **admin_app** are the next two runs to adopt the same client — do not start them now.
