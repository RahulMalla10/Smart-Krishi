import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:krishi_smart/core/models/auth_user.dart';

final authUserProvider = StateProvider<AuthUser?>((ref) => null);
final authSessionInitializedProvider = StateProvider<bool>((ref) => false);
