import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/brutal.dart';
import '../providers/day_team_provider.dart';

const _vehicleLabels = {
  'BIKE': 'Bike',
  'ELECTRIC_BIKE': 'Electric bike',
  'CYCLE': 'Cycle',
  'NO_VEHICLE': 'No vehicle',
  'COMPANY_EV': 'Company EV',
};

String _distance(int? meters) {
  if (meters == null) return '';
  if (meters < 1000) return '$meters m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

/// Today's two-hero team.
///
/// After punching in, the hero — usually the one with the bike — picks a
/// partner from the heroes punched in and still without a team, nearest first.
/// The partner does not have to accept: being picked is enough. Jobs then come
/// to the lead, and the partner goes on every job the lead accepts.
class DayTeamScreen extends ConsumerStatefulWidget {
  const DayTeamScreen({super.key});

  @override
  ConsumerState<DayTeamScreen> createState() => _DayTeamScreenState();
}

class _DayTeamScreenState extends ConsumerState<DayTeamScreen> {
  int? _adding;
  bool _breaking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(dayTeamProvider.notifier).load());
  }

  Future<void> _add(DayTeamHero hero) async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('Make a team?')),
        content: Text('${hero.displayName} ${l10n.text('will be your partner for today. Jobs will come to you, and they will go with you on every job.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.text('Cancel'))),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.text('Make team'))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _adding = hero.id);
    try {
      await ref.read(dayTeamProvider.notifier).makeTeam(hero.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.text('Team ready')), backgroundColor: context.jf.success),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
      );
      await ref.read(dayTeamProvider.notifier).load();
    } finally {
      if (mounted) setState(() => _adding = null);
    }
  }

  Future<void> _breakUp() async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('Break up the team?')),
        content: Text(l10n.text('You will both be without a team, and no jobs will come until you make a new one.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.text('Cancel'))),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.text('Break up'))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _breaking = true);
    try {
      await ref.read(dayTeamProvider.notifier).breakUp();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _breaking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(dayTeamProvider);
    final view = state.view;

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.bg,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(l10n.text("Today's team"), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: view == null
          ? Center(child: CircularProgressIndicator(color: context.jf.brand))
          : RefreshIndicator(
              onRefresh: () => ref.read(dayTeamProvider.notifier).load(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  if (!view.teamEligible)
                    _Note(text: l10n.text('You work alone. Jobs come to you directly, without a team.'))
                  else if (!view.punchedIn)
                    _Note(text: l10n.text('Punch in first, then make your team for the day.'))
                  else if (view.hasTeam)
                    _TeamCard(view: view, breaking: _breaking, onBreakUp: view.isLead ? _breakUp : null)
                  else ...[
                    _Note(
                      text: l10n.text('Add your partner for today. Pick someone near you — jobs come only to heroes in a team.'),
                      warning: true,
                    ),
                    const SizedBox(height: 16),
                    BrutalSectionTitle(title: l10n.text('Heroes without a team')),
                    const SizedBox(height: 8),
                    if (view.candidates.isEmpty)
                      Text(
                        l10n.text('Nobody else is free yet. Pull down to check again, or call the office.'),
                        style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
                      )
                    else
                      ...view.candidates.map(
                        (hero) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _CandidateRow(
                            hero: hero,
                            busy: _adding == hero.id,
                            onAdd: _adding == null ? () => _add(hero) : null,
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.warning = false});

  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    return BrutalCard(
      color: warning ? context.jf.warningSoft : context.jf.surfaceAlt,
      child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.view, required this.breaking, this.onBreakUp});

  final DayTeamView view;
  final bool breaking;
  final VoidCallback? onBreakUp;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mate = view.teammate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BrutalCard(
          color: context.jf.successSoft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.groups, color: context.jf.textPrimary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      view.isLead ? l10n.text('You lead the team') : l10n.text('You are a partner'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '${view.isLead ? l10n.text('Partner') : l10n.text('Lead')}: ${mate?.displayName ?? '—'}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              if (mate != null)
                Text(
                  [mate.phone, _vehicleLabels[mate.vehicleType] ?? ''].where((part) => part.isNotEmpty).join(' · '),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
              const SizedBox(height: 10),
              Text(
                view.isLead
                    ? l10n.text('Jobs come to you. Your partner goes with you on every job you accept.')
                    : l10n.text('Jobs come to your lead. You will see every job they accept and go with them.'),
                style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
              ),
              if (!view.teamDispatchEnabled) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.text('Team jobs have not started yet — until the office turns them on, jobs still come to each of you.'),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
              ],
            ],
          ),
        ),
        if (onBreakUp != null) ...[
          const SizedBox(height: 16),
          BrutalButton(
            label: l10n.text('Break up the team'),
            icon: Icons.group_off_outlined,
            color: context.jf.surfaceAlt,
            foreground: context.jf.textPrimary,
            busy: breaking,
            onPressed: breaking ? null : onBreakUp,
          ),
        ],
      ],
    );
  }
}

class _CandidateRow extends StatelessWidget {
  const _CandidateRow({required this.hero, required this.busy, this.onAdd});

  final DayTeamHero hero;
  final bool busy;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = [
      _distance(hero.distanceMeters),
      _vehicleLabels[hero.vehicleType] ?? '',
    ].where((part) => part.isNotEmpty).join(' · ');
    return BrutalCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: context.jf.surfaceAlt,
            backgroundImage: hero.photoUrl != null ? NetworkImage(hero.photoUrl!) : null,
            child: hero.photoUrl == null ? Icon(Icons.person, color: context.jf.textSecondary) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hero.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                if (details.isNotEmpty)
                  Text(details, style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          BrutalButton(
            label: l10n.text('Add'),
            expand: false,
            height: 40,
            busy: busy,
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}
