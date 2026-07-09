# clinic_api_client

The authenticated HTTP client shared by every PulseDesk app. It exists so that a
15-minute access token never surfaces as a broken session: `AuthHttpClient`
attaches the bearer token, and on a `401` it refreshes once via
`POST {baseUrl}/v1/auth/refresh` and retries the request exactly once. Concurrent
401s share a single in-flight refresh — required, not merely an optimization,
because the backend rotates and revokes the refresh token on use, so a second
concurrent refresh would present a revoked token and force a spurious logout. If
the refresh itself fails, both tokens are cleared, `onSessionExpired` fires, and
a `SessionExpiredException` is thrown so the app can route back to login.

It is a drop-in `http.Client` (it extends `http.BaseClient`), so services keep
taking an `http.Client` and tests can still inject a mock. Bodies that cannot be
replayed — multipart streams are consumed on send — go through
`sendRetryable(client, factory)`, which rebuilds the request for each attempt.

The package is app-agnostic on purpose: the base URL (`String Function()`) and
the logger (`AuthLogger`, default silent) are injected, and token storage sits
behind the `TokenStore` seam (defaulting to `flutter_secure_storage` with the
`jwt_token` / `refresh_token` keys). Each app owns the `sharedAuthHttpClient`
singleton, since only the app knows its base URL. Tokens are never logged.

```bash
cd packages/api_client && flutter analyze && flutter test   # 10 tests
```

See [`docs/ARCHITECTURE.md`](../../docs/ARCHITECTURE.md) §3 for how this fits the
overall auth flow.
