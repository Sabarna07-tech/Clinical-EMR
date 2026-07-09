import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'logger.dart';
import 'token_store.dart';

/// Thrown once the refresh token is rejected: the session is unrecoverable and
/// the user must log in again. Tokens are already cleared when this is thrown.
class SessionExpiredException implements Exception {
  const SessionExpiredException([
    this.message = 'Session expired. Please log in again.',
  ]);

  final String message;

  @override
  String toString() => 'SessionExpiredException: $message';
}

/// Builds a fresh request for each attempt.
///
/// Required because a request body can only be sent once: multipart bodies are
/// single-subscription streams that are consumed on send, so a retry must
/// rebuild the request rather than replay it.
typedef RequestFactory = Future<http.BaseRequest> Function();

/// An [http.Client] that keeps the session alive transparently.
///
/// Attaches the bearer access token, and on a `401` refreshes once via
/// `POST /v1/auth/refresh` and retries the original request a single time.
/// Concurrent 401s share one refresh (single-flight), so a burst of parallel
/// requests can't stampede the endpoint. If the refresh itself fails, tokens are
/// cleared, [onSessionExpired] fires, and a [SessionExpiredException] is thrown.
///
/// Because it extends [http.BaseClient] it is a drop-in `http.Client`: services
/// keep taking an `http.Client` and tests can still inject a mock.
///
/// Tokens are never logged.
class AuthHttpClient extends http.BaseClient {
  AuthHttpClient({
    http.Client? inner,
    TokenStore? tokenStore,
    String Function()? baseUrl,
    this.onSessionExpired,
  }) : _inner = inner ?? http.Client(),
       _tokenStore = tokenStore ?? const SecureTokenStore(),
       _baseUrl = baseUrl ?? ApiConfig.getBaseUrl;

  final http.Client _inner;
  final TokenStore _tokenStore;
  final String Function() _baseUrl;

  /// Called after a failed refresh, once tokens have been cleared, so the app
  /// can drop its session state and route to login.
  void Function()? onSessionExpired;

  /// The in-progress refresh, shared by every 401 waiter. Null when idle.
  Future<String>? _refreshInFlight;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request is http.Request) {
      // Replayable: `bodyBytes` lets us rebuild an identical request per attempt.
      return sendRetryable(() async => _cloneRequest(request));
    }
    // A streamed body that's already been built can't be replayed. Send it once
    // with a token attached; callers needing refresh+retry (e.g. the multipart
    // report upload) should go through [sendRetryable] with a factory instead.
    return _attachAndSend(request);
  }

  /// Sends a [factory]-built request, refreshing once and retrying on a `401`.
  ///
  /// The factory is invoked again for the retry, so bodies that cannot be
  /// replayed (multipart) are re-created from scratch.
  Future<http.StreamedResponse> sendRetryable(RequestFactory factory) async {
    final response = await _attachAndSend(await factory());
    if (response.statusCode != 401) {
      return response;
    }

    // Release the connection before re-issuing; the 401 body is of no interest.
    await response.stream.drain<void>();

    final refreshedToken = await _refreshSingleFlight();

    // Exactly one retry. A second 401 is returned to the caller rather than
    // triggering another refresh, so there is no retry loop.
    return _attachAndSend(await factory(), token: refreshedToken);
  }

  Future<http.StreamedResponse> _attachAndSend(
    http.BaseRequest request, {
    String? token,
  }) async {
    final accessToken = token ?? await _tokenStore.readAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $accessToken';
    }
    return _inner.send(request);
  }

  /// Collapses concurrent refreshes into a single `/refresh` call: the first
  /// caller starts it, everyone else awaits the same future.
  Future<String> _refreshSingleFlight() {
    return _refreshInFlight ??= _performRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<String> _performRefresh() async {
    final refreshToken = await _tokenStore.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await _expireSession();
      throw const SessionExpiredException('No refresh token stored.');
    }

    final http.Response response;
    try {
      // Deliberately the inner client: refreshing must never recurse through
      // this client's 401 handling.
      response = await _inner.post(
        Uri.parse('${_baseUrl()}/v1/auth/refresh'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh_token': refreshToken}),
      );
    } catch (error, stackTrace) {
      AppLogger.e('Auth: token refresh request failed', error, stackTrace);
      await _expireSession();
      throw const SessionExpiredException('Could not reach the refresh endpoint.');
    }

    if (response.statusCode != 200) {
      AppLogger.e('Auth: token refresh rejected (${response.statusCode})');
      await _expireSession();
      throw const SessionExpiredException('Refresh token is invalid or expired.');
    }

    final decoded = jsonDecode(response.body);
    final accessToken = decoded is Map ? decoded['access_token']?.toString() : null;
    if (accessToken == null || accessToken.isEmpty) {
      await _expireSession();
      throw const SessionExpiredException(
        'Refresh response contained no access token.',
      );
    }

    await _tokenStore.saveTokens(
      accessToken: accessToken,
      refreshToken: decoded is Map ? decoded['refresh_token']?.toString() : null,
    );
    AppLogger.i('Auth: access token refreshed');
    return accessToken;
  }

  Future<void> _expireSession() async {
    await _tokenStore.clear();
    onSessionExpired?.call();
  }

  http.Request _cloneRequest(http.Request original) {
    return http.Request(original.method, original.url)
      ..headers.addAll(original.headers)
      ..followRedirects = original.followRedirects
      ..maxRedirects = original.maxRedirects
      ..persistentConnection = original.persistentConnection
      ..bodyBytes = original.bodyBytes;
  }

  @override
  void close() => _inner.close();
}

/// Process-wide authenticated client.
///
/// Services default to this so every authenticated request gets silent refresh
/// and retry without each call site having to plumb a client through. Tests
/// inject their own client instead.
final AuthHttpClient sharedAuthHttpClient = AuthHttpClient();

/// Sends a [factory]-built request through [client], getting refresh + retry
/// when [client] is an [AuthHttpClient].
///
/// Lets a service keep an `http.Client`-typed field (so tests can inject a mock)
/// while still using the factory form needed for non-replayable multipart
/// bodies. A plain client simply sends once.
Future<http.StreamedResponse> sendRetryable(
  http.Client client,
  RequestFactory factory,
) async {
  if (client is AuthHttpClient) {
    return client.sendRetryable(factory);
  }
  return client.send(await factory());
}
