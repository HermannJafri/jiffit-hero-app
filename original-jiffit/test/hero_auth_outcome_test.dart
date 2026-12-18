import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/auth/models/hero_auth_outcome.dart';

HeroAuthOutcome outcome(String accessLevel, String status, {String? step}) =>
    HeroAuthOutcome(
      applicationStatus: status,
      requiresOnboarding: accessLevel == 'ONBOARDING',
      onboardingStep: step,
      profileComplete: step == null,
      accessLevel: accessLevel,
      isVerified: accessLevel == 'VERIFIED',
      isActive: true,
      isBlacklisted: false,
    );

void main() {
  test('every backend Hero access state maps to its allowed screen', () {
    expect(heroAuthDestination(outcome('VERIFIED', 'VERIFIED')), '/home');
    expect(
      heroAuthDestination(outcome('PENDING', 'PENDING_APPROVAL')),
      '/pending',
    );
    expect(heroAuthDestination(outcome('REJECTED', 'REJECTED')), '/pending');
    expect(
      heroAuthDestination(outcome('BLOCKED', 'SUSPENDED')),
      '/access-blocked',
    );
  });

  test('onboarding outcome routes to the exact backend-provided step', () {
    for (final step in const [
      'language',
      'name',
      'job-role',
      'city',
      'hub',
      'work-type',
      'vehicle',
      'earnings',
    ]) {
      expect(
        heroAuthDestination(outcome('ONBOARDING', 'INCOMPLETE', step: step)),
        '/onboarding/$step',
      );
    }
    expect(
      heroAuthDestination(outcome('ONBOARDING', 'INCOMPLETE')),
      '/access-blocked',
    );
  });

  test(
    'the same destination function supports immediate and restart routing',
    () {
      final contract = outcome('PENDING', 'PENDING_APPROVAL');
      final immediateRoute = heroAuthDestination(contract);
      final restoredRoute = heroAuthDestination(
        HeroAuthOutcome.fromJson(contract.toJson()),
      );
      expect(restoredRoute, immediateRoute);
    },
  );
}
