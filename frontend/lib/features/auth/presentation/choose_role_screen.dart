import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:krishi_smart/core/models/auth_user.dart';
import 'package:krishi_smart/core/models/user_role.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/core/providers/auth_session_provider.dart';
import 'package:krishi_smart/core/providers/user_role_provider.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/core/routing/router_refresh.dart';

class ChooseRoleScreen extends ConsumerStatefulWidget {
  const ChooseRoleScreen({super.key});

  @override
  ConsumerState<ChooseRoleScreen> createState() => _ChooseRoleScreenState();
}

class _ChooseRoleScreenState extends ConsumerState<ChooseRoleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _shopController = TextEditingController();
  final _panController = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authUserProvider);
    if (user?.email != null) _emailController.text = user!.email!;
    if (user?.shopName != null) _shopController.text = user!.shopName!;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _shopController.dispose();
    _panController.dispose();
    super.dispose();
  }

  Future<void> _switchToBuyer() async {
    await _switchRole(UserRole.buyer);
  }

  Future<void> _switchToSeller() async {
    if (!_formKey.currentState!.validate()) return;
    await _switchRole(
      UserRole.seller,
      email: _emailController.text,
      shopName: _shopController.text,
      panNumber: _panController.text,
    );
  }

  Future<void> _switchRole(
    UserRole role, {
    String? email,
    String? shopName,
    String? panNumber,
  }) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .switchRole(
            role: role,
            email: email,
            shopName: shopName,
            panNumber: panNumber,
          );
      if (user == null) {
        if (mounted) {
          context.go(
            Uri(
              path: AppRoutes.verifyEmail,
              queryParameters: {'email': email?.trim().toLowerCase() ?? ''},
            ).toString(),
          );
        }
        return;
      }
      await _applyUser(user);
      if (mounted) context.go(AppRoutes.home);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyUser(AuthUser user) async {
    ref.read(authUserProvider.notifier).state = user;
    ref.read(authSessionInitializedProvider.notifier).state = true;
    await ref.read(userRoleProvider.notifier).setRole(user.role);
    ref.read(routerRefreshProvider).notifyRouter();
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) return 'Email is required.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validateShop(String? value) {
    if (value == null || value.trim().length < 2) {
      return 'Enter a shop name.';
    }
    return null;
  }

  String? _validatePan(String? value) {
    if (value == null || !RegExp(r'^\d{9}$').hasMatch(value.trim())) {
      return 'Enter the 9-digit PAN number.';
    }
    return null;
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    return message.startsWith('Exception: ')
        ? message.substring('Exception: '.length)
        : message;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider);
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isSeller = user.role == UserRole.seller;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Switch account type')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: isSeller
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Icon(
                              Icons.storefront_outlined,
                              size: 52,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Switch to Buyer',
                              style: theme.textTheme.headlineSmall,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Your shop details and verified email will remain on your account.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            if (_error != null) _RoleMessage(_error!, true),
                            FilledButton(
                              onPressed: _loading ? null : _switchToBuyer,
                              child: _loading
                                  ? const CircularProgressIndicator()
                                  : const Text('Switch to Buyer'),
                            ),
                          ],
                        )
                      : Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Icon(
                                Icons.storefront_outlined,
                                size: 52,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Become a Seller',
                                style: theme.textTheme.headlineSmall,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'We will email a verification code. Seller access is enabled after you enter it.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                validator: _validateEmail,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _shopController,
                                textCapitalization: TextCapitalization.words,
                                validator: _validateShop,
                                decoration: const InputDecoration(
                                  labelText: 'Shop name',
                                ),
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _panController,
                                keyboardType: TextInputType.number,
                                validator: _validatePan,
                                decoration: const InputDecoration(
                                  labelText: 'PAN number',
                                  helperText: 'Enter the 9-digit PAN number.',
                                ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                _RoleMessage(_error!, true),
                              ],
                              const SizedBox(height: 20),
                              FilledButton(
                                onPressed: _loading ? null : _switchToSeller,
                                child: _loading
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Continue to email code'),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleMessage extends StatelessWidget {
  const _RoleMessage(this.message, this.isError);

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(message, style: TextStyle(color: color)),
    );
  }
}
