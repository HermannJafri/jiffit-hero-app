import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/auth/providers/auth_provider.dart';
import 'package:jiffit_hero_app/core/hero_session_events.dart';
import 'package:jiffit_hero_app/features/onboarding/providers/onboarding_provider.dart';
import 'support/hero_auth_test_support.dart';

void main() {
  test(
    'logout resets onboarding and referral state for a clean account switch',
    () async {
      final store = FakeHeroSessionStore();
      final notifier = AuthNotifier(
        client: Dio(),
        storeLoader: () async => store,
        unregisterDevice: () async {},
      );
      final container = ProviderContainer(
        overrides: [authProvider.overrideWith((ref) => notifier)],
      );
      addTearDown(container.dispose);

      final loggedIn = heroAuthData();
      heroSessionEvents.add(
        HeroSessionRefreshed(
          'access-token',
          Map<String, dynamic>.from(loggedIn['hero'] as Map),
          storedHeroSession().outcome,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(container.read(authProvider).hero?.id, 7);

      container.read(onboardingProvider.notifier)
        ..setLanguage('en')
        ..setName('Previous Hero')
        ..setReferralCode('OLDREF');
      expect(container.read(onboardingProvider).referralCode, 'OLDREF');

      await notifier.logout();
      await Future<void>.delayed(Duration.zero);

      final reset = container.read(onboardingProvider);
      expect(reset.language, isNull);
      expect(reset.name, isNull);
      expect(reset.referralCode, isNull);
    },
  );
}
