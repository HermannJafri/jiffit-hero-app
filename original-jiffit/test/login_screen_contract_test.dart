import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/app_language.dart';
import 'package:jiffit_hero_app/features/auth/screens/login_screen.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

void main() {
  testWidgets(
    'the number and the code are two states of one screen',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: AppLanguageScope(
            controller: AppLanguageController.instance,
            child: const MaterialApp(home: LoginScreen()),
          ),
        ),
      );

      // Step one asks for the number, and nothing else — no separate welcome
      // page in front of it, and no code field beside it.
      expect(find.text('Log in or sign up'), findsOneWidget);
      expect(find.byType(PinCodeTextField), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
