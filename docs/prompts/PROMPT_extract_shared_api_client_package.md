# Claude Code prompt — Extract shared `packages/api_client` (consolidate AuthHttpClient)

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. **Pure refactor — no behavior change.** Keep every suite green, commit focused, **stop at the STOP marker**. Do not touch admin_app in this run.

---

You are working in **PulseDesk**. `AuthHttpClient` + `TokenStore` (silent 15-min token refresh + retry) now exist as **duplicate copies** in `patient_app/lib/core/` and `doctor_app/lib/core/`. Before admin_app becomes a third copy, extract them into a **shared Dart package** that all apps depend on. This run is a behavior-preserving refactor: patient_app (30 tests) and doctor_app (179 tests) must stay **exactly** green.

## Goal
Create `packages/api_client` (a Flutter/Dart package like the existing `packages/domain`, `packages/local_cache`, `packages/ui_widgets`) containing the single source of truth for the authenticated HTTP client, and re-point patient_app and doctor_app at it, deleting their local copies.

## The key design constraint — make it app-agnostic
The current client imports each app's `ApiConfig` (base URL) and `AppLogger`. A shared package **must not** depend on app-specific code. So parameterize:
- **Base URL**: inject it (a `String baseUrl` or a `String Function()` resolver) at construction — the package must not import any app's `ApiConfig`.
- **Token storage**: keep the `TokenStore` abstraction; default to a `flutter_secure_storage`-backed impl with the existing keys (`jwt_token`, `refresh_token`) — but allow injection (tests already rely on a fake).
- **Logger**: accept an optional logger callback/interface (default no-op); do not import any app's `AppLogger`. Never log tokens.
- **Session-expired signal**: keep `onSessionExpired` callback + `SessionExpiredException` in the package.
- Preserve the exact semantics: attach bearer → on `401` refresh once via `POST {baseUrl}/v1/auth/refresh` → retry once; **single-flight** refresh; persist the **rotated** refresh token; `sendRetryable(client, factory)` for non-replayable/multipart bodies; a second 401 returns to the caller (no loop).

## Implement
1. **Create `packages/api_client`** with its own `pubspec.yaml` (depends on `http`, `flutter_secure_storage`), `lib/api_client.dart` barrel export, and the moved `auth_http_client.dart` + `token_store.dart` (de-app-ified per above). Move the client's **unit tests** into the package's own `test/` so the behavior is verified once, centrally.
2. **Re-point patient_app**: add `api_client` as a `path:` dependency; delete `patient_app/lib/core/auth_http_client.dart` + `token_store.dart`; update imports; construct the client with `patient_app`'s `ApiConfig.getBaseUrl()` and its logger. The app's `sharedAuthHttpClient` singleton now wraps the package client wired with the app's base URL + `onSessionExpired`.
3. **Re-point doctor_app**: same steps with doctor_app's `ApiConfig`/logger and its `AuthProvider.handleSessionExpired` wiring.
4. Keep each app's public service APIs and the `sharedAuthHttpClient` entry point identical, so services/screens don't change beyond imports.
5. Add `packages/api_client` to CI (`.github/workflows/flutter.yml`) analyze/test alongside the other packages.

## Ground rules
- **No behavior change.** This is consolidation only. If you find yourself changing refresh/retry logic, stop — port it verbatim.
- Both apps must remain green: patient_app 30, doctor_app 179; `flutter analyze` clean for both apps and the new package. The client tests now live in the package (count moves there) — ensure total coverage is preserved, not lost.
- Watch the pubspec name quirk: doctor_app's package `name:` is `clinic_emr`; get import paths right in moved tests.

## Acceptance criteria
- One canonical `AuthHttpClient`/`TokenStore` in `packages/api_client`; **no copies remain** in either app's `lib/core/`.
- Package is app-agnostic (no import of any app's `ApiConfig`/`AppLogger`); base URL + logger injected.
- patient_app + doctor_app behave identically to before; both suites green; package tests green; CI updated.
- Focused commits (e.g. `feat(api_client): shared authenticated HTTP client package`, `refactor(patient_app): depend on api_client package`, `refactor(doctor_app): depend on api_client package`, `ci: analyze+test api_client`).

## STOP
After all green, **stop and summarize**: the package's public API (constructor params, exports), where base URL/logger are injected, that both app copies are deleted, and the per-target test counts. Note the next run is **admin_app**: extract its service layer from the 13 screens, then adopt `packages/api_client` directly (no new copy), then add test coverage. Do not start it now.
