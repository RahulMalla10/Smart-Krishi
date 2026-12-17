import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:krishi_smart/core/errors/app_exception.dart';
import 'package:krishi_smart/core/l10n/app_strings.dart';
import 'package:krishi_smart/core/l10n/locale_provider.dart';
import 'package:krishi_smart/features/auth/presentation/login_screen.dart';

void main() {
  test('ConsentRequiredException has default message', () {
    const e = ConsentRequiredException();
    expect(e.message, contains('consent'));
  });

  testWidgets(
    'registration only shows validation errors for the edited field',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [stringsProvider.overrideWith((ref) => AppStrings('en'))],
          child: const MaterialApp(
            home: LoginScreen(initialRegistration: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Email is required.'), findsNothing);
      expect(find.text('Full name is required.'), findsNothing);
      await tester.enterText(find.byType(TextFormField).at(1), 'invalid-email');
      await tester.pump();

      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Full name is required.'), findsNothing);
      expect(find.text('Phone number is required.'), findsNothing);
    },
  );
}
