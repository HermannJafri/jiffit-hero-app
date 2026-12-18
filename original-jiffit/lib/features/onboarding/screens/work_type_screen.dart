import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/constants.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';

class WorkTypeScreen extends ConsumerStatefulWidget {
  const WorkTypeScreen({super.key});

  @override
  ConsumerState<WorkTypeScreen> createState() => _WorkTypeScreenState();
}

class _WorkTypeScreenState extends ConsumerState<WorkTypeScreen> {
  String? _selected;

  static const _subtitles = [
    'A cleaning partner who works without a bike',
    'A cleaning partner who brings a bike to the job',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return OnboardingScaffold(
      title: 'How will you\nwork?',
      subtitle: 'This helps us match you to the right jobs',
      step: 6,
      totalSteps: 9,
      body: ListView.builder(
        itemCount: kWorkTypes.length,
        itemBuilder: (_, i) => JiffitOptionCard(
          label: kWorkTypes[i],
          subtitle: l10n.text(_subtitles[i]),
          selected: _selected == kWorkTypes[i],
          onTap: () => setState(() => _selected = kWorkTypes[i]),
        ),
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _selected == null
            ? null
            : () {
                ref.read(onboardingProvider.notifier).setWorkType(_selected!);
                context.push('/onboarding/vehicle');
              },
      ),
    );
  }
}
