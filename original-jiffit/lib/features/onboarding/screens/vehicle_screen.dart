import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/constants.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';

class VehicleScreen extends ConsumerStatefulWidget {
  const VehicleScreen({super.key});

  @override
  ConsumerState<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends ConsumerState<VehicleScreen> {
  String? _selected;

  static const _icons = [
    Icons.pedal_bike,
    Icons.two_wheeler,
    Icons.electric_moped,
    Icons.not_interested,
    Icons.electric_moped,
  ];

  static const _subtitles = [
    'Own a bicycle',
    'Own a petrol/diesel bike',
    'Own an electric bike',
    'Do not own any vehicle',
    'Want to rent an EV from Jiffit',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return OnboardingScaffold(
      title: 'Which vehicle\ndo you use?',
      subtitle: 'Tell us what vehicle you use for work',
      step: 7,
      totalSteps: 9,
      body: ListView.builder(
        itemCount: kVehicleTypes.length,
        itemBuilder: (_, i) => JiffitOptionCard(
          label: kVehicleTypes[i],
          subtitle: l10n.text(_subtitles[i]),
          leading: Icon(_icons[i], size: 22, color: const Color(0xFF6B7280)),
          selected: _selected == kVehicleTypes[i],
          onTap: () => setState(() => _selected = kVehicleTypes[i]),
        ),
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _selected == null
            ? null
            : () {
                ref
                    .read(onboardingProvider.notifier)
                    .setVehicleType(_selected!);
                context.push('/onboarding/source');
              },
      ),
    );
  }
}
