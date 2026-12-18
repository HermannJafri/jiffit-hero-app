import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/api_error.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/booking_model.dart';
import '../models/booking_offer_model.dart';
import '../providers/booking_provider.dart';
import '../../../core/app_language.dart';
import '../../../shared/widgets/date_range_pill.dart';
import '../../../core/widgets/brutal.dart';
import '../../earnings/widgets/earnings_overview.dart' show formatRupees;
import '../../attendance/providers/attendance_provider.dart';

class MyBookingsScreen extends ConsumerStatefulWidget {
  final int defaultTab;
  final bool showCompletion;

  const MyBookingsScreen({
    super.key,
    this.defaultTab = 0,
    this.showCompletion = false,
  });

  @override
  ConsumerState<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends ConsumerState<MyBookingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  /// Which days the finished tabs are showing, or null for the newest rows
  /// across all of them — "Any date", as the customer app puts it. Opens on
  /// this month, so the Completed tab's totals are there without picking.
  DateTimeRange? _historyRange = _thisMonth();

  static DateTimeRange _thisMonth() {
    final now = DateTime.now();
    return DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month + 1, 0),
    );
  }

  void _setHistoryRange(DateTimeRange? range) {
    setState(() => _historyRange = range);
    ref.read(bookingProvider.notifier).loadHistory(
          from: range?.start,
          to: range?.end,
        );
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: widget.defaultTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(bookingProvider.notifier).loadMyBookings();
      ref.read(bookingProvider.notifier).loadActiveOffers();
      ref.read(bookingProvider.notifier).loadHistory(
            from: _historyRange?.start,
            to: _historyRange?.end,
          );
      ref.read(attendanceProvider.notifier).loadToday();
      if (widget.showCompletion) _showCompletionBanner();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showCompletionBanner() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Text('🎉', style: TextStyle(fontSize: 18)),
            SizedBox(width: 10),
            Expanded(
              child: Text(context.l10n.text('Task Completed! Great work!'),
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
          ],
        ),
        backgroundColor: context.jf.success,
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(bookingProvider);
    final attendance = ref.watch(attendanceProvider);
    // The server gives a hero no new booking before today's punch-in; this
    // says why the lists are short instead of leaving them looking broken.
    final punchedIn = attendance.isLoading ||
        (attendance.markedToday && attendance.checkedOutAt == null);

    final active = state.bookings
        .where((b) =>
            ['ASSIGNED', 'ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS']
                .contains(b.status))
        .toList();
    // Finished work comes from the history endpoint, which reads both this
    // system's bookings and the subscription visits carried over from the old
    // one. Deriving it from `state.bookings` showed a hero with thousands of
    // completed rounds two empty tabs.
    final completed =
        state.history.where((b) => b.status == 'COMPLETED').toList();
    // FAILED is the old system's word for a visit that could not be done —
    // customer away, gate locked. It belongs with cancelled, not lost.
    final cancelled = state.history
        .where((b) => b.status == 'CANCELLED' || b.status == 'FAILED')
        .toList();

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        title: Text(context.l10n.text('My Bookings'), style: TextStyle(fontWeight: FontWeight.bold)),
        bottom: TabBar(
          controller: _tabController,
          labelColor: context.jf.brand,
          unselectedLabelColor: context.jf.textSecondary,
          indicatorColor: context.jf.brand,
          tabs: [
            Tab(
              text:
                  '${context.l10n.text('Active')} '
                  '(${active.length + state.activeOffers.length})',
            ),
            Tab(
              text:
                  '${context.l10n.text('Completed')} (${completed.length})',
            ),
            Tab(
              text:
                  '${context.l10n.text('Cancelled')} (${cancelled.length})',
            ),
          ],
        ),
      ),
      body: state.isLoading
          ? Center(child: CircularProgressIndicator(color: context.jf.brand))
          : Column(
              children: [
                if (!punchedIn) const _PunchInFirstBanner(),
                Expanded(
                  child: TabBarView(
              controller: _tabController,
              children: [
                Column(
                  children: [
                    if (state.activeOffers.isNotEmpty) _OffersInbox(offers: state.activeOffers),
                    Expanded(child: _BookingListView(bookings: active, showActions: true)),
                  ],
                ),
                _BookingListView(
                  bookings: completed,
                  isHistory: true,
                  showEarnings: true,
                  range: _historyRange,
                  onRangeChanged: _setHistoryRange,
                ),
                _BookingListView(
                  bookings: cancelled,
                  isHistory: true,
                  range: _historyRange,
                  onRangeChanged: _setHistoryRange,
                ),
              ],
            ),
                ),
              ],
            ),
      bottomNavigationBar: const AppBottomNav(current: AppTab.bookings),
    );
  }
}

