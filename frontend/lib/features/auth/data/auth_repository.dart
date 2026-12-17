import 'package:krishi_smart/core/database/app_database.dart';
import 'package:krishi_smart/core/models/auth_user.dart';
import 'package:krishi_smart/core/models/user_role.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/network/api_client.dart';
import 'package:krishi_smart/core/security/secure_storage_service.dart';
import 'package:uuid/uuid.dart';

class AuthRepository {
  AuthRepository({
    required ApiClient apiClient,
    required SecureStorageService secureStorage,
    required AppDatabase database,
  }) : _apiClient = apiClient,
       _secureStorage = secureStorage,
       _database = database;

  final ApiClient _apiClient;
  final SecureStorageService _secureStorage;
  final AppDatabase _database;

  Future<bool> isOnboardingComplete() => _secureStorage.isOnboardingComplete();

  /// First launch: skip wizard screens; defaults (Nepali, buyer). Permissions asked later.
  Future<void> ensureInitialSetup() async {
    if (await isOnboardingComplete()) return;

    const language = 'ne';
    const role = UserRole.buyer;

    await _secureStorage.setOnboardingComplete(true);
    await _secureStorage.setPreferredLanguage(language);
    await _secureStorage.setUserRole(role.storageValue);
    await _database.upsertFarmerProfile({
      'id': const Uuid().v4(),
      'consent_location': 0,
      'consent_photos': 0,
      'preferred_language': language,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> completeOnboarding({
    required bool consentLocation,
    required bool consentPhotos,
    required String preferredLanguage,
    required UserRole userRole,
  }) async {
    await _secureStorage.setOnboardingComplete(true);
    await _secureStorage.setPreferredLanguage(preferredLanguage);
    await _secureStorage.setUserRole(userRole.storageValue);
    await _database.upsertFarmerProfile({
      'id': const Uuid().v4(),
      'consent_location': consentLocation ? 1 : 0,
      'consent_photos': consentPhotos ? 1 : 0,
      'preferred_language': preferredLanguage,
      'updated_at': DateTime.now().toIso8601String(),
    });
  }

  Future<bool> isLoggedIn() async {
    final session = await _secureStorage.readSession();
    return session != null && session.isNotEmpty;
  }

  Future<AuthUser?> restoreSession() async {
    if (!await isLoggedIn()) return null;
    try {
      final response = await _apiClient.get('/api/v1/auth/me');
      if (response is! Map<String, dynamic>) {
        throw const AuthException('Could not restore the signed-in account.');
      }
      final user = AuthUser.fromJson(response);
      await _secureStorage.writeAccountId(user.id);
      await _secureStorage.setUserRole(user.role.storageValue);
      await _secureStorage.setLoggedOut(false);
      return user;
    } on AuthException {
      await _secureStorage.clearAuthentication();
      return null;
    }
  }

  Future<String> currentAccountId() async {
    final userId = await _secureStorage.readAccountId();
    if (userId != null && userId.isNotEmpty) return userId;
    if (!await isLoggedIn()) {
      throw const AuthException('Sign in before using marketplace features.');
    }
    final response = await _apiClient.get('/api/v1/auth/me');
    if (response is! Map<String, dynamic> || response['id'] is! String) {
      throw const AuthException('Could not identify the signed-in account.');
    }
    final id = response['id'] as String;
    await _secureStorage.writeAccountId(id);
    return id;
  }

  Future<void> sendOtp(String phone) async {
    final normalized = _normalizePhone(phone);
    await _apiClient.post(
      '/api/v1/auth/otp/request',
      body: {'phone': normalized},
      authenticated: false,
    );
  }

  Future<AuthUser> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final normalized = _normalizePhone(phone);
    final role = await _secureStorage.getUserRole();
    final response = await _apiClient.post(
      '/api/v1/auth/otp/verify',
      body: {'phone': normalized, 'code': otp, 'role': role.storageValue},
      authenticated: false,
    );
    return _storeTokenResponse(response);
  }

  Future<AuthUser> login({
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(
      '/api/v1/auth/login',
      body: {'email': email.trim().toLowerCase(), 'password': password},
      authenticated: false,
    );
    return _storeTokenResponse(response);
  }

  Future<AuthUser?> register({
    required String fullName,
    required String email,
    required String phone,
    required String password,
    required String confirmPassword,
    required UserRole role,
    String? shopName,
    String? panNumber,
  }) async {
    final response = await _apiClient.post(
      '/api/v1/auth/register',
      body: {
        'full_name': fullName.trim(),
        'email': email.trim().toLowerCase(),
        'phone': _normalizePhone(phone),
        'password': password,
        'confirm_password': confirmPassword,
        'role': role.storageValue,
        if (role == UserRole.seller) 'shop_name': shopName?.trim(),
        if (role == UserRole.seller) 'pan_number': panNumber?.trim(),
      },
      authenticated: false,
    );
    if (response['access_token'] is! String) return null;
    return _storeTokenResponse(response);
  }

  Future<AuthUser> verifyEmail({
    required String email,
    required String code,
  }) async {
    final response = await _apiClient.post(
      '/api/v1/auth/email/verify',
      body: {'email': email.trim().toLowerCase(), 'code': code},
      authenticated: false,
    );
    return _storeTokenResponse(response);
  }

  Future<String> resendVerification(String email) async {
    final response = await _apiClient.post(
      '/api/v1/auth/email/resend',
      body: {'email': email.trim().toLowerCase()},
      authenticated: false,
    );
    final detail = response['detail'];
    if (detail is! String) {
      throw const AuthException('The server returned an invalid response.');
    }
    return detail;
  }

  Future<AuthUser?> switchRole({
    required UserRole role,
    String? email,
    String? shopName,
    String? panNumber,
  }) async {
    final response = await _apiClient.post(
      '/api/v1/auth/me/switch-role',
      body: {
        'role': role.storageValue,
        if (role == UserRole.seller) 'email': email?.trim().toLowerCase(),
        if (role == UserRole.seller) 'shop_name': shopName?.trim(),
        if (role == UserRole.seller) 'pan_number': panNumber?.trim(),
      },
    );
    if (response['access_token'] is! String) return null;
    return _storeTokenResponse(response);
  }

  Future<AuthUser> _storeTokenResponse(Map<String, dynamic> response) async {
    final token = response['access_token'];
    final refreshToken = response['refresh_token'];
    final userJson = response['user'];
    if (token is! String ||
        refreshToken is! String ||
        userJson is! Map<String, dynamic>) {
      throw const AuthException(
        'The server returned an invalid sign-in response.',
      );
    }
    final user = AuthUser.fromJson(userJson);
    await _secureStorage.writeSession(token);
    await _secureStorage.writeRefreshToken(refreshToken);
    await _secureStorage.writeAccountId(user.id);
    await _secureStorage.setUserRole(user.role.storageValue);
    await _secureStorage.setLoggedOut(false);
    return user;
  }

  Future<String?> clearLocalSession() async {
    final refreshToken = await _secureStorage.readRefreshToken();
    await _secureStorage.clearAuthentication();
    return refreshToken;
  }

  Future<void> revokeSession(String? refreshToken) async {
    if (refreshToken == null || refreshToken.isEmpty) return;
    await _apiClient.post(
      '/api/v1/auth/logout',
      body: {'refresh_token': refreshToken},
      authenticated: false,
    );
  }

  Future<void> signOut() async {
    final refreshToken = await clearLocalSession();
    await revokeSession(refreshToken);
  }

  Future<void> logout() async {
    await signOut();
  }

  String _normalizePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('977')) return '+$digits';
    if (digits.length == 10) return '+977$digits';
    return '+$digits';
  }
}
