import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:krishi_smart/core/models/auth_user.dart';
import 'package:krishi_smart/core/providers/app_providers.dart';
import 'package:krishi_smart/core/providers/auth_session_provider.dart';
import 'package:krishi_smart/core/providers/user_role_provider.dart';
import 'package:krishi_smart/core/routing/app_router.dart';
import 'package:krishi_smart/core/routing/router_refresh.dart';

class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _loading = false;
  int _resendSeconds = 60;
  Timer? _resendTimer;
  String? _error;
  String? _message;
  AuthUser? _user;

  @override
  void initState() {
    super.initState();
    if (widget.email.isNotEmpty) _startResendTimer();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        setState(() => _resendSeconds = 0);
        timer.cancel();
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final user = await ref
          .read(authRepositoryProvider)
          .verifyEmail(email: widget.email, code: _codeController.text.trim());
      _resendTimer?.cancel();
      ref.read(authUserProvider.notifier).state = user;
      ref.read(authSessionInitializedProvider.notifier).state = true;
      await ref.read(userRoleProvider.notifier).setRole(user.role);
      ref.read(routerRefreshProvider).notifyRouter();
      if (mounted) setState(() => _user = user);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    if (widget.email.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final message = await ref
          .read(authRepositoryProvider)
          .resendVerification(widget.email);
      if (mounted) {
        setState(() {
          _message = message;
          _resendSeconds = 60;
        });
        _startResendTimer();
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _validateCode(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Enter the code sent to your email.';
    }
    if (!RegExp(r'^\d{6}$').hasMatch(value.trim())) {
      return 'The code must contain 6 digits.';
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
    final verified = _user != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify seller email')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        verified
                            ? Icons.mark_email_read_outlined
                            : Icons.mark_email_unread_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        verified ? 'Email verified' : 'Enter your email code',
                        style: theme.textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        verified
                            ? 'Your seller account is ready.'
                            : widget.email.isEmpty
                            ? 'Open verification from the app to enter your code.'
                            : 'We sent a 6-digit code to ${widget.email}. It expires in 24 hours.',
                        textAlign: TextAlign.center,
                      ),
                      if (!verified) ...[
                        const SizedBox(height: 20),
                        Form(
                          key: _formKey,
                          child: TextFormField(
                            controller: _codeController,
                            keyboardType: TextInputType.number,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            maxLength: 6,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall,
                            decoration: const InputDecoration(
                              labelText: '6-digit code',
                              counterText: '',
                            ),
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: _validateCode,
                            onFieldSubmitted: (_) => _verify(),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        if (_message != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _message!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.primary),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _loading || widget.email.isEmpty
                              ? null
                              : _verify,
                          child: _loading
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Verify code'),
                        ),
                        TextButton(
                          onPressed:
                              _loading ||
                                  widget.email.isEmpty ||
                                  _resendSeconds > 0
                              ? null
                              : _resend,
                          child: Text(
                            _resendSeconds > 0
                                ? 'Resend code ($_resendSeconds s)'
                                : 'Resend code',
                          ),
                        ),
                      ] else ...[
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => context.go(AppRoutes.home),
                          child: const Text('Continue to Smart Krishi'),
                        ),
                      ],
                    ],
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
