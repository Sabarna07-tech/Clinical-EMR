/// Diagnostics sink for [AuthHttpClient].
///
/// Kept as an interface so this package stays app-agnostic: each app adapts its
/// own logger rather than the package importing one. The client only ever emits
/// status codes and short messages — **never tokens**.
abstract class AuthLogger {
  void info(String message);

  void error(String message, [Object? error, StackTrace? stackTrace]);
}

/// Default [AuthLogger]: discards everything.
class SilentAuthLogger implements AuthLogger {
  const SilentAuthLogger();

  @override
  void info(String message) {}

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) {}
}