/// Shown until today's punch-in: bookings reach a hero only after it.
class _PunchInFirstBanner extends StatelessWidget {
  const _PunchInFirstBanner();

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final l10n = context.l10n;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.warningSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.outline, width: JfBrutal.border),
      ),
      child: Row(
        children: [
          Icon(Icons.fingerprint, color: c.warning, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.text('Punch in to get bookings'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.text('New bookings reach you only after today\'s punch-in. A job already under way stays here.'),
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => context.go('/home'),
            child: Text(
              l10n.text('Punch in'),
              style: TextStyle(color: c.brand, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _OffersInbox extends ConsumerWidget {
  const _OffersInbox({required this.offers});
  final List<BookingOfferModel> offers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      color: context.jf.warningSoft,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.text('Actionable Offers'), style: TextStyle(fontWeight: FontWeight.w800, color: context.jf.warning)),
          const SizedBox(height: 8),
          ...offers.map((offer) => Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active, color: Color(0xFFF97316)),
              title: Text(offer.service, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text([
                DateFormat('dd MMM, hh:mm a').format(offer.scheduledStartAt),
                // A broadcast offer carries no route estimate, and "0 min"
                // would read as a promise that the hero is already there.
                if (offer.etaSeconds > 0) '${(offer.etaSeconds / 60).ceil()} min',
                offer.role,
              ].join(' · ')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                if (ref.read(bookingProvider.notifier).setIncomingAlert(offer.toAlertMap())) {
                  context.go('/booking-alert');
                }
              },
            ),
          )),
        ],
      ),
    );
  }
}

class _BookingListView extends ConsumerWidget {
  const _BookingListView({
    required this.bookings,
    this.showActions = false,
    this.isHistory = false,
    this.range,
    this.onRangeChanged,
    this.showEarnings = false,
  });
  final List<BookingModel> bookings;

  /// The Completed tab: with dates picked, a total of what those jobs earned.
  final bool showEarnings;
  final bool showActions;

  /// Finished work: pulls to refresh from the history endpoint rather than the
  /// assignments one, which knows nothing about it.
  final bool isHistory;

  /// The days being shown, or null for the newest rows across all of them.
  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?>? onRangeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = bookings.isEmpty
        ? isHistory && range != null
            ? _EmptyInRange(onClear: () => onRangeChanged?.call(null))
            : Center(
            child: Text(context.l10n.text('No bookings'),
                style: TextStyle(color: Color(0xFF888888))))
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: bookings.length,
            itemBuilder: (_, i) =>
                _BookingCard(booking: bookings[i], showActions: showActions, index: i),
          );

    final body = RefreshIndicator(
      color: context.jf.brand,
      onRefresh: () => isHistory
          ? ref.read(bookingProvider.notifier).loadHistory(
                from: range?.start,
                to: range?.end,
              )
          : ref.read(bookingProvider.notifier).loadMyBookings(),
      child: list,
    );

    if (!isHistory) return body;

    // The list is capped at the hundred newest rows, so without a month there
    // is no way to reach August from September — the same problem the customer
    // app solves with its own date filter.
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: DateRangePill(
            range: range,
            onChanged: (r) => onRangeChanged?.call(r),
          ),
        ),
        if (showEarnings && range != null && bookings.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _RangeEarningsCard(bookings: bookings, range: range!),
          ),
        Expanded(child: body),
      ],
    );
  }
}

/// What the completed jobs in the chosen days earned, added up from the same
/// per-job figures the cards show: the wallet credits for each job. Only with
/// dates picked — without them the list is the newest hundred rows, and a
/// total of those would not be the total of anything.
class _RangeEarningsCard extends ConsumerWidget {
  const _RangeEarningsCard({required this.bookings, required this.range});

