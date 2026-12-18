import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../../../core/constants.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../../shared/widgets/onboarding_scaffold.dart';
import '../providers/onboarding_provider.dart';

/// Where this hero heard about Jiffit.
///
/// Asked once, at sign-up, because it is the only answer nobody can reconstruct
/// afterwards — a hero cannot be surveyed six months later about which pamphlet
/// they saw. The list is a fixed set so the answers stay countable; "Other"
/// opens a box, and only then, so the long tail is still readable without every
/// hero being handed a blank field to fill.
class SourceScreen extends ConsumerStatefulWidget {
  const SourceScreen({super.key});

  @override
  ConsumerState<SourceScreen> createState() => _SourceScreenState();
}

class _SourceScreenState extends ConsumerState<SourceScreen> {
  String? _selected;
  final _otherCtrl = TextEditingController();

  static const _icons = [
    Icons.camera_alt_outlined,
    Icons.thumb_up_alt_outlined,
    Icons.chat_bubble_outline,
    Icons.people_outline,
    Icons.work_outline,
    Icons.article_outlined,
    Icons.more_horiz,
  ];

  static const _subtitles = [
    'Saw Jiffit on Instagram',
    'Saw Jiffit on Facebook',
    'Got a message on WhatsApp',
    'A friend or another hero told me',
    'Found a job listing online',
    'Got a pamphlet or poster',
    'Somewhere else',
  ];

  bool get _isOther => _selected == kDiscoverySources.last;

  bool get _canContinue =>
      _selected != null && (!_isOther || _otherCtrl.text.trim().isNotEmpty);

  @override
  void dispose() {
    _otherCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return OnboardingScaffold(
      title: 'How did you hear\nabout Jiffit?',
      subtitle: 'This tells us where to look for more heroes like you',
      step: 8,
      totalSteps: 9,
      body: ListView(
        children: [
          for (var i = 0; i < kDiscoverySources.length; i++)
            JiffitOptionCard(
              label: kDiscoverySources[i],
              subtitle: l10n.text(_subtitles[i]),
              leading: Icon(_icons[i], size: 22, color: context.jf.brand),
              selected: _selected == kDiscoverySources[i],
              onTap: () => setState(() => _selected = kDiscoverySources[i]),
            ),
          if (_isOther) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _otherCtrl,
              maxLength: 120,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: context.jf.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.text('Tell us where you heard about Jiffit'),
              ),
            ),
          ],
        ],
      ),
      bottom: JiffitButton(
        label: 'Continue',
        onTap: _canContinue
            ? () {
                ref
                    .read(onboardingProvider.notifier)
                    .setDiscoverySource(
                      _selected!,
                      other: _isOther ? _otherCtrl.text.trim() : null,
                    );
                context.push('/onboarding/earnings');
              }
            : null,
      ),
    );
  }
}
