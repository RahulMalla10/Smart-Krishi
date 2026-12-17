import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/core/providers/auth_session_provider.dart';
import 'package:krishi_smart/core/providers/user_role_provider.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/core/widgets/splash_loader.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.nextRoute});

  final String? nextRoute;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const _minDisplayDuration = Duration(milliseconds: 2200);

  @override
  void initState() {
    super.initState();
    _navigateWhenReady();
  }

  Future<void> _navigateWhenReady() async {
    final startedAt = DateTime.now();
    final wasLoggedOut = await ref.read(secureStorageProvider).isLoggedOut();
    if (wasLoggedOut) {
      ref.read(authSessionInitializedProvider.notifier).state = true;
      final lang = await ref.read(secureStorageProvider).getPreferredLanguage();
      if (lang.isNotEmpty) {
        ref.read(localeProvider.notifier).setLocale(lang);
      }
      final role = await ref.read(secureStorageProvider).getUserRole();
      await ref.read(userRoleProvider.notifier).setRole(role);
      if (mounted) {
        context.go(_safeNextRoute(widget.nextRoute) ?? AppRoutes.login);
      }
      return;
    }

    await ref.read(authRepositoryProvider).ensureInitialSetup();

    final lang = await ref.read(secureStorageProvider).getPreferredLanguage();
    if (lang.isNotEmpty) {
      ref.read(localeProvider.notifier).setLocale(lang);
    }

    final role = await ref.read(secureStorageProvider).getUserRole();
    await ref.read(userRoleProvider.notifier).setRole(role);

    try {
      final user = await ref.read(authRepositoryProvider).restoreSession();
      ref.read(authUserProvider.notifier).state = user;
      ref.read(authSessionInitializedProvider.notifier).state = true;
      if (user != null) {
        await ref.read(userRoleProvider.notifier).setRole(user.role);
      }
    } on NetworkException {
      ref.read(authUserProvider.notifier).state = null;
      ref.read(authSessionInitializedProvider.notifier).state = true;
    }

    final elapsed = DateTime.now().difference(startedAt);
    if (elapsed < _minDisplayDuration) {
      await Future.delayed(_minDisplayDuration - elapsed);
    }

    if (!mounted) return;
    final nextRoute = widget.nextRoute;
    context.go(_safeNextRoute(nextRoute) ?? AppRoutes.home);
  }

  String? _safeNextRoute(String? nextRoute) {
    if (nextRoute == null ||
        !nextRoute.startsWith('/') ||
        nextRoute.startsWith('//')) {
      return null;
    }
    final uri = Uri.tryParse(nextRoute);
    if (uri == null || uri.hasAuthority || uri.hasScheme) return null;
    return nextRoute;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: const Center(child: SplashLoader(size: 180)),
    );
  }
}
