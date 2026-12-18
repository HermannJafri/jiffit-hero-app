import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jiffit_hero_app/core/app_language.dart';
import 'package:jiffit_hero_app/core/constants.dart';
import 'package:jiffit_hero_app/features/onboarding/providers/onboarding_provider.dart';
import 'package:jiffit_hero_app/features/onboarding/screens/source_screen.dart';

// Continue pushes the next onboarding step, so the screen needs a real router
// under it — without one the tap throws before the answer is recorded, which is
// the thing being asserted.
Widget _host(Widget child) => ProviderScope(
  child: AppLanguageScope(
    controller: AppLanguageController.instance,
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => child),
          GoRoute(
            path: '/onboarding/earnings',
            builder: (_, _) => const Scaffold(body: Text('earnings step')),
          ),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('every discovery source is offered', (tester) async {
    await tester.pumpWidget(_host(const SourceScreen()));
    await tester.pump(const Duration(milliseconds: 400));

    // The list is taller than the test viewport, so the last entries are built
      // but off screen — which is where they are for a hero on a short phone too.
    for (final source in kDiscoverySources) {
      expect(
        find.text(source, skipOffstage: false),
        findsOneWidget,
        reason: '$source is missing',
      );
    }

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Other opens a box, and Continue waits for it to be filled',
    (tester) async {
      late WidgetRef ref;
      await tester.pumpWidget(
        _host(
          Consumer(
            builder: (context, r, _) {
              ref = r;
              return const SourceScreen();
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      // A named answer needs no free text.
      await tester.tap(find.text('Instagram'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField, skipOffstage: false), findsNothing);

      // "Other" is only an answer once it says something.
      await tester.scrollUntilVisible(find.text('Other'), 200);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Other'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TextField, skipOffstage: false), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        ref.read(onboardingProvider).discoverySource,
        isNull,
        reason: 'an empty "Other" is not an answer',
      );

      await tester.scrollUntilVisible(
        find.byType(TextField, skipOffstage: false),
        200,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextField), 'Saw the van outside');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));

      final state = ref.read(onboardingProvider);
      expect(state.discoverySource, 'Other');
      expect(state.discoverySourceOther, 'Saw the van outside');

      await tester.pumpWidget(const SizedBox());
    },
  );
}
