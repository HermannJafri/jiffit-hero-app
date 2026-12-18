/// One thing the office still needs before this hero can be verified.
class HeroProfileGap {
  final String key;
  final String label;

  /// WORK, PERSONAL, DOCUMENTS or FINANCIAL — the form's own sections.
  final String group;

  const HeroProfileGap({required this.key, required this.label, required this.group});

  factory HeroProfileGap.fromJson(Map<String, dynamic> json) => HeroProfileGap(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        group: json['group']?.toString() ?? 'PERSONAL',
      );

  Map<String, dynamic> toJson() => {'key': key, 'label': label, 'group': group};
}

class HeroAuthOutcome {
  final String applicationStatus;
  final bool requiresOnboarding;
  final String? onboardingStep;
  final bool profileComplete;
  final String accessLevel;
  final bool isVerified;
  final bool isActive;
  final bool isBlacklisted;

  /// What is still to be filled in, in the order the form shows it. Empty
  /// against a server that predates the check, so nobody is trapped by it.
  final List<HeroProfileGap> detailsMissing;
  final bool detailsComplete;

  const HeroAuthOutcome({
    required this.applicationStatus,
    required this.requiresOnboarding,
    required this.onboardingStep,
    required this.profileComplete,
    required this.accessLevel,
    required this.isVerified,
    required this.isActive,
    required this.isBlacklisted,
    this.detailsMissing = const [],
    this.detailsComplete = true,
  });

  factory HeroAuthOutcome.fromJson(Map<String, dynamic> json) {
    return HeroAuthOutcome(
      applicationStatus: json['applicationStatus'] as String,
      requiresOnboarding: json['requiresOnboarding'] as bool,
      onboardingStep: json['onboardingStep'] as String?,
      profileComplete: json['profileComplete'] as bool,
      accessLevel: json['accessLevel'] as String,
      isVerified: json['isVerified'] as bool,
      isActive: json['isActive'] as bool,
      isBlacklisted: json['isBlacklisted'] as bool,
      detailsMissing: ((json['profile'] as Map?)?['missing'] as List? ?? const [])
          .map((item) => HeroProfileGap.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList(),
      detailsComplete: (json['profile'] as Map?)?['complete'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'applicationStatus': applicationStatus,
    'requiresOnboarding': requiresOnboarding,
    'onboardingStep': onboardingStep,
    'profileComplete': profileComplete,
    'accessLevel': accessLevel,
    'isVerified': isVerified,
    'isActive': isActive,
    'isBlacklisted': isBlacklisted,
    'profile': {
      'complete': detailsComplete,
      'missing': detailsMissing.map((gap) => gap.toJson()).toList(),
    },
  };

  bool get allowsOperationalAccess => accessLevel == 'VERIFIED';
}

String heroAuthDestination(HeroAuthOutcome outcome) {
  switch (outcome.accessLevel) {
    case 'VERIFIED':
      return '/home';
    case 'PENDING':
      // An application the office cannot act on yet: the hero finishes it
      // rather than waiting on a review of half a profile. Every hero carried
      // over from the old system arrives here with nothing but a name.
      return outcome.detailsComplete ? '/pending' : '/onboarding/details';
    case 'REJECTED':
      return '/pending';
    case 'ONBOARDING':
      final step = outcome.onboardingStep;
      return step == null ? '/onboarding/details' : '/onboarding/$step';
    default:
      return '/access-blocked';
  }
}
