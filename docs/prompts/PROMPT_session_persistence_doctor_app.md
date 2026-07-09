# Claude Code prompt — Session persistence in doctor_app (adopt the AuthHttpClient)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep suites green, commit focused, **stop at the STOP marker**. This run migrates **doctor_app** only; admin_app is the next run.

---

You are working in **PulseDesk**. The **patient_app** already has a working silent-refresh HTTP client (`patient_app/lib/core/auth_http_client.dart` + `token_store.dart`, a `sharedAuthHttpClient`, and a `sendRetryable` helper) that transparently refreshes the 15-minute access token on `401` and retries. Bring the **same protection to doctor_app**, whose 35 services currently hand-roll auth headers and break after 15 minutes.

## Reference (reuse the proven design)
Mirror patient_app's implementation and semantics exactly:
- `AuthHttpClient extends http.BaseClient` — attach bearer → send → on `401` refresh once via `POST /v1/auth/refresh` → retry once; a second `401` returns to the caller (no loop).
- **Single-flight** refresh (shared in-flight `Future`) — required because the backend **rotates + revokes** the refresh token on each refresh; a double refresh would 401 and force a spurious logout. **Persist the rotated `refresh_token`.**
- On refresh failure / missing refresh token: clear both tokens, fire `onSessionExpired`, throw `SessionExpiredException`.
- `sendRetryable(client, factory)` for non-replayable bodies (multipart); replayable requests cloned from `bodyBytes`. Never log tokens.

## Implement (doctor_app)
1. Add `doctor_app/lib/core/auth_http_client.dart` + `token_store.dart` mirroring patient_app (same token keys `jwt_token`/`refresh_token`, same `ApiConfig` base URL). **Prefer copying patient_app's files** to keep behavior identical. *(Do not re-point patient_app in this run; a later cleanup can extract a shared `packages/api_client` used by all three — note it as follow-up, don't do it now.)*
2. **Migrate all 35 services** to default to `sharedAuthHttpClient` and drop hand-rolled `Authorization` headers. Note: only ~14 services currently accept an injectable `http.Client` — for the other ~21, add a `http.Client? client` constructor param defaulting to `sharedAuthHttpClient` (keeps mocks injectable) without changing each service's public method signatures. Screens/providers must not need changes (beyond the logout wiring below).
3. **Wire the session-expired signal** into doctor_app's `AuthProvider` (see `main.dart`): on `onSessionExpired`, clear the in-memory session so the app routes back to login instead of rendering empty screens (mirror `PatientAuthProvider.handleSessionExpired`).
4. **Special cases — verify, don't assume:**
   - `api_auth_repository` (login + the `/refresh` call itself) must **not** route through the client (recursion). Leave it on a plain client.
   - `ai_proxy_client.dart` targets the **AI microservice** on a different base URL (`:8001`), not the main API. Check its auth model: if it uses the same backend JWT, route it through the client (with its own base URL); if it doesn't authenticate with the app JWT, leave it and note why. Do **not** silently break AI calls.
   - WebSocket URIs (telehealth signaling `?token=`) read the token from storage directly — unchanged.
5. Keep every service's public API stable. Run `flutter analyze` + `flutter test` frequently during the migration to catch breakage early.

## Tests (doctor_app)
- Port patient_app's client test suite (adapted): `401`→refresh→retry→`200` with rotation persisted; `200` never refreshes; failed refresh clears tokens + fires callback + throws (exactly one attempt, no loop); missing refresh token → no `/refresh` call; concurrent `401`s → exactly one `/refresh`; a POST body replays; multipart (if any doctor_app upload path exists) rebuilds + replays.
- Existing doctor_app tests (171) stay green; `flutter analyze` clean.

## Acceptance criteria
- Within the 7-day refresh window, no doctor_app request fails due to a 15-minute access-token expiry.
- Exactly one refresh under concurrent 401s; failed refresh logs out cleanly; rotated refresh token persisted.
- All 35 services use the shared client (except the documented auth-repo and any justified AI-service exception); public APIs unchanged; screens/providers untouched apart from logout wiring.
- doctor_app tests green (171 + new); `flutter analyze` clean.
- Focused commits (e.g. `feat(doctor_app): AuthHttpClient with silent refresh`, `refactor(doctor_app): route services through AuthHttpClient`, `test(doctor_app): token refresh + single-flight`).

## STOP
After green, **stop and summarize**: services migrated / exceptions and why, the AI-service decision, the logout wiring, and test counts. Note **admin_app** is the final adopter (and it has **no service layer yet** — that run will extract services first, then add the client). Do not start it now.