  final List<BookingModel> bookings;
  final DateTimeRange range;

  /// The server's cap on one date range (WORK_HISTORY_RANGE_LIMIT).
  static const _rangeCap = 2000;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.jf;
    final total = bookings.fold<double>(0, (sum, b) => sum + b.heroEarning);
    // What the jobs themselves were worth — each one's bill, as its card
    // shows — beside what the hero earned from them.
    final workTotal = bookings.fold<double>(0, (sum, b) => sum + b.payableTotal);
    final capped = ref.watch(bookingProvider).history.length >= _rangeCap;
    final onSalary = ref.watch(authProvider).hero?.earningsType != 'COMMISSION';
    final fmt = DateFormat('d MMM');
    final days = DateUtils.isSameDay(range.start, range.end)
        ? fmt.format(range.start)
        : '${fmt.format(range.start)} – ${fmt.format(range.end)}';

    return BrutalCard(
      color: c.brandFill,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.text('Earned in these dates'),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              BrutalChip(label: days, color: c.highlight, dense: true),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupees(total, paise: true),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
          ),
          Text(
            context.l10n.t(
              'orders_completed',
              params: {'count': '${bookings.length}'},
            ),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.text('Total work done'),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                formatRupees(workTotal, paise: true),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 2, color: Colors.white24),
          const SizedBox(height: 8),
          // A salaried hero's pay is by the month, not by the job, so it is
          // not in this figure — say so rather than let it read as the pay.
          Text(
            context.l10n.text(onSalary
                ? 'Incentives and bonuses from these jobs. Your salary is on the Earnings screen.'
                : 'Commission, incentives and bonuses from these jobs.'),
            style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          if (capped) ...[
            const SizedBox(height: 4),
            Text(
              context.l10n.text('Only the newest 2,000 jobs are counted. Pick fewer days for the full total.'),
              style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

/// Nothing finished in the chosen days. Different from an empty tab: the way
/// out is to widen the dates, not to wait for work.
class _EmptyInRange extends StatelessWidget {
  const _EmptyInRange({required this.onClear});

  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_busy_rounded, size: 44, color: context.jf.textSecondary),
          const SizedBox(height: 12),
          Text(
            context.l10n.text('Nothing in these dates.'),
            style: TextStyle(color: context.jf.textSecondary),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onClear,
            child: Text(context.l10n.text('Clear date filter')),
          ),
        ],
      ),
    );
  }
}

class _BookingCard extends StatefulWidget {
  const _BookingCard({required this.booking, this.showActions = false, this.index = 0});
  final BookingModel booking;
  final bool showActions;
  final int index;

  @override
  State<_BookingCard> createState() => _BookingCardState();
}

