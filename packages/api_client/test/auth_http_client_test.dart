import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:clinic_api_client/api_client.dart';

const String _baseUrl = 'http://api.test';
final Uri _protectedUri = Uri.parse('$_baseUrl/v1/invoices/');
const String _refreshPath = '/v1/auth/refresh';

/// In-memory token store — keeps the client off the secure-storage channel.
class _FakeTokenStore implements TokenStore {
  _FakeTokenStore({this.refreshToken = 'refresh-1'});

  String? accessToken = 'old-access';
  String? refreshToken;
  int clearCount = 0;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    this.accessToken = accessToken;
    if (refreshToken != null && refreshToken.isNotEmpty) {
      this.refreshToken = refreshToken;
    }
  }

  @override
  Future<void> clear() async {
    clearCount++;
    accessToken = null;
    refreshToken = null;
  }
}

AuthHttpClient _client(
  http.Client inner, {
  required TokenStore store,
  void Function()? onSessionExpired,
}) => AuthHttpClient(
  inner: inner,
  tokenStore: store,
  baseUrl: () => _baseUrl,
  onSessionExpired: onSessionExpired,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('401 triggers one refresh, then the request is retried and succeeds', () async {
    final store = _FakeTokenStore();
    final refreshBodies = <String>[];
    final authHeaders = <String?>[];

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshBodies.add(request.body);
        return http.Response(
          jsonEncode({'access_token': 'new-access', 'refresh_token': 'refresh-2'}),
          200,
        );
      }
      authHeaders.add(request.headers['Authorization']);
      // First attempt carries the stale token; the retry carries the fresh one.
      return authHeaders.length == 1
          ? http.Response('unauthorized', 401)
          : http.Response(jsonEncode({'ok': true}), 200);
    });

    final response = await _client(inner, store: store).get(_protectedUri);

    expect(response.statusCode, 200);
    expect(refreshBodies, hasLength(1));
    expect(jsonDecode(refreshBodies.single)['refresh_token'], 'refresh-1');
    expect(authHeaders, ['Bearer old-access', 'Bearer new-access']);
    // The rotated refresh token is persisted alongside the new access token.
    expect(store.accessToken, 'new-access');
    expect(store.refreshToken, 'refresh-2');
  });

  test('a 200 never triggers a refresh', () async {
    final store = _FakeTokenStore();
    var refreshCalls = 0;

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshCalls++;
        return http.Response('{}', 200);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final response = await _client(inner, store: store).get(_protectedUri);

    expect(response.statusCode, 200);
    expect(refreshCalls, 0);
    expect(store.accessToken, 'old-access');
  });

  test('failed refresh clears tokens, signals expiry, and does not loop', () async {
    final store = _FakeTokenStore();
    var sessionExpiredCalls = 0;
    var protectedCalls = 0;
    var refreshCalls = 0;

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshCalls++;
        return http.Response('{"detail":"Refresh token has been revoked"}', 401);
      }
      protectedCalls++;
      return http.Response('unauthorized', 401);
    });

    final client = _client(
      inner,
      store: store,
      onSessionExpired: () => sessionExpiredCalls++,
    );

    await expectLater(
      client.get(_protectedUri),
      throwsA(isA<SessionExpiredException>()),
    );

    // Exactly one attempt each — no retry loop.
    expect(protectedCalls, 1);
    expect(refreshCalls, 1);
    expect(store.clearCount, 1);
    expect(store.accessToken, isNull);
    expect(store.refreshToken, isNull);
    expect(sessionExpiredCalls, 1);
  });

  test('a missing refresh token expires the session without calling /refresh', () async {
    final store = _FakeTokenStore(refreshToken: null);
    var refreshCalls = 0;
    var sessionExpiredCalls = 0;

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshCalls++;
        return http.Response('{}', 200);
      }
      return http.Response('unauthorized', 401);
    });

    final client = _client(
      inner,
      store: store,
      onSessionExpired: () => sessionExpiredCalls++,
    );

    await expectLater(
      client.get(_protectedUri),
      throwsA(isA<SessionExpiredException>()),
    );
    expect(refreshCalls, 0);
    expect(sessionExpiredCalls, 1);
  });

  test('concurrent 401s share a single refresh call', () async {
    final store = _FakeTokenStore();
    var refreshCalls = 0;

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshCalls++;
        // Hold the refresh open long enough that both 401s are waiting on it.
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return http.Response(jsonEncode({'access_token': 'new-access'}), 200);
      }
      return request.headers['Authorization'] == 'Bearer old-access'
          ? http.Response('unauthorized', 401)
          : http.Response(jsonEncode({'ok': true}), 200);
    });

    final client = _client(inner, store: store);
    final responses = await Future.wait([
      client.get(Uri.parse('$_baseUrl/v1/invoices/')),
      client.get(Uri.parse('$_baseUrl/v1/reports')),
    ]);

    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(refreshCalls, 1, reason: 'concurrent 401s must not stampede /refresh');
  });

  test('a replayable POST body survives the retry', () async {
    final store = _FakeTokenStore();
    final bodies = <String>[];

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        return http.Response(jsonEncode({'access_token': 'new-access'}), 200);
      }
      bodies.add(request.body);
      return bodies.length == 1
          ? http.Response('unauthorized', 401)
          : http.Response('{}', 200);
    });

    final response = await _client(inner, store: store).post(
      _protectedUri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'amount': 42}),
    );

    expect(response.statusCode, 200);
    expect(bodies, hasLength(2));
    expect(bodies.first, bodies.last, reason: 'retry must resend the same body');
  });

  // Covers both apps' multipart paths: patient_app's report upload and
  // doctor_app's /v1/ai/scribe audio upload.
  test('multipart upload is rebuilt and replayed after a refresh', () async {
    final store = _FakeTokenStore();
    final bodies = <String>[];
    var refreshCalls = 0;

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        refreshCalls++;
        return http.Response(jsonEncode({'access_token': 'new-access'}), 200);
      }
      bodies.add(request.body);
      return bodies.length == 1
          ? http.Response('unauthorized', 401)
          : http.Response('{}', 200);
    });

    // A multipart body is a single-subscription stream: the factory must build a
    // brand-new request per attempt, otherwise the retry would send an empty body.
    Future<http.BaseRequest> buildRequest() async {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_baseUrl/v1/reports'),
      )..fields['patient_id'] = 'patient-1';
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          utf8.encode('report-bytes'),
          filename: 'report.pdf',
        ),
      );
      return request;
    }

    final client = _client(inner, store: store);
    final response = await sendRetryable(client, buildRequest);

    expect(response.statusCode, 200);
    expect(refreshCalls, 1);
    expect(bodies, hasLength(2));
    // The rebuilt request carries the full body again, not a consumed stream.
    for (final body in bodies) {
      expect(body, contains('patient_id'));
      expect(body, contains('report-bytes'));
      expect(body, contains('report.pdf'));
    }
  });

  test('sendRetryable on a plain client sends once without refresh', () async {
    var calls = 0;
    final inner = MockClient((request) async {
      calls++;
      return http.Response('{}', 200);
    });

    final response = await sendRetryable(
      inner,
      () async => http.Request('GET', _protectedUri),
    );

    expect(response.statusCode, 200);
    expect(calls, 1);
  });

  test('the injected logger sees diagnostics but never a token', () async {
    final store = _FakeTokenStore();
    final logger = _RecordingAuthLogger();

    final inner = MockClient((request) async {
      if (request.url.path == _refreshPath) {
        return http.Response(
          jsonEncode({'access_token': 'new-access', 'refresh_token': 'refresh-2'}),
          200,
        );
      }
      return request.headers['Authorization'] == 'Bearer old-access'
          ? http.Response('unauthorized', 401)
          : http.Response('{}', 200);
    });

    final client = AuthHttpClient(
      baseUrl: () => _baseUrl,
      inner: inner,
      tokenStore: store,
      logger: logger,
    );
    final response = await client.get(_protectedUri);

    expect(response.statusCode, 200);
    expect(logger.messages, contains('Auth: access token refreshed'));
    // Tokens must never reach the log sink.
    for (final message in logger.messages) {
      expect(message, isNot(contains('old-access')));
      expect(message, isNot(contains('new-access')));
      expect(message, isNot(contains('refresh-1')));
      expect(message, isNot(contains('refresh-2')));
    }
  });

  test('the default logger is silent (no sink required)', () async {
    final store = _FakeTokenStore();
    final inner = MockClient((request) async => http.Response('{}', 200));

    // Constructed without a logger: must not throw.
    final client = AuthHttpClient(
      baseUrl: () => _baseUrl,
      inner: inner,
      tokenStore: store,
    );

    expect((await client.get(_protectedUri)).statusCode, 200);
  });
}

/// Captures every message the client emits, so we can assert no token leaks.
class _RecordingAuthLogger implements AuthLogger {
  final List<String> messages = [];

  @override
  void info(String message) => messages.add(message);

  @override
  void error(String message, [Object? error, StackTrace? stackTrace]) =>
      messages.add(message);
}
