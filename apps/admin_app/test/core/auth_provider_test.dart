import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:admin_app/core/auth_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=http://localhost:8000');
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'login() requests an OTP, verifies it, and persists both tokens',
    () async {
      final requestedPaths = <String>[];
      final client = MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path == '/v1/auth/request-otp') {
          return http.Response(jsonEncode({'message': 'sent'}), 200);
        }
        if (request.url.path == '/v1/auth/verify-otp') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['phone'], '9876543210');
          expect(body['otp'], '123456');
          return http.Response(
            jsonEncode({
              'access_token': 'access-1',
              'refresh_token': 'refresh-1',
              'name': 'Dr. Admin',
              'role': 'Admin',
            }),
            200,
          );
        }
        return http.Response('not found', 404);
      });
      final provider = AuthProvider(client: client);

      final ok = await provider.login('9876543210', '123456');

      expect(ok, isTrue);
      expect(provider.isAuthenticated, isTrue);
      expect(provider.staffName, 'Dr. Admin');
      expect(provider.role, 'Admin');
      expect(
        requestedPaths,
        containsAllInOrder(['/v1/auth/request-otp', '/v1/auth/verify-otp']),
      );

      const storage = FlutterSecureStorage();
      expect(await storage.read(key: 'jwt_token'), 'access-1');
      expect(await storage.read(key: 'refresh_token'), 'refresh-1');
    },
  );

  test('login() fails cleanly when verify-otp rejects the OTP', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/v1/auth/request-otp') {
        return http.Response(jsonEncode({'message': 'sent'}), 200);
      }
      return http.Response(jsonEncode({'detail': 'Invalid OTP'}), 401);
    });
    final provider = AuthProvider(client: client);

    final ok = await provider.login('9876543210', '000000');

    expect(ok, isFalse);
    expect(provider.isAuthenticated, isFalse);

    const storage = FlutterSecureStorage();
    expect(await storage.read(key: 'jwt_token'), isNull);
  });

  test('handleSessionExpired() logs out an authenticated session', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/v1/auth/request-otp') {
        return http.Response(jsonEncode({'message': 'sent'}), 200);
      }
      return http.Response(
        jsonEncode({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'name': 'Dr. Admin',
          'role': 'Admin',
        }),
        200,
      );
    });
    final provider = AuthProvider(client: client);
    await provider.login('9876543210', '123456');
    expect(provider.isAuthenticated, isTrue);

    provider.handleSessionExpired();
    // logout() is fired-and-forgotten by handleSessionExpired (it's invoked
    // as a plain void callback from AuthHttpClient), so let its awaited
    // storage deletes finish before asserting.
    await Future<void>.delayed(Duration.zero);

    expect(provider.isAuthenticated, isFalse);
    const storage = FlutterSecureStorage();
    expect(await storage.read(key: 'jwt_token'), isNull);
  });

  test('handleSessionExpired() is a no-op when already signed out', () async {
    final client = MockClient(
      (request) async => http.Response('should not be called', 500),
    );
    final provider = AuthProvider(client: client);

    expect(() => provider.handleSessionExpired(), returnsNormally);
    expect(provider.isAuthenticated, isFalse);
  });
}
