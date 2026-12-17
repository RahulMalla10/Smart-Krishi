import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:krishi_smart/core/config/app_config.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/core/security/secure_storage_service.dart';
import 'package:krishi_smart/features/news/data/news_repository.dart';

class _MemorySecureStorage extends SecureStorageService {
  _MemorySecureStorage(this.token, [this.refreshToken]);

  String? token;
  String? refreshToken;

  @override
  Future<String?> readSession() async => token;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> writeSession(String value) async => token = value;

  @override
  Future<void> writeRefreshToken(String value) async => refreshToken = value;

  @override
  Future<void> writeAccountId(String value) async {}

  @override
  Future<void> deleteSession() async => token = null;

  @override
  Future<void> deleteRefreshToken() async => refreshToken = null;

  @override
  Future<void> deleteAccountId() async {}

  @override
  Future<void> clearAuthentication() async {
    token = null;
    refreshToken = null;
  }
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

AppConfig _config() => const AppConfig(
  apiBaseUrl: 'http://127.0.0.1:8000',
  enableAnalytics: false,
  enableCrashReporting: false,
);

void main() {
  test('attaches persisted JWT and decodes API response', () async {
    final client = ApiClient(
      config: _config(),
      secureStorage: _MemorySecureStorage('access-token'),
      client: _FakeHttpClient((request) async {
        expect(request.url.path, '/api/v1/auth/me');
        expect(request.headers['Authorization'], 'Bearer access-token');
        return http.StreamedResponse(
          Stream.value(utf8.encode('{"id":"user-1"}')),
          200,
        );
      }),
    );

    expect(await client.get('/api/v1/auth/me'), {'id': 'user-1'});
  });

  test('surfaces server validation errors with HTTP status', () async {
    final client = ApiClient(
      config: _config(),
      secureStorage: _MemorySecureStorage(null),
      client: _FakeHttpClient((_) async {
        return http.StreamedResponse(
          Stream.value(utf8.encode('{"detail":"Invalid quantity"}')),
          409,
        );
      }),
    );

    await expectLater(
      client.post('/api/v1/orders', body: {}),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'statusCode', 409)
            .having((error) => error.message, 'message', 'Invalid quantity'),
      ),
    );
  });

  test(
    'rotates an expired access token before retrying an authorized call',
    () async {
      final storage = _MemorySecureStorage('expired-token', 'refresh-token');
      final client = ApiClient(
        config: _config(),
        secureStorage: storage,
        client: _FakeHttpClient((request) async {
          if (request.url.path == '/api/v1/auth/refresh') {
            expect(request.headers['Authorization'], isNull);
            return http.StreamedResponse(
              Stream.value(
                utf8.encode(
                  '{"access_token":"new-token","refresh_token":"rotated",'
                  '"user":{"id":"user-1","phone":"+9779812345678","role":"buyer"}}',
                ),
              ),
              200,
            );
          }
          if (request.headers['Authorization'] == 'Bearer expired-token') {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode('{"detail":"Invalid or expired access token"}'),
              ),
              401,
            );
          }
          expect(request.headers['Authorization'], 'Bearer new-token');
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"id":"user-1"}')),
            200,
          );
        }),
      );

      expect(await client.get('/api/v1/auth/me'), {'id': 'user-1'});
      expect(storage.token, 'new-token');
      expect(storage.refreshToken, 'rotated');
    },
  );

  test(
    'notifies the app when refresh fails and clears local credentials',
    () async {
      final storage = _MemorySecureStorage('expired-token', 'invalid-refresh');
      var sessionExpired = false;
      final client = ApiClient(
        config: _config(),
        secureStorage: storage,
        onSessionExpired: () async {
          sessionExpired = true;
        },
        client: _FakeHttpClient((request) async {
          return http.StreamedResponse(
            Stream.value(utf8.encode('{"detail":"Invalid session"}')),
            401,
          );
        }),
      );

      await expectLater(
        client.get('/api/v1/auth/me'),
        throwsA(isA<AuthException>()),
      );
      expect(sessionExpired, isTrue);
      expect(storage.token, isNull);
      expect(storage.refreshToken, isNull);
    },
  );

  test('loads parsed agriculture news from the backend API', () async {
    final apiClient = ApiClient(
      config: _config(),
      secureStorage: _MemorySecureStorage(null),
      client: _FakeHttpClient((request) async {
        expect(request.url.path, '/api/v1/news');
        expect(request.url.queryParameters['limit'], '1');
        expect(request.headers['Authorization'], isNull);
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              '[{"title":"Crop update","link":"https://news.example/item",'
              '"summary":"New farming guidance","published_at":'
              '"2026-11-21T10:00:00+00:00","source":"Example News"}]',
            ),
          ),
          200,
        );
      }),
    );

    final items = await NewsRepository(apiClient).fetchNepalAgNews(limit: 1);

    expect(items, hasLength(1));
    expect(items.single.title, 'Crop update');
    expect(items.single.source, 'Example News');
    expect(items.single.publishedAt, DateTime.parse('2026-11-21T10:00:00Z'));
  });
}
