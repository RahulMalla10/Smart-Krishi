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
import 'package:krishi_smart/core/widgets/app_logo.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    super.key,
    this.initialRegistration = false,
    this.nextRoute,
  });

  final bool initialRegistration;
  final String? nextRoute;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _shopController = TextEditingController();
  final _panController = TextEditingController();
  late bool _registerMode = widget.initialRegistration;
  UserRole _registrationRole = UserRole.buyer;
  bool _loading = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _shopController.dispose();
    _panController.dispose();
    super.dispose();
  }

  void _setMode(bool register) {
    if (_loading || _registerMode == register) return;
    setState(() {
      _registerMode = register;
      _registrationRole = UserRole.buyer;
      _error = null;
    });
    _formKey.currentState?.reset();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = ref.read(authRepositoryProvider);
      if (_registerMode) {
        final user = await repository.register(
          fullName: _nameController.text,
          email: _emailController.text,
          phone: _phoneController.text,
          password: _passwordController.text,
          confirmPassword: _confirmController.text,
          role: _registrationRole,
          shopName: _shopController.text,
          panNumber: _panController.text,
        );
        if (user == null) {
          _passwordController.clear();
          _confirmController.clear();
          if (_registrationRole == UserRole.seller && mounted) {
            context.go(
              Uri(
                path: AppRoutes.verifyEmail,
                queryParameters: {
                  'email': _emailController.text.trim().toLowerCase(),
                },
              ).toString(),
            );
          } else if (mounted) {
            setState(() => _error = 'Registration could not be completed.');
          }
        } else {
          await _completeSignIn(user);
        }
      } else {
        final user = await repository.login(
          email: _emailController.text,
          password: _passwordController.text,
        );
        await _completeSignIn(user);
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _completeSignIn(AuthUser user) async {
    ref.read(authUserProvider.notifier).state = user;
    ref.read(authSessionInitializedProvider.notifier).state = true;
    await ref.read(userRoleProvider.notifier).setRole(user.role);
    ref.read(routerRefreshProvider).notifyRouter();
    final nextRoute = widget.nextRoute;
    final nextUri = Uri.tryParse(nextRoute ?? '');
    if (mounted) {
      context.go(
        nextRoute != null &&
                nextRoute.startsWith('/') &&
                !nextRoute.startsWith('//') &&
                nextUri != null &&
                !nextUri.hasAuthority &&
                !nextUri.hasScheme
            ? nextRoute
            : AppRoutes.home,
      );
    }
  }

  String? _required(String? value, String label) {
    if (value == null || value.trim().isEmpty) return '$label is required.';
    return null;
  }

  String? _validateEmail(String? value) {
    final required = _required(value, 'Email');
    if (required != null) return required;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value!.trim())) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final required = _required(value, 'Phone number');
    if (required != null) return required;
    final digits = value!.replaceAll(RegExp(r'\D'), '');
    final nationalDigits = digits.startsWith('977')
        ? digits.substring(3)
        : digits;
    if (nationalDigits.length != 10) {
      return 'Enter a 10-digit number; +977 is added automatically.';
    }
    return null;
  }

  String? _validateName(String? value) {
    final required = _required(value, 'Full name');
    if (required != null) return required;
    if (value!.trim().length < 2) return 'Enter your full name.';
    return null;
  }

  String? _validateShopName(String? value) {
    final required = _required(value, 'Shop name');
    if (required != null) return required;
    if (value!.trim().length < 2) return 'Enter a valid shop name.';
    return null;
  }

  String? _validatePassword(String? value) {
    final required = _required(value, 'Password');
    if (required != null) return required;
    if (value!.length < 8 ||
        !RegExp(r'[a-z]').hasMatch(value) ||
        !RegExp(r'[A-Z]').hasMatch(value) ||
        !RegExp(r'\d').hasMatch(value) ||
        !RegExp(r'[^A-Za-z0-9]').hasMatch(value)) {
      return 'Use 8+ characters with uppercase, lowercase, a number, and a symbol.';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final required = _required(value, 'Confirm password');
    if (required != null) return required;
    if (value != _passwordController.text) return 'Passwords do not match.';
    return null;
  }

  String? _validatePan(String? value) {
    final required = _required(value, 'PAN number');
    if (required != null) return required;
    if (!RegExp(r'^\d{9}$').hasMatch(value!.trim())) {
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
    final theme = Theme.of(context);
    final registration = _registerMode;
    final sellerRegistration =
        registration && _registrationRole == UserRole.seller;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go(AppRoutes.home),
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to marketplace',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(child: AppLogo(size: 64)),
                        const SizedBox(height: 12),
                        Text(
                          registration ? 'Create your account' : 'Welcome back',
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          registration
                              ? 'Join Smart Krishi as a buyer or seller.'
                              : 'Sign in to continue to Smart Krishi.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 22),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: false, label: Text('Sign in')),
                            ButtonSegment(
                              value: true,
                              label: Text('Create account'),
                            ),
                          ],
                          selected: {_registerMode},
                          onSelectionChanged: _loading
                              ? null
                              : (selection) => _setMode(selection.first),
                        ),
                        const SizedBox(height: 20),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          child: Form(
                            key: _formKey,
                            autovalidateMode: AutovalidateMode.disabled,
                            child: Column(
                              key: ValueKey(_registerMode),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (registration) ...[
                                  _field(
                                    controller: _nameController,
                                    label: 'Full name',
                                    validator: _validateName,
                                    autofillHints: const [AutofillHints.name],
                                    textCapitalization:
                                        TextCapitalization.words,
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                _field(
                                  controller: _emailController,
                                  label: 'Email',
                                  keyboardType: TextInputType.emailAddress,
                                  autofillHints: const [AutofillHints.email],
                                  validator: _validateEmail,
                                ),
                                if (registration) ...[
                                  const SizedBox(height: 14),
                                  _field(
                                    controller: _phoneController,
                                    label: 'Phone number',
                                    prefixText: '+977 ',
                                    keyboardType: TextInputType.phone,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    validator: _validatePhone,
                                  ),
                                  const SizedBox(height: 18),
                                  SegmentedButton<UserRole>(
                                    segments: const [
                                      ButtonSegment(
                                        value: UserRole.buyer,
                                        label: Text('Buyer'),
                                        icon: Icon(Icons.shopping_bag_outlined),
                                      ),
                                      ButtonSegment(
                                        value: UserRole.seller,
                                        label: Text('Seller'),
                                        icon: Icon(Icons.storefront_outlined),
                                      ),
                                    ],
                                    selected: {_registrationRole},
                                    onSelectionChanged: _loading
                                        ? null
                                        : (selection) => setState(() {
                                            _registrationRole = selection.first;
                                          }),
                                  ),
                                  if (sellerRegistration) ...[
                                    const SizedBox(height: 14),
                                    _field(
                                      controller: _shopController,
                                      label: 'Shop name',
                                      textCapitalization:
                                          TextCapitalization.words,
                                      validator: _validateShopName,
                                    ),
                                    const SizedBox(height: 14),
                                    _field(
                                      controller: _panController,
                                      label: 'PAN number',
                                      keyboardType: TextInputType.number,
                                      validator: _validatePan,
                                    ),
                                  ],
                                ],
                                const SizedBox(height: 14),
                                _field(
                                  controller: _passwordController,
                                  label: 'Password',
                                  obscureText: !_showPassword,
                                  autofillHints: [
                                    registration
                                        ? AutofillHints.newPassword
                                        : AutofillHints.password,
                                  ],
                                  validator: registration
                                      ? _validatePassword
                                      : (value) => _required(value, 'Password'),
                                  trailing: IconButton(
                                    tooltip: _showPassword
                                        ? 'Hide password'
                                        : 'Show password',
                                    onPressed: () => setState(
                                      () => _showPassword = !_showPassword,
                                    ),
                                    icon: Icon(
                                      _showPassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                  ),
                                  onFieldSubmitted: (_) => _submit(),
                                ),
                                if (registration) ...[
                                  const SizedBox(height: 14),
                                  _field(
                                    controller: _confirmController,
                                    label: 'Confirm password',
                                    obscureText: !_showPassword,
                                    autofillHints: const [
                                      AutofillHints.newPassword,
                                    ],
                                    validator: _validateConfirmPassword,
                                    onFieldSubmitted: (_) => _submit(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          _MessageBanner(message: _error!, isError: true),
                        ],
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  registration
                                      ? sellerRegistration
                                            ? 'Create seller account'
                                            : 'Create buyer account'
                                      : 'Sign in',
                                ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: _loading
                              ? null
                              : () => _setMode(!_registerMode),
                          child: Text(
                            registration
                                ? 'Already have an account? Sign in'
                                : 'New to Smart Krishi? Create an account',
                          ),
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

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
    Iterable<String>? autofillHints,
    String? prefixText,
    bool obscureText = false,
    TextCapitalization textCapitalization = TextCapitalization.none,
    Widget? trailing,
    void Function(String)? onFieldSubmitted,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      obscureText: obscureText,
      textCapitalization: textCapitalization,
      autocorrect: false,
      enableSuggestions: !obscureText,
      validator: validator,
      onFieldSubmitted: onFieldSubmitted,
      decoration: InputDecoration(
        labelText: label,
        prefixText: prefixText,
        suffixIcon: trailing,
      ),
    );
  }
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : theme.colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: TextStyle(color: color)),
    );
  }
}