class _BookingCardState extends State<_BookingCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 320));
    _fade = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _slide = Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    final delay = Duration(milliseconds: widget.index * 70);
    Future.delayed(delay, () { if (mounted) _ctrl.forward(); });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  BookingModel get booking => widget.booking;
  bool get showActions => widget.showActions;

  Color get _statusColor {
    switch (booking.status) {
      case 'ASSIGNED':    return Colors.blue;
      case 'ACCEPTED':    return Colors.cyan;
      case 'ON_THE_WAY':  return Colors.indigo;
      case 'ARRIVED':     return Colors.purple;
      case 'IN_PROGRESS': return Colors.orange;
      case 'COMPLETED':   return Colors.green;
      default:            return Colors.grey;
    }
  }

  String get _statusLabel {
    switch (booking.status) {
      case 'ASSIGNED':    return 'New — Tap to Accept';
      case 'ACCEPTED':    return 'Accepted';
      case 'ON_THE_WAY':  return 'On The Way';
      case 'ARRIVED':     return 'At Customer';
      case 'IN_PROGRESS': return 'In Progress';
      case 'COMPLETED':   return 'Completed ✓';
      case 'CANCELLED':   return 'Cancelled';
      // The old system's outcome for a visit that could not be done — nobody
      // home, gate locked. Saying so beats showing the hero the raw word.
      case 'FAILED':      return 'Not done';
      default:            return booking.status;
    }
  }

  @override
  Widget build(BuildContext context) {
    String dateLabel = '—';
    if (booking.scheduledDate != null) {
      try {
        dateLabel =
            DateFormat('dd MMM yyyy').format(DateTime.parse(booking.scheduledDate!));
      } catch (_) {}
    }

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: GestureDetector(
      // A subscription visit's id belongs to the visits table, not to
      // bookings, so there is no detail screen to open — opening one by id
      // would show a stranger's job. What the visit itself holds is worth
      // seeing though, so it gets a sheet of its own.
      onTap: booking.isSubscriptionVisit
          ? () => _showVisitSheet(context, booking)
          : () => context.push('/booking-detail/${booking.id}'),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.jf.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: booking.status == 'COMPLETED'
                ? Colors.green.withValues(alpha: 0.3)
                : context.jf.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(booking.bookingNo,
                    style:
                        const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                // Status only. The map used to sit here too, but the card's own
                // action already opens it - and opens it in arrival mode, which
                // is the one a hero on the way actually needs.
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(context.l10n.text(_statusLabel),
                      style: TextStyle(
                          color: _statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _InfoRow(Icons.person_outline, booking.customerName),
            _InfoRow(Icons.build_circle_outlined, booking.serviceLabel),
            _InfoRow(Icons.location_on_outlined, booking.serviceAddress),
            // A subscription visit has no time slot, so the placeholder dash
            // would trail every row in the history for no reason.
            _InfoRow(
              Icons.calendar_today_outlined,
              booking.timeSlotLabel == '—'
                  ? dateLabel
                  : '$dateLabel  ${booking.timeSlotLabel}',
            ),
            // A subscription visit costs nothing at the door — the customer
            // paid for the package up front — so "₹0 · PAID" would read as a
            // job done for free rather than one already paid for.
            _InfoRow(
              booking.isSubscriptionVisit
                  ? Icons.card_membership_outlined
                  : Icons.currency_rupee,
              // The hero's own share, not the customer's price: a visit costs
              // the customer nothing at the door, and what they paid for the
              // package was never this hero's number.
              booking.isSubscriptionVisit
                  ? (booking.heroEarning > 0
                      ? '${context.l10n.text('Subscription visit')}  ·  ₹${booking.heroEarning.toStringAsFixed(0)} ${context.l10n.text('earned')}'
                      : context.l10n.text('Subscription visit'))
                  // Once done, what the job paid this hero sits beside the price.
                  : booking.status == 'COMPLETED' && booking.heroEarning > 0
                      ? '₹${booking.payableTotal.toStringAsFixed(0)}  ·  ${booking.paymentStatus}  ·  ${formatRupees(booking.heroEarning, paise: true)} ${context.l10n.text('earned')}'
                      : '₹${booking.payableTotal.toStringAsFixed(0)}  ·  ${booking.paymentStatus}',
            ),

            if (showActions && booking.status != 'COMPLETED') ...[
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _ActionRow(booking: booking),
            ],
          ],
        ),
      ),
        ),
      ),
    );
  }
}

class _ActionRow extends ConsumerStatefulWidget {
  const _ActionRow({required this.booking});
  final BookingModel booking;

  @override
  ConsumerState<_ActionRow> createState() => _ActionRowState();
}

class _ActionRowState extends ConsumerState<_ActionRow> {
  bool _busy = false;

