import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';

class NameScreen extends ConsumerStatefulWidget {
  const NameScreen({super.key});

  @override
  ConsumerState<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends ConsumerState<NameScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      title: 'What\'s your\nname?',
      subtitle: 'This will appear on your profile and job assignments',
      step: 2,
      totalSteps: 9,
      body: TextField(
        controller: _ctrl,
        textCapitalization: TextCapitalization.words,
        autofocus: true,
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(
          hintText: context.l10n.text('Enter your full name'),
          prefixIcon: Icon(Icons.person_outline),
        ),
        onChanged: (_) => setState(() {}),
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _ctrl.text.trim().length < 2
            ? null
            : () {
                ref
                    .read(onboardingProvider.notifier)
                    .setName(_ctrl.text.trim());
                context.push('/onboarding/job-role');
              },
      ),
    );
  }
}
