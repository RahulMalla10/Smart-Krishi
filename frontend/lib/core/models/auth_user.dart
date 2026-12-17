import 'package:krishi_smart/core/models/user_role.dart';

class AuthUser {
  const AuthUser({
    required this.id,
    required this.role,
    this.phone,
    this.email,
    this.fullName,
    this.emailVerified = false,
    this.shopName,
  });

  final String id;
  final UserRole role;
  final String? phone;
  final String? email;
  final String? fullName;
  final bool emailVerified;
  final String? shopName;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final role = json['role'];
    if (id is! String || role is! String) {
      throw const FormatException('Invalid user profile returned by the server');
    }
    return AuthUser(
      id: id,
      role: UserRole.fromString(role),
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      fullName: json['full_name'] as String?,
      emailVerified: json['email_verified'] as bool? ?? false,
      shopName: json['shop_name'] as String?,
    );
  }
}
