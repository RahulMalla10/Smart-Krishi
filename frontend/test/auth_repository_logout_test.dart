import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:krishi_smart/core/config/app_config.dart';
import 'package:krishi_smart/core/database/app_database.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/core/security/secure_storage_service.dart';
import 'package:krishi_smart/features/auth/data/auth_repository.dart';

class _MemorySecureStorage extends SecureStorageService {
  _MemorySecureStorage() : super(storage: const FlutterSecureStorage());

  String? refreshToken = 'refresh-token';
  bool cleared = false;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> clearAuthentication() async {
    cleared = true;
    refreshToken = null;
  }
}

class _UnusedDatabase implements AppDatabase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

void main() {
  test(
    'logout clears local credentials before waiting for server revocation',
    () async {
      final storage = _MemorySecureStorage();
      final requestStarted = Completer<void>();
      final serverResponse = Completer<http.StreamedResponse>();
      final apiClient = ApiClient(
        config: const AppConfig(
          apiBaseUrl: 'http://127.0.0.1:8000',
          enableAnalytics: false,
          enableCrashReporting: false,
        ),
        secureStorage: storage,
        client: _FakeHttpClient((request) {
          expect(storage.cleared, isTrue);
          expect(request.url.path, '/api/v1/auth/logout');
          expect(jsonDecode((request as http.Request).body), {
            'refresh_token': 'refresh-token',
          });
          requestStarted.complete();
          return serverResponse.future;
        }),
      );
      final repository = AuthRepository(
        apiClient: apiClient,
        secureStorage: storage,
        database: _UnusedDatabase(),
      );

      final logout = repository.logout();
      await requestStarted.future;
      expect(storage.refreshToken, isNull);

      serverResponse.complete(
        http.StreamedResponse(Stream.value(utf8.encode('{}')), 200),
      );
      await logout;
    },
  );
}
