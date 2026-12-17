import 'package:flutter/material.dart';

class AppFeedback {
  const AppFeedback._();

  static void showError(BuildContext context, String message) {
    final theme = Theme.of(context);
    _show(
      ScaffoldMessenger.of(context),
      theme.textTheme,
      message: message,
      icon: Icons.error_outline,
      background: theme.colorScheme.errorContainer,
      foreground: theme.colorScheme.onErrorContainer,
    );
  }

  static void showSuccess(BuildContext context, String message) {
    final theme = Theme.of(context);
    _show(
      ScaffoldMessenger.of(context),
      theme.textTheme,
      message: message,
      icon: Icons.check_circle_outline,
      background: theme.colorScheme.primaryContainer,
      foreground: theme.colorScheme.onPrimaryContainer,
    );
  }

  static void showSuccessOnMessenger(
    ScaffoldMessengerState messenger,
    ThemeData theme,
    String message,
  ) {
    _show(
      messenger,
      theme.textTheme,
      message: message,
      icon: Icons.check_circle_outline,
      background: theme.colorScheme.primaryContainer,
      foreground: theme.colorScheme.onPrimaryContainer,
    );
  }

  static void showErrorOnMessenger(
    ScaffoldMessengerState messenger,
    ThemeData theme,
    String message,
  ) {
    _show(
      messenger,
      theme.textTheme,
      message: message,
      icon: Icons.error_outline,
      background: theme.colorScheme.errorContainer,
      foreground: theme.colorScheme.onErrorContainer,
    );
  }

  static void _show(
    ScaffoldMessengerState messenger,
    TextTheme textTheme, {
    required String message,
    required IconData icon,
    required Color background,
    required Color foreground,
  }) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Row(
            children: [
              Icon(icon, color: foreground, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(color: foreground),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
