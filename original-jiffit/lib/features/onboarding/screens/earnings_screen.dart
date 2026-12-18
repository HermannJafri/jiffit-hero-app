import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/constants.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../../app_settings/app_settings_provider.dart';
import '../providers/onboarding_provider.dart';
import '../../../core/api_error.dart';

class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  String? _selected;
  bool _submitting = false;

  static const _subtitles = [
    'Fixed monthly salary regardless of job count',
    'Earn based on each job you complete',
  ];

  // Commission is offered only where this business actually pays it. Off, a new
  // hero is shown the one thing they will be paid rather than a choice whose
  // second half nobody intends to honour.
  List<String> _optionsFor(bool commissionEnabled) =>
      commissionEnabled ? kEarningsTypes : kEarningsTypes.take(1).toList();

  Future<void> _submit() async {
    if (_selected == null) return;
    setState(() => _submitting = true);
    ref.read(onboardingProvider.notifier).setEarningsType(_selected!);
    try {
      await ref.read(onboardingProvider.notifier).submitProfile();
      if (mounted) context.go('/onboarding/details');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t('failed_to_save_profile', params: {'error': apiErrorMessage(e)}),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final commissionEnabled = ref.watch(appSettingsProvider).pay.commissionEnabled;
    final options = _optionsFor(commissionEnabled);
    // With one option there is no choice to make, only a fact to state.
    if (options.length == 1 && _selected == null) _selected = options.first;

    return OnboardingScaffold(
      title: 'Preferred\nearnings type',
      subtitle: options.length == 1
          ? 'This is how heroes are paid here'
          : 'How would you like to be compensated?',
      step: 9,
      totalSteps: 9,
      body: ListView.builder(
        itemCount: options.length,
        itemBuilder: (_, i) => JiffitOptionCard(
          label: options[i],
          subtitle: l10n.text(_subtitles[i]),
          selected: _selected == options[i],
          onTap: () => setState(() => _selected = options[i]),
        ),
      ),
      bottom: JiffitButton(
        label: 'Submit Profile',
        onTap: _selected == null ? null : _submit,
        loading: _submitting,
        icon: Icons.check_circle_outline,
      ),
    );
  }
}
