import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart';
import 'package:krishi_smart/core/config/app_config.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/security/secure_storage_service.dart';

class ApiClient {
  ApiClient({
    required AppConfig config,
    required SecureStorageService secureStorage,
    http.Client? client,
    Future<void> Function()? onSessionExpired,
  }) : _baseUrl = config.apiBaseUrl.replaceAll(RegExp(r'/+$'), ''),
       _secureStorage = secureStorage,
       _client = client ?? http.Client(),
       _onSessionExpired = onSessionExpired;

  final String _baseUrl;
  final SecureStorageService _secureStorage;
  final http.Client _client;
  final Future<void> Function()? _onSessionExpired;

  Uri resolveUrl(String path) {
    final uri = Uri.parse(path);
    if (uri.hasScheme) return uri;
    return Uri.parse('$_baseUrl/${path.replaceFirst(RegExp(r'^/+'), '')}');
  }

  Future<Object?> get(
    String path, {
    Map<String, String>? queryParameters,
    bool authenticated = true,
  }) async {
    final response = await _request(
      'GET',
      path,
      queryParameters: queryParameters,
      authenticated: authenticated,
    );
    return jsonDecode(response.body);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async {
    final response = await _request(
      'POST',
      path,
      body: body,
      authenticated: authenticated,
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    required Map<String, Object?> body,
  }) async {
    final response = await _request('PATCH', path, body: body);
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> uploadImages(
    String path, {
    required Map<String, String> fields,
    required List<XFile> images,
  }) async {
    final uploadedFiles = <({String name, MediaType type, List<int> bytes})>[];
    for (final image in images) {
      final bytes = await image.readAsBytes();
      final extension = image.name.split('.').last.toLowerCase();
      final mime = switch (extension) {
        'png' => MediaType('image', 'png'),
        'webp' => MediaType('image', 'webp'),
        _ => MediaType('image', 'jpeg'),
      };
      uploadedFiles.add((name: image.name, type: mime, bytes: bytes));
    }

    try {
      Future<http.Response> send() async {
        final request = http.MultipartRequest('POST', resolveUrl(path))
          ..fields.addAll(fields);
        final token = await _secureStorage.readSession();
        if (token != null && token.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $token';
        }
        for (final file in uploadedFiles) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'images',
              file.bytes,
              filename: file.name,
              contentType: file.type,
            ),
          );
        }
        final streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 45));
        return http.Response.fromStream(streamed);
      }

      var response = await send();
      if (response.statusCode == 401 && await _refreshSession()) {
        response = await send();
      }
      _throwForError(response);
      return _decodeMap(response);
    } on TimeoutException {
      throw const NetworkException('The request timed out. Please try again.');
    } on http.ClientException catch (error) {
      throw NetworkException('Could not reach the server: ${error.message}');
    }
  }

  Future<Map<String, dynamic>> uploadImage(
    String path,
    XFile image, {
    bool authenticated = true,
  }) async {
    final bytes = await image.readAsBytes();
    final extension = image.name.split('.').last.toLowerCase();
    final mime = switch (extension) {
      'png' => MediaType('image', 'png'),
      'webp' => MediaType('image', 'webp'),
      _ => MediaType('image', 'jpeg'),
    };

    try {
      Future<http.Response> send() async {
        final request = http.MultipartRequest('POST', resolveUrl(path));
        if (authenticated) {
          final token = await _secureStorage.readSession();
          if (token != null && token.isNotEmpty) {
            request.headers['Authorization'] = 'Bearer $token';
          }
        }
        request.files.add(
          http.MultipartFile.fromBytes(
            'image',
            bytes,
            filename: image.name,
            contentType: mime,
          ),
        );
        final streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 45));
        return http.Response.fromStream(streamed);
      }

      var response = await send();
      if (authenticated &&
          response.statusCode == 401 &&
          await _refreshSession()) {
        response = await send();
      }
      _throwForError(response);
      return _decodeMap(response);
    } on TimeoutException {
      throw const NetworkException('The request timed out. Please try again.');
    } on http.ClientException catch (error) {
      throw NetworkException('Could not reach the server: ${error.message}');
    }
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Map<String, Object?>? body,
    bool authenticated = true,
  }) async {
    final uri = resolveUrl(path).replace(queryParameters: queryParameters);
    try {
      Future<http.Response> send() async {
        final headers = <String, String>{'Accept': 'application/json'};
        if (body != null) headers['Content-Type'] = 'application/json';
        if (authenticated) {
          final token = await _secureStorage.readSession();
          if (token != null && token.isNotEmpty) {
            headers['Authorization'] = 'Bearer $token';
          }
        }
        final request = http.Request(method, uri)
          ..headers.addAll(headers)
          ..body = body == null ? '' : jsonEncode(body);
        final streamed = await _client
            .send(request)
            .timeout(const Duration(seconds: 20));
        return http.Response.fromStream(streamed);
      }

      var result = await send();
      if (authenticated && result.statusCode == 401) {
        if (await _refreshSession()) {
          result = await send();
          if (result.statusCode == 401) {
            await _clearSession(notify: true);
          }
        }
      }
      _throwForError(result);
      return result;
    } on TimeoutException {
      throw const NetworkException('The request timed out. Please try again.');
    } on http.ClientException catch (error) {
      throw NetworkException('Could not reach the server: ${error.message}');
    }
  }

  Future<bool> _refreshSession() async {
    final refreshToken = await _secureStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      await _clearSession(notify: true);
      return false;
    }

    try {
      final request = http.Request('POST', resolveUrl('/api/v1/auth/refresh'))
        ..headers['Accept'] = 'application/json'
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'refresh_token': refreshToken});
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 401 || response.statusCode == 422) {
        await _clearSession(notify: true);
        return false;
      }
      _throwForError(response);
      final payload = _decodeMap(response);
      final accessToken = payload['access_token'];
      final rotatedRefreshToken = payload['refresh_token'];
      final user = payload['user'];
      if (accessToken is! String ||
          rotatedRefreshToken is! String ||
          user is! Map<String, dynamic> ||
          user['id'] is! String) {
        throw const NetworkException('Invalid session refresh response.');
      }
      await _secureStorage.writeSession(accessToken);
      await _secureStorage.writeRefreshToken(rotatedRefreshToken);
      await _secureStorage.writeAccountId(user['id'] as String);
      return true;
    } on TimeoutException {
      throw const NetworkException('The session refresh timed out.');
    } on http.ClientException catch (error) {
      throw NetworkException('Could not refresh the session: ${error.message}');
    }
  }

  Future<void> _clearSession({bool notify = false}) async {
    await _secureStorage.clearAuthentication();
    if (notify) await _onSessionExpired?.call();
  }

  void _throwForError(http.Response response) {
    if (response.statusCode < 400) return;
    var message = 'Server request failed (${response.statusCode})';
    try {
      final payload = jsonDecode(response.body);
      if (payload is Map<String, dynamic> && payload['detail'] is String) {
        message = payload['detail'] as String;
      }
    } on FormatException {
      if (response.body.isNotEmpty) message = response.body;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw AuthException(message);
    }
    throw ApiException(response.statusCode, message);
  }

  Map<String, dynamic> _decodeMap(http.Response response) {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) return decoded;
    throw const NetworkException('Server returned an invalid response.');
  }
}
