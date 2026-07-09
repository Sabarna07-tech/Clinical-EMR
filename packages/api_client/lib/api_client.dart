/// Authenticated HTTP client with silent token refresh + retry.
///
/// Single source of truth shared by every PulseDesk app. The client attaches the
/// bearer access token, and on a `401` refreshes once via
/// `POST {baseUrl}/v1/auth/refresh` and retries the request exactly once.
/// Concurrent 401s share one refresh (single-flight) — required, not merely an
/// optimization, because the backend rotates and revokes the refresh token, so a
/// second concurrent refresh would present a revoked token and force a spurious
/// logout.
///
/// App-agnostic: the base URL and the [AuthLogger] are injected, and token
/// storage sits behind [TokenStore].
library;

export 'src/auth_http_client.dart';
export 'src/auth_logger.dart';
export 'src/token_store.dart';
