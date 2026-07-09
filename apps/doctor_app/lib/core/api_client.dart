import 'package:clinic_api_client/api_client.dart';

import 'api_config.dart';
import 'logger.dart';

/// Re-exported so services keep a single import for [AuthHttpClient],
/// [sendRetryable], [SessionExpiredException], [TokenStore] and friends.
export 'package:clinic_api_client/api_client.dart';

/// Bridges the app-agnostic package to this app's [AppLogger].
class _AppAuthLogger implements AuthLogger {
  const _AppAuthLogger();

  @override
  void info(String message) => AppLogger.i(message);

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      AppLogger.e(message, error, stackTrace);
}

/// Process-wide authenticated client for doctor_app.
///
/// Services default to this so every authenticated request gets silent refresh
/// and retry without each call site having to plumb a client through. Tests
/// inject their own client instead.
///
/// `onSessionExpired` is wired in `main.dart` to
/// `AuthProvider.handleSessionExpired`, once the provider exists.
final AuthHttpClient sharedAuthHttpClient = AuthHttpClient(
  baseUrl: ApiConfig.getBaseUrl,
  logger: const _AppAuthLogger(),
);