  // Mark on the way, then open the navigation map (arrival is GPS-gated there)
  Future<void> _goOnTheWay() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(bookingProvider.notifier).markOnTheWay(widget.booking.id);
      if (!mounted) return;
      _openNavigation();
    } catch (e) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      // A job that still needs another pair of hands is not something the
      // hero can fix from this button. Say what is missing and take them to
      // the booking, where they can ask someone to join.
      if (apiErrorCode(e) == 'BOOKING_TEAM_INCOMPLETE') {
        messenger.showSnackBar(
          SnackBar(
            content: Text(apiErrorMessage(e)),
            backgroundColor: Colors.orange.shade800,
          ),
        );
        context.push('/booking-detail/${widget.booking.id}');
        return;
      }
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openNavigation() {
    final fresh = ref.read(bookingProvider).bookings.firstWhere(
          (b) => b.id == widget.booking.id,
          orElse: () => widget.booking,
        );
    context.push('/booking-map', extra: {'booking': fresh, 'arrivalMode': true});
  }

  Future<void> _run(Future<void> Function() action, String successMsg) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMsg), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifier = ref.read(bookingProvider.notifier);
    final id = widget.booking.id;

    switch (widget.booking.status) {
      case 'ASSIGNED':
        // If hero already has an active job, show queued badge — no Accept/Decline
        final hasActiveJob = ref.read(bookingProvider).bookings.any((b) =>
            ['ACCEPTED', 'ON_THE_WAY', 'ARRIVED', 'IN_PROGRESS'].contains(b.status));
        if (hasActiveJob) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule, color: Colors.orange, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(context.l10n.text('Queued — complete your current job first'),
                    style: TextStyle(
                        color: Colors.orange,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        }
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(
                          () => notifier.declineBooking(id,
                              reason: 'Hero declined'),
                          'Booking declined',
                        ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  foregroundColor: Colors.red,
                ),
                child: Text(context.l10n.text('Decline')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() => notifier.acceptBooking(id), 'Booking accepted'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: context.jf.brandFill, foregroundColor: Colors.white),
                child: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text(context.l10n.text('Accept')),
              ),
            ),
          ],
        );
      case 'ACCEPTED':
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : _goOnTheWay,
            icon: const Icon(Icons.directions_car, size: 18),
            label: Text(context.l10n.text('On The Way')),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo, foregroundColor: Colors.white),
          ),
        );
      case 'ON_THE_WAY':
        // Arrival is GPS-gated on the navigation map — no direct button here
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _openNavigation,
            icon: const Icon(Icons.navigation, size: 18),
            label: Text(context.l10n.text('Open Navigation')),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple, foregroundColor: Colors.white),
          ),
        );
      case 'ARRIVED':
        // Start work happens on the detail screen where the before photo is required
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => context.push('/booking-detail/$id'),
            icon: const Icon(Icons.play_arrow, size: 18),
            label: Text(context.l10n.text('Start Work')),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
          ),
        );
      case 'IN_PROGRESS':
        // The lead, or their partner standing in while the lead's phone is off.
        if (!widget.booking.capabilities.canCompleteBooking) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(context.l10n.text('Only the assigned hero can complete this booking'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.textSecondary, fontSize: 12),
            ),
          );
        }
        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => context.push('/complete-task/$id'),
            icon: const Icon(Icons.build_circle, size: 18),
            label: Text(context.l10n.text('Continue Task')),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange, foregroundColor: Colors.white),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 15, color: context.jf.textSecondary),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF555555)))),
        ],
      ),
    );
  }
}

/// What a finished subscription visit records.
///
/// Read-only by nature: the round happened, often years ago in the old system,
/// and there is nothing on it left to act on. It exists so a hero opening a row
/// in Completed or Cancelled is shown something rather than nothing.
void _showVisitSheet(BuildContext context, BookingModel visit) {
  final l10n = context.l10n;
  String dateLabel = '—';
  if (visit.scheduledDate != null) {
    try {
      dateLabel = DateFormat('dd MMM yyyy').format(DateTime.parse(visit.scheduledDate!));
    } catch (_) {}
  }

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.jf.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: ctx.jf.divider,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(
              l10n.text('Subscription visit'),
              style: TextStyle(fontSize: 13, color: ctx.jf.textSecondary, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              visit.bookingNo,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ctx.jf.textPrimary),
            ),
            const SizedBox(height: 16),
            _InfoRow(Icons.person_outline, visit.customerName),
            if (visit.customerPhone.isNotEmpty)
              _InfoRow(Icons.phone_outlined, visit.customerPhone),
            // The service row above now names the work itself rather than its
            // category, so the line item beneath it would only say the same
            // thing twice.
            _InfoRow(Icons.build_circle_outlined, visit.serviceLabel),
            _InfoRow(Icons.location_on_outlined, visit.serviceAddress),
            _InfoRow(Icons.calendar_today_outlined, dateLabel),
            if (visit.heroEarning > 0)
              _InfoRow(
                Icons.currency_rupee,
                '₹${visit.heroEarning.toStringAsFixed(0)} ${l10n.text('earned')}',
              ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: ctx.jf.textSecondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.text('This is a completed record from your subscription rounds. Nothing here can be changed.'),
                    style: TextStyle(fontSize: 12, color: ctx.jf.textSecondary, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
