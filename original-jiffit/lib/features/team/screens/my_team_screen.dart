import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/team_provider.dart';

/// Working as a team, in one place: the jobs you are on with others, the
/// requests to join one, and the team jobs you have finished.
///
/// Built from the neubrutalist kit so it reads like the rest of the app — hard
/// outlines, flat shadows, blocks rather than lines. Nothing on it is allowed
/// to spill sideways: the tab row and each team's list of people scroll
/// horizontally inside their own lanes, and every name and address is clipped
/// to its space instead of pushing the layout wider than the phone.
class MyTeamScreen extends ConsumerStatefulWidget {
  const MyTeamScreen({super.key});

  @override
  ConsumerState<MyTeamScreen> createState() => _MyTeamScreenState();
}

class _MyTeamScreenState extends ConsumerState<MyTeamScreen> {
  int _tab = 0; // 0 live, 1 requests, 2 history

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => ref.read(teamProvider.notifier).loadAll(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(teamProvider);
    final waiting = state.received.where((r) => r.status == 'PENDING').length;
    final tabs = [
      _TabSpec('Live Teams', state.activeBookings.length),
      _TabSpec('Join Requests', waiting),
      _TabSpec('History', state.pastBookings.length),
    ];

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.bg,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          context.l10n.text('My Team'),
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: Column(
        children: [
          // Scrolls sideways rather than squeezing. Three tabs with counts fit
          // an ordinary phone, but a large text setting or Hindi labels would
          // otherwise push the last one off the edge of the screen.
          SizedBox(
            height: 60,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _TabButton(
                spec: tabs[i],
                selected: _tab == i,
                onTap: () => setState(() => _tab = i),
              ),
            ),
          ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: BrutalCard(
                color: context.jf.dangerSoft,
                offset: Offset.zero,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                onTap: () => ref.read(teamProvider.notifier).loadAll(),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: context.jf.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.error!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: context.jf.danger),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.text('Retry'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.jf.danger,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              color: context.jf.brand,
              onRefresh: () => ref.read(teamProvider.notifier).loadAll(),
              child: IndexedStack(
                index: _tab,
                children: const [_LiveTeamsTab(), _RequestsTab(), _HistoryTab()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Tabs ──────────────────────────────────────────────────────────────────────

class _TabSpec {
  const _TabSpec(this.label, this.count);
  final String label;
  final int count;
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.spec, required this.selected, required this.onTap});
  final _TabSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final ink = selected ? Colors.white : c.textPrimary;
    return BrutalCard(
      onTap: onTap,
      color: selected ? c.brandFill : c.surface,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      offset: selected ? JfBrutal.shadow : const Offset(2, 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.text(spec.label),
            style: TextStyle(fontWeight: FontWeight.w800, color: ink),
          ),
          if (spec.count > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: selected ? Colors.white : c.brandFill,
                borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
                border: Border.all(color: c.outline, width: 1.5),
              ),
              child: Text(
                '${spec.count}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: selected ? c.brandFill : Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Live teams ────────────────────────────────────────────────────────────────

class _LiveTeamsTab extends ConsumerWidget {
  const _LiveTeamsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(teamProvider);
    final myHeroId = ref.watch(authProvider).hero?.id;
    if (state.isLoading && state.activeBookings.isEmpty) return const _Loading();
    if (state.activeBookings.isEmpty) {
      return const _EmptyState(
        icon: Icons.groups_outlined,
        title: 'No live team bookings',
        subtitle:
            'A booking that needs more than one hero appears here as soon as you accept it or join it.',
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: state.activeBookings.length,
      itemBuilder: (_, i) => _TeamBookingCard(
        booking: state.activeBookings[i],
        myHeroId: myHeroId,
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(teamProvider);
    final myHeroId = ref.watch(authProvider).hero?.id;
    if (state.isLoading && state.pastBookings.isEmpty) return const _Loading();
    if (state.pastBookings.isEmpty) {
      return const _EmptyState(
        icon: Icons.history,
        title: 'No team history',
        subtitle: 'Team bookings you finish stay here.',
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: state.pastBookings.length,
      itemBuilder: (_, i) => _TeamBookingCard(
        booking: state.pastBookings[i],
        myHeroId: myHeroId,
        completed: true,
      ),
    );
  }
}

class _TeamBookingCard extends StatelessWidget {
  const _TeamBookingCard({
    required this.booking,
    required this.myHeroId,
    this.completed = false,
  });

  final TeamBooking booking;
  final int? myHeroId;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final joined = booking.members.length + (booking.assignedHeroId != null ? 1 : 0);
    final needed = booking.requiredWorkerCount < joined ? joined : booking.requiredWorkerCount;
    final open = needed - joined;
    final iLead = myHeroId != null && booking.assignedHeroId == myHeroId;

    return BrutalCard(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  booking.bookingNo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              BrutalChip(
                dense: true,
                label: context.l10n.text(completed ? 'Completed' : _statusLabel(booking.status)),
                color: completed ? c.successSoft : c.brandSoft,
                foreground: completed ? c.success : c.brand,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _InfoLine(icon: Icons.person_outline, text: booking.customerName),
          _InfoLine(icon: Icons.place_outlined, text: booking.serviceAddress, maxLines: 2),
          _InfoLine(
            icon: Icons.schedule,
            text: _scheduleLabel(
              booking.scheduledDate,
              booking.scheduledFromTime,
              booking.scheduledToTime,
            ),
          ),
          const SizedBox(height: 12),
          _TeamProgress(joined: joined, needed: needed),
          const SizedBox(height: 10),
          _MemberStrip(booking: booking, myHeroId: myHeroId),
          const SizedBox(height: 12),
          Text(
            '₹${booking.payableTotal.toStringAsFixed(0)}',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: c.brand,
            ),
          ),
          if (completed) ...[
            const SizedBox(height: 6),
            Text(
              context.l10n.text(
                'Team bonuses on this job are shared equally. Your share is in Earnings.',
              ),
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
          ] else ...[
            const SizedBox(height: 12),
            if (iLead && open > 0)
              BrutalButton(
                height: 46,
                icon: Icons.group_add_outlined,
                label: open == 1
                    ? context.l10n.text('Add 1 more hero')
                    : '${context.l10n.text('Add team members')} ($open)',
                onPressed: () => context.push('/booking-detail/${booking.id}'),
              )
            else
              BrutalButton(
                height: 46,
                icon: Icons.open_in_new,
                label: context.l10n.text('Open booking'),
                color: c.surface,
                foreground: c.textPrimary,
                onPressed: () => context.push('/booking-detail/${booking.id}'),
              ),
          ],
        ],
      ),
    );
  }
}

/// "2 / 4 on the team" and a bar with one block per person the job needs.
///
/// Blocks rather than a percentage: a six-person job is six people, and a hero
/// counting who is still missing thinks in people, not in fractions.
class _TeamProgress extends StatelessWidget {
  const _TeamProgress({required this.joined, required this.needed});
  final int joined;
  final int needed;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final open = needed - joined;
    final summary = open > 0
        ? '$joined / $needed ${context.l10n.text('on the team')} · $open ${context.l10n.text('more needed')}'
        : '${context.l10n.text('Team complete')} · $joined / $needed';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          summary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: open > 0 ? c.warning : c.success,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < needed; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: i < joined ? c.brandFill : c.surfaceAlt,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: c.outline, width: 1.5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The people on a team booking, in one lane that scrolls sideways.
///
/// A six-person job wrapped onto three rows of chips and pushed everything
/// below it down the card; one row that scrolls keeps every card the same
/// shape however big the team is.
class _MemberStrip extends StatelessWidget {
  const _MemberStrip({required this.booking, required this.myHeroId});
  final TeamBooking booking;
  final int? myHeroId;

  @override
  Widget build(BuildContext context) {
    final people = <_PersonChip>[
      if (booking.assignedHeroId != null)
        _PersonChip(
          label: booking.assignedHeroId == myHeroId
              ? '${context.l10n.text('You')} · ${context.l10n.text('Lead')}'
              : context.l10n.text('Lead'),
          icon: Icons.star_rounded,
          highlight: booking.assignedHeroId == myHeroId,
        ),
      for (final member in booking.members)
        _PersonChip(
          label: member.hero.id == myHeroId
              ? context.l10n.text('You')
              : (member.hero.name ?? member.hero.phone),
          sublabel: member.hero.hubName,
          icon: Icons.person,
          highlight: member.hero.id == myHeroId,
        ),
    ];
    if (people.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: people.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => people[i],
      ),
    );
  }
}

class _PersonChip extends StatelessWidget {
  const _PersonChip({
    required this.label,
    required this.icon,
    this.sublabel,
    this.highlight = false,
  });
  final String label;
  final String? sublabel;
  final IconData icon;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final extra = sublabel?.trim() ?? '';
    final text = extra.isEmpty ? label : '$label · $extra';
    return Container(
      constraints: const BoxConstraints(maxWidth: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? c.brandSoft : c.surfaceAlt,
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        border: Border.all(color: c.outline, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: highlight ? c.brand : c.textPrimary),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Requests ──────────────────────────────────────────────────────────────────

class _RequestsTab extends ConsumerWidget {
  const _RequestsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(teamProvider);
    final waiting = state.received.where((r) => r.status == 'PENDING').toList();
    final answered = state.received.where((r) => r.status != 'PENDING').toList();
    final sent = state.sent;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        BrutalSectionTitle(
          title: context.l10n.text('Waiting for you'),
          subtitle: context.l10n.text(
            'Another hero asked you to join their booking. Accept to work it together.',
          ),
        ),
        const SizedBox(height: 10),
        if (waiting.isEmpty)
          const _InlineEmpty(label: 'No requests waiting')
        else
          ...waiting.map((r) => _ReceivedRequestCard(request: r, actionable: true)),
        const SizedBox(height: 24),
        // Sent invitations used to have no home on this screen at all: a hero
        // could ask three people and not see which of them had answered.
        BrutalSectionTitle(
          title: context.l10n.text('Requests you sent'),
          subtitle: context.l10n.text('Heroes you asked to join a booking you lead.'),
        ),
        const SizedBox(height: 10),
        if (sent.isEmpty)
          const _InlineEmpty(label: 'You have not asked anyone yet')
        else
          ...sent.map((r) => _SentRequestCard(request: r)),
        const SizedBox(height: 24),
        BrutalSectionTitle(
          title: context.l10n.text('Answered'),
          subtitle: context.l10n.text('Requests you accepted or turned down.'),
        ),
        const SizedBox(height: 10),
        if (answered.isEmpty)
          const _InlineEmpty(label: 'Nothing answered yet')
        else
          ...answered.map((r) => _ReceivedRequestCard(request: r)),
      ],
    );
  }
}

class _ReceivedRequestCard extends ConsumerStatefulWidget {
  const _ReceivedRequestCard({required this.request, this.actionable = false});
  final TeamRequest request;
  final bool actionable;

  @override
  ConsumerState<_ReceivedRequestCard> createState() => _ReceivedRequestCardState();
}

class _ReceivedRequestCardState extends ConsumerState<_ReceivedRequestCard> {
  bool _busy = false;

  Future<void> _answer({required bool accept}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(teamProvider.notifier);
    try {
      if (accept) {
        await notifier.approve(widget.request.id);
      } else {
        await notifier.reject(widget.request.id);
      }
      await notifier.loadAll();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final request = widget.request;
    final inviter = request.inviter;
    final hub = inviter?.hubName;
    final askedBy = inviter == null
        ? context.l10n.text('Join request')
        : '${context.l10n.text('Asked by')} ${inviter.name ?? inviter.phone}'
            '${hub != null ? ' · $hub' : ''}';

    return BrutalCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  request.preview.bookingNo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: c.textPrimary),
                ),
              ),
              const SizedBox(width: 8),
              _StatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: 8),
          _InfoLine(icon: Icons.person_outline, text: askedBy),
          _InfoLine(
            icon: Icons.home_repair_service_outlined,
            text: '${request.preview.serviceName} · ${request.preview.approximateArea}',
            maxLines: 2,
          ),
          _InfoLine(
            icon: Icons.schedule,
            text: _scheduleLabel(
              request.preview.scheduledDate,
              request.preview.scheduledFromTime,
              request.preview.scheduledToTime,
            ),
          ),
          const SizedBox(height: 10),
          if (widget.actionable)
            Row(
              children: [
                Expanded(
                  child: BrutalButton(
                    height: 44,
                    label: context.l10n.text('Reject'),
                    color: c.dangerSoft,
                    foreground: c.danger,
                    onPressed: _busy ? null : () => _answer(accept: false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: BrutalButton(
                    height: 44,
                    label: context.l10n.text('Accept'),
                    busy: _busy,
                    onPressed: _busy ? null : () => _answer(accept: true),
                  ),
                ),
              ],
            )
          else
            Text(
              _timeLabel(request.respondedAt ?? request.createdAt),
              style: TextStyle(fontSize: 11, color: c.textSecondary),
            ),
        ],
      ),
    );
  }
}

class _SentRequestCard extends StatelessWidget {
  const _SentRequestCard({required this.request});
  final TeamRequest request;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final invitee = request.invitee;
    final who = invitee == null ? context.l10n.text('Hero') : (invitee.name ?? invitee.phone);
    final pending = request.status == 'PENDING';
    return BrutalCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      offset: const Offset(2, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  who,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
              const SizedBox(width: 8),
              _StatusBadge(status: request.status),
            ],
          ),
          const SizedBox(height: 6),
          _InfoLine(icon: Icons.receipt_long_outlined, text: request.preview.bookingNo),
          Text(
            pending
                ? '${context.l10n.text('Answer by')} ${_timeLabel(request.expiresAt)}'
                : _timeLabel(request.respondedAt ?? request.createdAt),
            style: TextStyle(fontSize: 11, color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final (Color fill, Color ink, String label) = switch (status) {
      'ACCEPTED' => (c.successSoft, c.success, 'Accepted'),
      'REJECTED' => (c.dangerSoft, c.danger, 'Rejected'),
      'PENDING' => (c.warning.withValues(alpha: 0.18), c.warning, 'Waiting'),
      'EXPIRED' => (c.surfaceAlt, c.textSecondary, 'Expired'),
      'CANCELLED' => (c.surfaceAlt, c.textSecondary, 'Cancelled'),
      _ => (c.surfaceAlt, c.textSecondary, status),
    };
    return BrutalChip(dense: true, label: context.l10n.text(label), color: fill, foreground: ink);
  }
}

// ── Shared pieces ─────────────────────────────────────────────────────────────

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text, this.maxLines = 1});
  final IconData icon;
  final String text;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: c.textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text.trim().isEmpty ? '—' : text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    // A ListView even when empty, so pull-to-refresh still works here.
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      children: [
        BrutalCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(icon, size: 44, color: c.brand),
              const SizedBox(height: 12),
              Text(
                context.l10n.text(title),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: c.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.text(subtitle),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineEmpty extends StatelessWidget {
  const _InlineEmpty({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return BrutalCard(
      offset: Offset.zero,
      color: c.surfaceAlt,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Text(
        context.l10n.text(label),
        style: TextStyle(fontSize: 12, color: c.textSecondary),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      Center(child: CircularProgressIndicator(color: context.jf.brand));
}

// ── Formatting ────────────────────────────────────────────────────────────────

String _statusLabel(String status) => switch (status) {
      'ASSIGNED' => 'Assigned',
      'ACCEPTED' => 'Accepted',
      'ON_THE_WAY' => 'On the way',
      'ARRIVED' => 'Arrived',
      'IN_PROGRESS' => 'In progress',
      'COMPLETED' => 'Completed',
      _ => status,
    };

String _scheduleLabel(String? date, String? from, String? to) {
  final parsed = date == null ? null : DateTime.tryParse(date);
  final day = parsed == null ? '—' : DateFormat('dd MMM yyyy').format(parsed.toLocal());
  final window = [from, to].whereType<String>().where((t) => t.isNotEmpty).join('–');
  return window.isEmpty ? day : '$day · $window';
}

String _timeLabel(String? iso) {
  final parsed = iso == null ? null : DateTime.tryParse(iso);
  return parsed == null ? '' : DateFormat('dd MMM, hh:mm a').format(parsed.toLocal());
}
