import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../bookings/models/booking_model.dart';
import '../../bookings/providers/booking_provider.dart';
import '../providers/team_provider.dart';

/// Where a hero lands the moment they accept a job that takes more than one
/// person.
///
/// Not a tab and not a sheet: it is the step between accepting and setting
/// off. A lead who accepted a four-worker job and drove to the customer alone
/// had a job they could not start and nobody to call, and the invite sheet was
/// buried two taps inside the booking screen where it was easy to miss
/// entirely. So the app opens here instead, and the way onward is to ask
/// somebody.
///
/// The bar is one teammate, not the full crew — see minimumWorkersFor on the
/// server. Four people is what the job was planned for and what this screen
/// keeps showing; two is what it takes to begin. A lead standing at the door
/// with three of four should be working, not waiting on an invitation nobody
/// is going to answer.
class BuildTeamScreen extends ConsumerStatefulWidget {
  const BuildTeamScreen({super.key, required this.bookingId});

  final int bookingId;

  @override
  ConsumerState<BuildTeamScreen> createState() => _BuildTeamScreenState();
}

class _BuildTeamScreenState extends ConsumerState<BuildTeamScreen> {
  final TextEditingController _search = TextEditingController();
  BookingModel? _booking;
  bool _loading = true;
  bool _sending = false;
  int? _sendingTo;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final booking = await ref.read(bookingProvider.notifier).fetchBooking(widget.bookingId);
    // An empty query is not "no search" — it is "who should I ask?", which the
    // server answers with the heroes on shift now, nearest the customer first.
    try {
      await ref.read(teamProvider.notifier).search(widget.bookingId, '');
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _booking = booking;
      _loading = false;
    });
  }

  Future<void> _onQueryChanged(String value) async {
    final query = value.trim();
    if (query.isEmpty) {
      try {
        await ref.read(teamProvider.notifier).search(widget.bookingId, '');
      } catch (_) {}
      return;
    }
    if (query.length < 2) return;
    try {
      await ref.read(teamProvider.notifier).search(widget.bookingId, query);
    } catch (_) {}
  }

  Future<void> _invite(HeroPublic hero) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _sendingTo = hero.id;
    });
    try {
      await ref.read(teamProvider.notifier).sendRequest(widget.bookingId, hero.id);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Asked ${hero.name ?? hero.phone} to join.'),
          backgroundColor: context.jf.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _sendingTo = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final booking = _booking;
    final readiness = booking?.readiness ?? const BookingReadiness();
    final canGo = readiness.canStartWork;

    // Only the hero leading the job can ask anybody to join — the server
    // refuses it from a helper. The lock lets a helper reach this route, so
    // rather than showing them a search box that will only produce a refusal,
    // send them back to the booking they are waiting on.
    if (!_loading && booking != null && !booking.capabilities.canInviteTeam) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/booking-detail/${widget.bookingId}');
      });
      return Scaffold(
        backgroundColor: context.jf.bg,
        body: Center(child: CircularProgressIndicator(color: context.jf.brand)),
      );
    }

    return PopScope(
      // Back does not leave the job. Where it goes depends on why the hero is
      // here: sent straight from accepting, with nobody on the job yet, back
      // is refused and says why. Come here by hand to add a third to a job
      // that can already start, and back is simply the way to the booking.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || !mounted) return;
        if (canGo) {
          context.go('/booking-detail/${widget.bookingId}');
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.text('Add someone to your team first — this job needs more than one person.')),
            backgroundColor: Colors.orange,
          ),
        );
      },
      child: Scaffold(
        backgroundColor: context.jf.bg,
        appBar: AppBar(
          backgroundColor: context.jf.bg,
          foregroundColor: context.jf.textPrimary,
          elevation: 0,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          title: Text(
            l10n.text('Build your team'),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: context.jf.brand))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
                  children: [
                    _Progress(readiness: readiness, booking: booking),
                    const SizedBox(height: 16),
                    _PendingAndJoined(booking: booking),
                    const SizedBox(height: 16),
                    BrutalSectionTitle(title: l10n.text('Ask a hero to join')),
                    const SizedBox(height: 8),
                    Text(
                      l10n.text('Heroes on shift right now come first, nearest to the customer. You can also search by name.'),
                      style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      onChanged: _onQueryChanged,
                      decoration: InputDecoration(
                        hintText: l10n.text('Search hero by name'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _search.clear();
                                  unawaited(_onQueryChanged(''));
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close),
                              ),
                        filled: true,
                        fillColor: context.jf.surfaceAlt,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Suggestions(
                      sendingTo: _sendingTo,
                      searching: _search.text.trim().isNotEmpty,
                      onInvite: _invite,
                    ),
                  ],
                ),
              ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: BrutalButton(
            label: canGo
                ? l10n.text('Continue to the job')
                : l10n.text('Add someone to continue'),
            onPressed: canGo
                ? () => context.go('/booking-detail/${widget.bookingId}')
                : null,
          ),
        ),
      ),
    );
  }
}

/// How many are on the job against how many it was planned for, and — said
/// separately, because they are different numbers — how many more it takes to
/// be allowed to start.
class _Progress extends StatelessWidget {
  const _Progress({required this.readiness, required this.booking});

  final BookingReadiness readiness;
  final BookingModel? booking;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = readiness.activeParticipantCount;
    final needed = readiness.requiredWorkers;
    final short = readiness.stillNeeded;

