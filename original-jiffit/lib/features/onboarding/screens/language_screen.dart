import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/constants.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';

class LanguageScreen extends ConsumerStatefulWidget {
  const LanguageScreen({super.key});

  @override
  ConsumerState<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends ConsumerState<LanguageScreen> {
  String? _selected;

  static const _icons = ['🇬🇧', '🇮🇳', '🤝'];
  static const _subtitles = ['English only', 'हिंदी में', 'Mix of both'];
  static const _labels = ['English', 'हिंदी', 'Hinglish'];

  @override
  Widget build(BuildContext context) {
    return OnboardingScaffold(
      title: 'Choose your\nlanguage',
      subtitle: 'Select the language you\'re most comfortable with',
      step: 1,
      totalSteps: 9,
      body: ListView.builder(
        itemCount: kLanguages.length,
        itemBuilder: (_, i) => JiffitOptionCard(
          label: '${_icons[i]}  ${_labels[i]}',
          subtitle: _subtitles[i],
          selected: _selected == kLanguageCodes[i],
          onTap: () => setState(() => _selected = kLanguageCodes[i]),
        ),
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _selected == null
            ? null
            : () {
                AppLanguageController.instance.setLanguageCode(_selected!);
                ref.read(onboardingProvider.notifier).setLanguage(_selected!);
                context.push('/onboarding/name');
              },
      ),
    );
  }
}