    return BrutalCard(
      color: short == 0 ? context.jf.successSoft : context.jf.warningSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                short == 0 ? Icons.groups : Icons.group_add_outlined,
                color: context.jf.textPrimary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$on ${l10n.text('of')} $needed ${l10n.text('on this job')}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            short == 0
                ? l10n.text('You can start. Anyone else you ask can still join on the way.')
                : (short == 1
                      ? l10n.text('Ask one hero to join and you can set off. You do not have to fill every place.')
                      : '${l10n.text('Ask')} $short ${l10n.text('more heroes to join before you set off.')}'),
            style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
          ),
          if (booking != null) ...[
            const SizedBox(height: 10),
            Text(
              '${booking!.bookingNo} · ${booking!.serviceAddress}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Who has joined, and who has been asked and not answered. An invitation sent
/// is not a person on the job, and the screen says so rather than letting the
/// count look filled.
class _PendingAndJoined extends StatelessWidget {
  const _PendingAndJoined({required this.booking});

  final BookingModel? booking;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final members = booking?.teamMembers.where((m) => m.status == 'ACTIVE').toList() ?? const [];
    final pending = booking?.readiness.pendingInviteCount ?? 0;

    if (members.isEmpty && pending == 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (members.isNotEmpty) ...[
          BrutalSectionTitle(title: l10n.text('On the job with you')),
          const SizedBox(height: 8),
          ...members.map(
            (m) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: BrutalCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: context.jf.success, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        (m.hero['name'] as String?) ?? (m.hero['phone'] as String?) ?? '—',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (pending > 0)
          BrutalCard(
            color: context.jf.surfaceAlt,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(Icons.hourglass_top_outlined, color: context.jf.textSecondary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$pending ${l10n.text('asked, waiting for an answer. They do not count until they accept.')}',
                    style: TextStyle(fontSize: 12.5, color: context.jf.textSecondary),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Suggestions extends ConsumerWidget {
  const _Suggestions({required this.sendingTo, required this.searching, required this.onInvite});

  final int? sendingTo;
  final bool searching;
  final Future<void> Function(HeroPublic) onInvite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final results = ref.watch(teamProvider).searchResults;
    // The server counted exactly which wall each Hero hit. Prefer that over
    // the general sentence below, which has to guess at all of them at once.
    final notice = ref.watch(teamProvider).searchNotice;

    if (results.isEmpty) {
      return BrutalCard(
        color: context.jf.surfaceAlt,
        child: Column(
          children: [
            Icon(
              searching ? Icons.person_search_outlined : Icons.groups_outlined,
              size: 34,
              color: context.jf.textSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              l10n.text(
                searching
                    // A notice means the name did match somebody — they were
                    // then ruled out. Saying "no matching heroes" there sends
                    // the hero back to the keyboard to retype a name that was
                    // never the problem.
                    ? (notice != null
                        ? 'Nobody by that name can join right now'
                        : 'No matching heroes found')
                    : 'No hero is free for this booking right now',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              // Show the server's count whenever it sent one. It used to be
              // withheld while searching, which is exactly when it is worth
              // most: a hero standing at a customer's door, typing a partner's
              // name, got "Try another name" while the real answer — off
              // shift, no skill for this service, already on another job —
              // had already arrived and was thrown away.
              notice != null
                  ? l10n.text(notice)
                  : l10n.text(
                      searching
                          ? 'Try another name. Heroes already invited or already on this booking are hidden.'
                          : 'Everyone qualified is already on a job, off shift or already asked. Call the office if you need somebody now.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      children: results
          .map(
            (hero) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BrutalCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: context.jf.brand.withValues(alpha: 0.12),
                      backgroundImage: hero.profilePhotoUrl != null
                          ? NetworkImage(hero.profilePhotoUrl!)
                          : null,
                      child: hero.profilePhotoUrl == null
                          ? Text(
                              (hero.name ?? hero.phone).substring(0, 1).toUpperCase(),
                              style: TextStyle(
                                color: context.jf.brand,
                                fontWeight: FontWeight.w800,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hero.teamPartnerName == null
                                ? hero.name ?? hero.phone
                                // A team comes as two: its lead and their partner.
                                : '${hero.name ?? hero.phone} + ${hero.teamPartnerName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          _HeroAvailabilityLine(hero: hero),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    BrutalButton(
                      label: l10n.text('Ask'),
                      expand: false,
                      height: 40,
                      busy: sendingTo == hero.id,
                      onPressed: sendingTo != null ? null : () => onInvite(hero),
                    ),
                  ],
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

/// "Working now · 1.2 km" under a suggested hero: the two things the list is
/// ordered by, so the hero can see why one name sits above another.
class _HeroAvailabilityLine extends StatelessWidget {
  const _HeroAvailabilityLine({required this.hero});
  final HeroPublic hero;

  @override
  Widget build(BuildContext context) {
    final meters = hero.distanceMeters;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        BrutalChip(
          dense: true,
          // "Working now" read as a recommendation on a list that is meant to
          // be people who can come — and it means on shift, not on a job.
          // Everyone here is free of a job now (the server drops anyone who
          // has one), so the useful thing to say is whether they are on shift.
          label: context.l10n.text(hero.onShiftNow ? 'On shift · free' : 'Off shift'),
          color: hero.onShiftNow ? context.jf.successSoft : context.jf.surfaceAlt,
          foreground: hero.onShiftNow ? context.jf.success : context.jf.textSecondary,
        ),
        if (meters != null)
          BrutalChip(
            dense: true,
            icon: Icons.near_me_outlined,
            label: meters < 1000
                ? '${meters.round()} m'
                : '${(meters / 1000).toStringAsFixed(1)} km',
          ),
      ],
    );
  }
}
