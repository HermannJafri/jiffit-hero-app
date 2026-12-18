import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/app_language.dart';
import '../../../core/hero_location_service.dart';
import '../../../core/socket_service.dart';
import '../../../core/theme.dart';
import '../../../core/time_window.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../shared/widgets/jiffit_button.dart';
import '../../auth/providers/auth_provider.dart';
import '../../attendance/providers/attendance_provider.dart';
import '../../attendance/widgets/mark_attendance_sheet.dart';
import '../../app_settings/app_settings_provider.dart';
import '../../incentives/providers/incentive_provider.dart';
import '../../bookings/providers/booking_provider.dart';
import '../../bookings/providers/job_lock.dart';
import '../../bookings/models/booking_model.dart';
import '../providers/work_schedule_provider.dart';
import '../widgets/punch_design.dart';
import '../../../shared/widgets/jf_wordmark.dart';
import '../../break/widgets/running_break_banner.dart';
import '../../team/providers/day_team_provider.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _radarController;
  late AnimationController _dotController;
  late List<_DotData> _dots;
  Timer? _shiftEndTimer;

  /// The shift end the punch-out reminder was shown for, so it shows once.
  DateTime? _punchOutRemindedFor;

  @override
  void initState() {
    super.initState();
    _shiftEndTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _remindPunchOutAtShiftEnd(),
    );
    socketService.on('hero:force_checkout', _handleForceCheckout);
    // Ping sweep — 4 s per cycle
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    // Dot blink clock — 3 s per cycle, dots each have a phase offset
    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();

    // Pre-generate 8 dots at stable random positions so they don't jump each frame
    final rand = Random(77);
    _dots = List.generate(
      8,
      (i) => _DotData(
        angle: rand.nextDouble() * 2 * pi,
        radiusFraction: 0.30 + rand.nextDouble() * 0.62,
        phase: rand.nextDouble(),
      ),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(attendanceProvider.notifier).loadToday();
      ref.read(heroIncentiveProvider.notifier).load();
      ref.read(heroWorkScheduleProvider.notifier).load();
      _requestAllPermissions();
    });
  }

  // Ask for all permissions the hero needs — once after login
  Future<void> _requestAllPermissions() async {
    // 1. Notifications (Android 13+) — needed for FCM booking alerts
    if (!await Permission.notification.isGranted) {
      await Permission.notification.request();
    }
    // 2. Location — needed for hub check-in + on-the-way tracking
    if (!await Permission.locationWhenInUse.isGranted) {
      await Permission.locationWhenInUse.request();
    }
    // 3. Camera — needed for attendance selfie + before/after photos
    if (!await Permission.camera.isGranted) {
      await Permission.camera.request();
    }
  }

  @override
  void dispose() {
    socketService.off('hero:force_checkout');
    _radarController.dispose();
    _dotController.dispose();
    _shiftEndTimer?.cancel();
    super.dispose();
  }

  void _handleForceCheckout(dynamic data) {
    final payload = data is Map ? data : <String, dynamic>{};
    // The server never punches a hero out; it marks a day whose punch-out
    // never came.
    final missed = payload['type']?.toString() == 'PUNCH_OUT_MISSED';
    final earlyApproved = payload['type']?.toString() == 'EARLY_PUNCH_OUT_APPROVED';
    ref.read(attendanceProvider.notifier).localCheckout(punchOutMissed: missed);
    if (!mounted) return;
    final reason = missed
        ? context.l10n.text('You did not punch out today, so it counts as a half day. If this was a mistake, speak to your admin.')
        : earlyApproved
        ? context.l10n.text('Your early punch-out was approved. You are punched out and today counts as a half day.')
        : payload['reason']?.toString() ??
            'You have been logged out. Please contact your manager if you have any questions.';
    final isShiftEnd = reason.toLowerCase().contains('shift');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.text(missed
            ? 'Punch-out missed'
            : earlyApproved
            ? 'Early punch-out approved'
            : isShiftEnd
                ? 'Shift ended'
                : 'Logged out by manager')),
        content: Text(reason),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(context.l10n.text('OK')),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    await ref.read(authProvider.notifier).logout();
    if (mounted) context.go('/welcome');
  }

  // Heroes punch out themselves — the app never does it for them. Once the
  // shift is over and no job is running, remind them once; if the punch-out
  // still does not come, the server marks the day a missed punch-out (a half
  // day at most) a couple of hours later.
  Future<void> _remindPunchOutAtShiftEnd() async {
    if (!mounted) return;
    final attendance = ref.read(attendanceProvider);
    if (!attendance.isOnline) return;

    final schedule = ref.read(heroWorkScheduleProvider).schedule;
    if (schedule == null) return;

    // Anchor on the actual check-in time so overnight heroes who reopen
    // the app in the evening see the PREVIOUS shift's end (e.g. 07:00 AM
    // this morning) rather than the NEXT shift's end (07:00 AM tomorrow).
    final anchor = attendance.checkedInAt ?? DateTime.now();
    final shiftEnd = _shiftEndTime(schedule, anchor);
    if (DateTime.now().isBefore(shiftEnd)) return;
    if (_punchOutRemindedFor == shiftEnd) return;

    final stillWorking = await ref
        .read(bookingProvider.notifier)
        .hasActiveJob();
    if (stillWorking || !mounted) return;

    _punchOutRemindedFor = shiftEnd;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(context.l10n.text('Your shift has ended. Punch out now — without it, today counts as a half day.')),
      ),
    );
  }

  // Resolves the shift's actual end DateTime anchored on [anchor] (the hero's
  // check-in time). Using the check-in time rather than `now` means an
  // overnight hero who reopens the app at 7 PM correctly sees their end at
  // 07:00 AM THIS morning, not 07:00 AM tomorrow.
  DateTime _shiftEndTime(HeroWorkSchedule schedule, DateTime anchor) {
    final start = todayAt(schedule.shiftStart, anchor);
    var end = todayAt(schedule.shiftEnd, anchor);
    if (end.isBefore(start)) {
      end = end.add(const Duration(days: 1));
    }
    // If anchor is before shift start, the shift started the previous day
    if (anchor.isBefore(start)) {
      end = end.subtract(const Duration(days: 1));
    }
    return end;
  }

  // "Go Online" is locked to the hero's shift window and not blocked on
  // weekly off days only if a manager has approved an off-day work request.
  Future<void> _handleStartDay(BuildContext context, HeroWorkSchedule? schedule) async {
    // Attendance is one row per day. Once today's is closed — by the hero's
    // punch-out, or marked missed by the server — the server will refuse a second
    // check-in, so offering the sheet only produces "you have already marked
    // attendance today" with no way forward. Say that here instead, and leave
    // the rest of the app open.
    if (ref.read(attendanceProvider).markedToday) {
      // Punched out earlier today with the shift still running: the office
      // can let the hero punch in again, on a request with a reason.
      final today = ref.read(attendanceProvider);
      if (today.checkedOutAt != null && !today.punchOutMissed) {
        await ref.read(attendanceProvider.notifier).refreshRequests();
        if (!context.mounted) return;
        final latest = ref.read(attendanceProvider);
        final endsAt = latest.shiftEndsAt;
        if (endsAt != null && DateTime.now().isBefore(endsAt)) {
          if (latest.againStatus == 'APPROVED') {
            showMarkAttendanceSheet(context);
          } else {
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: Colors.transparent,
              builder: (sheetContext) => _AttendanceRequestSheet(
                kind: 'PUNCH_IN_AGAIN',
                shiftEndsAt: endsAt,
                onPunchInAgain: () {
                  Navigator.of(sheetContext).pop();
                  showMarkAttendanceSheet(context);
                },
              ),
            );
          }
          return;
        }
      }
      final closedAt = ref.read(attendanceProvider).checkedOutAt;
      final missed = ref.read(attendanceProvider).punchOutMissed;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.l10n.text(missed ? 'Punch-out missed' : "Today's attendance is done")),
          content: Text(
            missed
                ? context.l10n.text('You did not punch out today, so it counts as a half day. If this was a mistake, speak to your admin.')
                : closedAt == null
                ? context.l10n.text('You have already marked attendance today.')
                : context.l10n.text('You marked attendance today and your day was closed at '
                    '${DateFormat('hh:mm a').format(closedAt)}. A new shift starts tomorrow.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(context.l10n.text('OK')),
            ),
          ],
        ),
      );
      return;
    }
    if (schedule == null) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.l10n.text('No work schedule')),
          content: Text(context.l10n.text('A dashboard administrator must assign you a work schedule before you can go online.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(context.l10n.text('OK')),
            ),
          ],
        ),
      );
      return;
    }
    if (!isNowInWindow(schedule.shiftStart, schedule.shiftEnd)) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.l10n.text('Outside your shift')),
          content: Text(context.l10n.text('You can go online between ${schedule.shiftStart} and ${schedule.shiftEnd}. '
            'You can still check your earnings, leaves, and profile any time.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(context.l10n.text('OK')),
            ),
          ],
        ),
      );
      return;
    }
    if (schedule.isTodayOff) {
      _handleOffDayStartDay();
      return;
    }
    showMarkAttendanceSheet(context);
  }

  Future<void> _handleOffDayStartDay() async {
    if (!mounted) return;
    final today = DateTime.now();
    final dateStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    try {
      final res = await dio.get(APIEndpoints.offDayWorkRequestForDate(dateStr));
      final data = res.data['data'] as Map<String, dynamic>?;
      if (!mounted) return;

      if (data != null && data['status'] == 'APPROVED') {
        showMarkAttendanceSheet(context);
        return;
      }
      if (data != null && data['status'] == 'PENDING') {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(context.l10n.text('Request pending')),
            content: Text(
              context.l10n.text(
                'Your off-day work request is pending approval. You will be notified once your manager approves.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(context.l10n.text('OK')),
              ),
            ],
          ),
        );
        return;
      }
      _showOffDayRequestDialog(dateStr);
    } catch (_) {
      if (!mounted) return;
      _showOffDayRequestDialog(dateStr);
    }
  }

  void _showOffDayRequestDialog(String dateStr) {
    final reasonController = TextEditingController();
    bool submitting = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(context.l10n.text('Today is your weekly off')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.l10n.text('You need manager approval to work on your weekly off day.'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: reasonController,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.l10n.text('Reason (min 10 chars)'),
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(context.l10n.text('Cancel')),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final reason = reasonController.text.trim();
                      if (reason.length < 10) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(context.l10n.text('Reason must be at least 10 characters.'),
                            ),
                          ),
                        );
                        return;
                      }
                      setState(() => submitting = true);
                      try {
                        await dio.post(
                          APIEndpoints.offDayWorkRequests,
                          data: {'date': dateStr, 'reason': reason},
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(context.l10n.text("Request sent. You'll be notified once your manager approves."),
                              ),
                            ),
                          );
                        }
                      } catch (_) {
                        setState(() => submitting = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(context.l10n.text('Failed to submit request. Try again.'),
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(context.l10n.text('Request to Work')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hero = ref.watch(authProvider).hero;
    final attendance = ref.watch(attendanceProvider);
    final incentive = ref.watch(heroIncentiveProvider);
    final workSchedule = ref.watch(heroWorkScheduleProvider);
    final isOnline = attendance.isOnline;
    final lock = ref.watch(jobLockProvider);

    // Home is the one ordinary screen a hero on a job can still reach, and it
    // is here for two things only: going back to the work, and ending the
    // shift. Everything else the screen normally offers — the radar, today's
    // earnings, the incentive card, the nav bar out to Shop and Social — is a
    // way to stop thinking about a customer who is waiting, so while a job is
    // running none of it is drawn. See JobLock.
    if (lock.isLocked) {
      return Scaffold(
        backgroundColor: context.jf.bg,
        body: SafeArea(
          child: _LockedBody(booking: lock.booking!, destination: lock.home),
        ),
      );
    }

    return Scaffold(
      // The punch screen brings its own page colour, from the design it was
      // built to. Taking it here rather than painting inside the body keeps
      // the strip behind the status bar the same colour as the screen under
      // it, instead of leaving a seam along the top.
      backgroundColor: isOnline ? context.jf.bg : JfPunch.of(context).page,
      body: SafeArea(
        child: isOnline
            ? _OnlineBody(
                hero: hero,
                checkedInAt: attendance.checkedInAt!,
                radarController: _radarController,
                dotController: _dotController,
                dots: _dots,
                onLogout: _logout,
                incentive: incentive,
                workSchedule: workSchedule,
              )
            : _OfflineBody(
                hero: hero,
                onStartDay: () =>
                    _handleStartDay(context, workSchedule.schedule),
                onLogout: _logout,
                workSchedule: workSchedule,
              ),
      ),
    );
  }
}

// ─── Offline Body (Screen 14) ────────────────────────────────────────────────

/// The punch-in screen, from `Attendance Punch In.dc.html`.
///
/// Everything on it answers one question — can I start my shift, and is
/// anything in the way — so the three things that decide that are on the card
/// together: the shift the hero has been given, whether they are standing near
/// their hub, and the time the punch would be recorded at. The old screen
/// showed only the shift, and a hero who was too far from the hub found that
/// out after tapping.
class _OfflineBody extends ConsumerStatefulWidget {
  final dynamic hero;
  final VoidCallback onStartDay;
  final VoidCallback onLogout;
  final HeroWorkScheduleState workSchedule;

  const _OfflineBody({
    required this.hero,
    required this.onStartDay,
    required this.onLogout,
    required this.workSchedule,
  });

  @override
  ConsumerState<_OfflineBody> createState() => _OfflineBodyState();
}

class _OfflineBodyState extends ConsumerState<_OfflineBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _halo;
  Timer? _clock;
  DateTime _now = DateTime.now();

  /// Null while the fix is still being taken.
  _PunchPlace? _place;

  @override
  void initState() {
    super.initState();
    _halo = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat(reverse: true);
    // The clock is on screen, so it has to be the actual time rather than the
    // time the screen happened to be built.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    _locate();
  }

  @override
  void dispose() {
    _halo.dispose();
    _clock?.cancel();
    super.dispose();
  }

  /// Where the hero is, relative to the hub they check in at.
  ///
  /// Read here rather than left for the punch sheet, because it is the answer
  /// that decides whether tapping the button is worth doing. Nothing is
  /// blocked on it: the sheet takes its own fix, and the server applies the
  /// rule. This only says what the hero would otherwise learn a tap later.
  Future<void> _locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) setState(() => _place = _PunchPlace.locationOff);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _place = _PunchPlace.noPermission);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (!mounted) return;

      final hero = widget.hero;
      final hubLat = hero?.hubLat as double?;
      final hubLng = hero?.hubLng as double?;
      if (hubLat == null || hubLng == null) {
        setState(() => _place = _PunchPlace.noHub);
        return;
      }

      final metres = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        hubLat,
        hubLng,
      );
      final radius = (hero?.hubCheckinRadius as int?) ?? 500;
      final anywhere = (hero?.canCheckInAnywhere as bool?) ?? false;
      setState(() {
        _place = metres <= radius
            ? _PunchPlace.inside
            : (anywhere ? _PunchPlace.waived : _PunchPlace.outside);
      });
    } catch (_) {
      if (mounted) setState(() => _place = _PunchPlace.locationOff);
    }
  }

  String _placeLabel(AppLanguageController l10n) => switch (_place) {
    null => l10n.text('Locating…'),
    _PunchPlace.inside => l10n.text('Inside hub area'),
    _PunchPlace.outside => l10n.text('Outside hub area'),
    _PunchPlace.waived => l10n.text('Away from hub — allowed for you'),
    _PunchPlace.noHub => l10n.text('No hub assigned'),
    _PunchPlace.noPermission => l10n.text('Location permission needed'),
    _PunchPlace.locationOff => l10n.text('Location is off'),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = JfPunch.of(context);
    final schedule = widget.workSchedule.schedule;
    final shift = schedule == null
        ? (widget.workSchedule.isLoading
              ? l10n.text('Loading shift…')
              : l10n.text('Not assigned yet'))
        : '${_WorkingShiftCard._formatShiftTime(schedule.shiftStart)} – '
              '${_WorkingShiftCard._formatShiftTime(schedule.shiftEnd)}';

    // Today's attendance already exists and the day is closed. The screen
    // still opens — earnings, bookings, profile all work — but it should stop
    // inviting a check-in the server cannot accept.
    final dayClosed = ref.watch(attendanceProvider).markedToday;
    // Let back in by the office after a punch-out.
    final againApproved = ref.watch(attendanceProvider).againStatus == 'APPROVED';

    return Stack(
      children: [
        // The wash that spills in from the top right, behind everything.
        Positioned(
          top: -120,
          right: -90,
          child: IgnorePointer(
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [c.glow, c.glow.withAlpha(0)],
                  stops: const [0, 0.7],
                ),
              ),
            ),
          ),
        ),
        Column(
          children: [
            _header(c),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(height: 12),
                    _avatar(c),
                    const SizedBox(height: 18),
                    _statusPill(c, l10n, dayClosed),
                    const SizedBox(height: 16),
                    Text(
                      l10n.t(
                        'welcome_name',
                        params: {
                          'name':
                              widget.hero?.name?.split(' ').first ??
                              l10n.text('Hero'),
                        },
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                        color: c.title,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Text(
                        l10n.text('Start your day to begin receiving jobs'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.45,
                          color: c.sub,
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    _statusCard(c, l10n, shift),
                    const SizedBox(height: 12),
                    _LatePunchInNote(
                      status: ref.watch(attendanceProvider).lateStatus,
                      note: ref.watch(attendanceProvider).lateNote,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: PressFeedback(
                child: SizedBox(
                  height: 60,
                  child: ElevatedButton(
                    onPressed: widget.onStartDay,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.actionFill,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          dayClosed
                              ? Icons.check_circle_outline_rounded
                              : Icons.arrow_forward_rounded,
                          size: 21,
                          color: c.actionArrow,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          l10n.text(dayClosed ? (againApproved ? 'Punch in again' : 'Day complete') : 'Start Your Day'),
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Off duty is not logged out. Without this the punch screen was
            // the whole app for a hero who had not started — or, once the day
            // was closed, could not start — leaving their own bookings,
            // earnings and history unreachable behind a button that no longer
            // did anything.
            const AppBottomNav(current: AppTab.home),
          ],
        ),
      ],
    );
  }

  Widget _header(JfPunch c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Row(
        children: [
          const JfWordmark(height: 26),
          const Spacer(),
          // No notifications chip: it carried an unread dot and opened Help,
          // so the dot promised something the screen behind it never had.
          _headerChip(
            c,
            icon: Icons.headset_mic_outlined,
            onTap: () => context.push('/profile/help'),
          ),
          const SizedBox(width: 8),
          _headerChip(
            c,
            icon: Icons.person_outline_rounded,
            onTap: () => context.push('/profile'),
            filled: true,
          ),
        ],
      ),
    );
  }

  Widget _headerChip(
    JfPunch c, {
    required IconData icon,
    required VoidCallback onTap,
    bool filled = false,
    bool badge = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: filled ? c.profileFill : c.chipFill,
              borderRadius: BorderRadius.circular(14),
              border: filled ? null : Border.all(color: c.chipBorder),
            ),
            child: Icon(
              icon,
              size: 21,
              color: filled ? Colors.white : c.chipIcon,
            ),
          ),
          if (badge)
            Positioned(
              top: 9,
              right: 10,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: kJfPunchAmber,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.chipFill, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The avatar and the ring breathing behind it.
  ///
  /// The pulse is the only motion on an otherwise still screen, and it is
  /// there to say the app is awake and waiting rather than stalled.
  Widget _avatar(JfPunch c) {
    final photo = widget.hero?.profilePhotoUrl as String?;
    return SizedBox(
      width: 168,
      height: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _halo,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(_halo.value);
              return Transform.scale(
                scale: 1 + 0.06 * t,
                child: Opacity(
                  opacity: 0.55 - 0.30 * t,
                  child: Container(
                    width: 168,
                    height: 168,
                    decoration: BoxDecoration(
                      color: c.halo,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              );
            },
          ),
          Container(
            width: 138,
            height: 138,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.avatarFill,
              shape: BoxShape.circle,
              border: Border.all(color: c.avatarBorder),
            ),
            child: photo == null || photo.isEmpty
                ? Icon(Icons.person_outline_rounded, size: 72, color: c.avatarIcon)
                : Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.person_outline_rounded,
                      size: 72,
                      color: c.avatarIcon,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(JfPunch c, AppLanguageController l10n, bool dayClosed) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 9, 20, 9),
      decoration: BoxDecoration(
        color: c.offFill,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.offBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
              color: kJfPunchAmber,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            l10n.text(dayClosed ? 'Day closed' : 'Offline'),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: c.offInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusCard(JfPunch c, AppLanguageController l10n, String shift) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.cardBorder),
      ),
      child: Column(
        children: [
          _cardRow(
            c,
            tile: c.shiftTile,
            iconColor: c.shiftIcon,
            icon: Icons.schedule_rounded,
            label: l10n.text('Working shift'),
            value: shift,
          ),
          _rule(c),
          _cardRow(
            c,
            tile: c.placeTile,
            iconColor: c.placeIcon,
            icon: Icons.location_on_outlined,
            label: l10n.text('Location'),
            value: _placeLabel(l10n),
          ),
          _rule(c),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  l10n.text('Now'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                    color: c.label,
                  ),
                ),
                const Spacer(),
                Text(
                  DateFormat('h:mm a').format(_now),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: c.clock,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  DateFormat('EEE d MMM').format(_now),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.label,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _rule(JfPunch c) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Divider(height: 1, thickness: 1, color: c.rule),
  );

  Widget _cardRow(
    JfPunch c, {
    required Color tile,
    required Color iconColor,
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                    color: c.label,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: c.value,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where the hero is standing, as the punch screen needs to say it.
enum _PunchPlace {
  inside,
  outside,

  /// Far from the hub, but this hero is allowed to check in anywhere.
  waived,
  noHub,
  noPermission,
  locationOff,
}


class _WorkingShiftCard extends StatelessWidget {
  final HeroWorkScheduleState state;
  final bool compact;

  const _WorkingShiftCard({required this.state, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final schedule = state.schedule;
    final timeText = schedule == null
        ? (state.isLoading ? 'Loading shift...' : 'Not assigned yet')
        : '${_formatShiftTime(schedule.shiftStart)} - ${_formatShiftTime(schedule.shiftEnd)}';
    final subtitle = schedule == null
        ? 'Working Shift'
        : schedule.isTodayOff
        ? 'Today weekly off - ${schedule.label}'
        : schedule.label;
    final accent = _parseColor(schedule?.scheduleColor) ?? context.jf.brand;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.jf.divider),
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 34 : 38,
            height: compact ? 34 : 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.schedule_outlined,
              size: compact ? 18 : 20,
              color: accent,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.text('Working Shift'),
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    color: context.jf.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  timeText,
                  style: TextStyle(
                    fontSize: compact ? 14 : 16,
                    color: context.jf.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.text(subtitle),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: context.jf.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (schedule?.scope != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                schedule!.scope,
                style: TextStyle(
                  fontSize: 10,
                  color: accent,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _formatShiftTime(String value) {
    final parts = value.split(':');
    if (parts.length < 2) return value;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return value;
    return DateFormat('hh:mm a').format(DateTime(2000, 1, 1, hour, minute));
  }

  static Color? _parseColor(String? value) {
    if (value == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return null;
    }
    return Color(int.parse(value.substring(1), radix: 16) + 0xFF000000);
  }
}

// ─── Online Body (Screen 18) ─────────────────────────────────────────────────

/// Where today's late punch-in request stands, before the punch-in. Nothing
/// when there is none.
class _LatePunchInNote extends StatelessWidget {
  const _LatePunchInNote({required this.status, this.note});

  final String? status;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = switch (status) {
      'PENDING' => l10n.text('You are late. Your request to punch in is with the office — wait for their answer.'),
      'APPROVED' => l10n.text('Late punch-in approved. Punch in now — today counts as a half day.'),
      'REJECTED' => note == null || note!.isEmpty
          ? l10n.text('Late punch-in not approved. Today is absent.')
          : '${l10n.text('Late punch-in not approved. Today is absent.')} ($note)',
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final approved = status == 'APPROVED';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: approved ? context.jf.successSoft : context.jf.warningSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary),
      ),
    );
  }
}

/// Today's team on the on-duty screen: who the hero is working with, or —
/// with team jobs on and no team yet — that they need one before any job
/// comes. Hidden for a hero who works alone.
class _DayTeamCard extends ConsumerStatefulWidget {
  const _DayTeamCard();

  @override
  ConsumerState<_DayTeamCard> createState() => _DayTeamCardState();
}

class _DayTeamCardState extends ConsumerState<_DayTeamCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(dayTeamProvider.notifier).load());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = ref.watch(dayTeamProvider).view;
    if (view == null || !view.teamEligible) return const SizedBox.shrink();
    if (!view.hasTeam && !view.teamDispatchEnabled) return const SizedBox.shrink();
    final mate = view.teammate;
    final noTeam = !view.hasTeam;
    return GestureDetector(
      onTap: () => context.push('/day-team'),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: noTeam ? context.jf.warningSoft : context.jf.successSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(noTeam ? Icons.group_add_outlined : Icons.groups, color: context.jf.textPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                noTeam
                    ? l10n.text('Make your team — jobs come only to heroes in a team')
                    : '${l10n.text(view.isLead ? 'Your partner' : 'Your lead')}: ${mate?.displayName ?? '—'}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.jf.textPrimary),
              ),
            ),
            Icon(Icons.chevron_right, color: context.jf.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _OnlineBody extends StatelessWidget {
  final dynamic hero;
  final DateTime checkedInAt;
  final AnimationController radarController;
  final AnimationController dotController;
  final List<_DotData> dots;
  final VoidCallback onLogout;
  final HeroIncentiveState incentive;
  final HeroWorkScheduleState workSchedule;

  const _OnlineBody({
    required this.hero,
    required this.checkedInAt,
    required this.radarController,
    required this.dotController,
    required this.dots,
    required this.onLogout,
    required this.incentive,
    required this.workSchedule,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final timeStr = DateFormat('hh:mm a').format(checkedInAt);

    return Column(
      children: [
        // Top bar
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              // Online toggle
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.jf.success,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: Colors.white),
                    SizedBox(width: 6),
                    Text(
                      l10n.text('Online'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Toggle switch — visual only for now
              Transform.scale(
                scale: 0.8,
                child: Switch(
                  value: true,
                  onChanged: (_) => _showCheckoutSheet(context),
                  activeThumbColor: context.jf.success,
                ),
              ),
              const Spacer(),
              const _SosButton(),
              const SizedBox(width: 8),
              // The on-duty header's bell did nothing at all — an empty
              // onPressed — so tapping it looked like the app had frozen.
              GestureDetector(
                onTap: () => context.push('/profile'),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: context.jf.brandFill,
                  child: Icon(Icons.person, size: 20, color: Colors.white),
                ),
              ),
            ],
          ),
        ),

        // Hub name
        if (hero?.hubName != null)
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(context.l10n.text('${hero.hubName}, ${hero.city ?? ''}'),
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
            ),
          ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: _WorkingShiftCard(state: workSchedule, compact: true),
        ),

        // A lunch break running on the server, e.g. after the app was closed.
        const RunningBreakBanner(),

        // Today's two-hero team, or the nudge to make one.
        const _DayTeamCard(),

        // Attendance banner
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: context.jf.warningSoft,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.access_time, size: 16, color: context.jf.warning),
              const SizedBox(width: 8),
              Text(
                l10n.t('attendance_marked_at', params: {'time': timeStr}),
                style: TextStyle(
                  fontSize: 13,
                  color: context.jf.warning,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        ValueListenableBuilder<LocationUploadHealth>(
          valueListenable: HeroLocationService.instance.health,
          builder: (context, health, _) {
            final healthy = health.state == LocationUploadState.healthy;
            return Container(
              key: const ValueKey('hero-live-availability-status'),
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: healthy
                    ? context.jf.successSoft
                    : context.jf.warningSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    healthy ? Icons.location_on : Icons.location_off,
                    size: 17,
                    color: healthy
                        ? const Color(0xFF047857)
                        : const Color(0xFFC2410C),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.l10n.text(
                        heroAvailabilityLabel(
                          health,
                          HeroLocationService.instance.mode,
                        ),
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: healthy
                            ? const Color(0xFF047857)
                            : const Color(0xFFC2410C),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 12),

        Text(
          l10n.text('You are on duty'),
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: context.jf.textPrimary,
          ),
        ),
        const SizedBox(height: 16),

        // Radar
        Expanded(
          child: AnimatedBuilder(
            animation: Listenable.merge([radarController, dotController]),
            builder: (ctx, _) => CustomPaint(
              painter: _RadarPainter(
                pingProgress: radarController.value,
                dotProgress: dotController.value,
                dots: dots,
                ringColor: ctx.jf.brand,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),

        // Incentive card
        _IncentiveCard(incentive: incentive),

        // Bottom nav
        const AppBottomNav(current: AppTab.home),
      ],
    );
  }

  Future<void> _showCheckoutSheet(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PunchOutSheet(),
    );
  }
}

/// What "Sign out" opens. After the shift, the selfie sign-out. Before it a
/// hero cannot punch out on their own: they ask the office, with a reason,
/// and an approval punches them out as a half day.
class _PunchOutSheet extends ConsumerStatefulWidget {
  const _PunchOutSheet();

  @override
  ConsumerState<_PunchOutSheet> createState() => _PunchOutSheetState();
}

class _PunchOutSheetState extends ConsumerState<_PunchOutSheet> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    ref.read(attendanceProvider.notifier).refreshRequests().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Container(
        height: 160,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: context.jf.bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: CircularProgressIndicator(color: context.jf.brand),
      );
    }
    final endsAt = ref.watch(attendanceProvider).shiftEndsAt;
    if (endsAt != null && DateTime.now().isBefore(endsAt)) {
      return _AttendanceRequestSheet(kind: 'EARLY_PUNCH_OUT', shiftEndsAt: endsAt);
    }
    return const _CheckoutSheet();
  }
}

/// Asking the office, with a reason: to punch out before the shift ends
/// (EARLY_PUNCH_OUT), or to punch in again after punching out
/// (PUNCH_IN_AGAIN).
class _AttendanceRequestSheet extends ConsumerStatefulWidget {
  const _AttendanceRequestSheet({
    required this.kind,
    required this.shiftEndsAt,
    this.onPunchInAgain,
  });

  final String kind;
  final DateTime shiftEndsAt;

  /// Opens the punch-in sheet once a punch-in-again request is approved.
  final VoidCallback? onPunchInAgain;

  @override
  ConsumerState<_AttendanceRequestSheet> createState() => _AttendanceRequestSheetState();
}

class _AttendanceRequestSheetState extends ConsumerState<_AttendanceRequestSheet> {
  final _reason = TextEditingController();
  bool _busy = false;

  bool get _early => widget.kind == 'EARLY_PUNCH_OUT';

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      _reason.clear();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ref.read(attendanceProvider.notifier).messageOf(e)),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _send() {
    final text = _reason.text.trim();
    if (text.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Write the reason in a few words'))),
      );
      return;
    }
    _run(() => ref.read(attendanceProvider.notifier).sendRequest(widget.kind, text));
  }

  Widget _note(Color color, String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.jf.textPrimary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final l10n = context.l10n;
    final attendance = ref.watch(attendanceProvider);
    final notifier = ref.read(attendanceProvider.notifier);
    final endText = DateFormat('hh:mm a').format(widget.shiftEndsAt);
    final status = _early ? attendance.earlyStatus : attendance.againStatus;
    final askedFor = (_early ? attendance.earlyReason : attendance.againReason) ?? '';
    final note = _early ? attendance.earlyNote : attendance.againNote;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: c.divider,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              l10n.text(_early ? 'Your shift is not over yet' : 'Punch in again?'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              _early
                  ? '${l10n.text('Your shift ends at')} $endText. '
                      '${l10n.text('To punch out before that, ask the office with a reason. If they approve, you are punched out and today counts as a half day.')}'
                  : l10n.text('You have punched out. To punch in again before your shift ends, ask the office with a reason. Once they approve, tap Punch in again.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            const SizedBox(height: 16),
            if (status == 'PENDING') ...[
              _note(c.warningSoft, '${l10n.text('Request sent — waiting for approval.')}\n"$askedFor"'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _run(notifier.refreshRequests),
                      child: Text(l10n.text('Check again')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _run(() => notifier.cancelRequest(widget.kind)),
                      child: Text(l10n.text('Cancel request')),
                    ),
                  ),
                ],
              ),
            ] else if (!_early && status == 'APPROVED') ...[
              _note(c.successSoft, l10n.text('Approved — you can punch in again now.')),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: widget.onPunchInAgain,
                child: Text(l10n.text('Punch in again')),
              ),
            ] else ...[
              if (status == 'REJECTED') ...[
                _note(
                  c.danger.withValues(alpha: 0.1),
                  '${l10n.text('Not approved.')}${note != null ? ' $note' : ''}'
                  '${_early ? ' ${l10n.text('You can punch out after')} $endText.' : ''}',
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _reason,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: l10n.text('Reason'),
                  hintText: l10n.text(_early ? 'Why do you need to leave early?' : 'Why do you need to punch in again?'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _busy ? null : _send,
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(l10n.text('Send request')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckoutSheet extends ConsumerStatefulWidget {
  const _CheckoutSheet();

  @override
  ConsumerState<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<_CheckoutSheet> {
  XFile? _selfie;
  bool _submitting = false;

  Future<void> _capture() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 80,
    );
    if (picked != null) setState(() => _selfie = picked);
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.text(message)), backgroundColor: Colors.red),
    );
  }

  /// Where the hero is standing. The day closes at the hub the way it opens
  /// there, so the punch-out carries a fix and the server measures it.
  Future<Position?> _fix() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _say('Turn on location to punch out.');
      return null;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      _say('Allow location so we can confirm you are at the hub.');
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<void> _checkout() async {
    if (_selfie == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('Please take sign-out photo first')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    setState(() => _submitting = true);
    Position? position;
    try {
      position = await _fix();
    } catch (_) {
      _say('Could not read your location. Try again.');
    }
    if (position == null) {
      if (mounted) setState(() => _submitting = false);
      return;
    }
    try {
      await ref.read(attendanceProvider.notifier).checkOut(
            latitude: position.latitude,
            longitude: position.longitude,
            selfiePath: _selfie?.path,
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text(ref.read(attendanceProvider).error ?? 'Checkout failed'),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: BoxDecoration(
        color: context.jf.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: context.jf.divider,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 18),
          Text(context.l10n.text('Sign out attendance'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: context.jf.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(context.l10n.text('Take a sign-out selfie to close your duty for today.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _submitting ? null : _capture,
            icon: Icon(
              _selfie == null
                  ? Icons.camera_alt_outlined
                  : Icons.check_circle_outline,
            ),
            label: Text(context.l10n.text(_selfie == null ? 'Take sign-out photo' : 'Photo captured'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submitting || _selfie == null ? null : _checkout,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(context.l10n.text('Sign Out')),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Incentive progress card ─────────────────────────────────────────────────

class _IncentiveCard extends StatelessWidget {
  final HeroIncentiveState incentive;
  const _IncentiveCard({required this.incentive});

  String _fmt(double v) =>
      '₹${v.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final plan = incentive.general;
    final revenue = incentive.todayRevenue;
    final overtime = incentive.overtime;

    if (plan == null && overtime == null) {
      return const SizedBox.shrink();
    }

    Widget generalSection = const SizedBox.shrink();
    if (plan != null && plan.tiers.isNotEmpty) {
      final tiers = [...plan.tiers]
        ..sort((a, b) => a.targetRevenue.compareTo(b.targetRevenue));
      final reached = tiers.where((t) => t.targetRevenue <= revenue).toList();
      final earnedBonus = reached.fold<double>(
        0,
        (sum, t) => sum + t.bonusAmount,
      );
      final next = plan.nextTier(revenue);

      // Segment progress: from last reached tier (or 0) to the next tier
      final prevTarget = reached.isEmpty ? 0.0 : reached.last.targetRevenue;
      final nextTarget = next?.targetRevenue ?? tiers.last.targetRevenue;
      final span = (nextTarget - prevTarget);
      final segmentProgress = next == null
          ? 1.0
          : (span <= 0 ? 1.0 : ((revenue - prevTarget) / span).clamp(0.0, 1.0));

      generalSection = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: plan name + earned bonus pill
          Row(
            children: [
              const Text('🏆', style: TextStyle(fontSize: 14)),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  plan.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: earnedBonus > 0
                      ? const Color(0xFF22C55E)
                      : Colors.white24,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  earnedBonus > 0
                      ? '${_fmt(earnedBonus)} ${l10n.text('earned')}'
                      : l10n.text('No bonus yet'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Today's revenue + next target
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _fmt(revenue),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: Text(
                  l10n.text('today'),
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ),
              const Spacer(),
              if (next != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    '${_fmt(nextTarget - revenue)} more → ${_fmt(next.bonusAmount)}',
                    style: const TextStyle(
                      color: Color(0xFF86EFAC),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Padding(
                  padding: EdgeInsets.only(bottom: 2),
                  child: Text(
                    l10n.text('All tiers done! 🎉'),
                    style: const TextStyle(
                      color: Color(0xFF86EFAC),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),

          // Segment progress bar toward next tier
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: segmentProgress,
              minHeight: 8,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF22C55E),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Tier chips — reached ones highlighted with a check
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tiers.map((t) {
              final isReached = t.targetRevenue <= revenue;
              final isNext = next != null && t.id == next.id;
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isReached
                      ? const Color(0xFF22C55E)
                      : isNext
                      ? Colors.white.withAlpha(40)
                      : Colors.white.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                  border: isNext
                      ? Border.all(color: const Color(0xFF86EFAC), width: 1)
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isReached) ...[
                      const Icon(Icons.check, color: Colors.white, size: 11),
                      const SizedBox(width: 3),
                    ],
                    Text(
                      '${t.label ?? _fmt(t.targetRevenue)} · ${_fmt(t.bonusAmount)}',
                      style: TextStyle(
                        color: isReached || isNext
                            ? Colors.white
                            : Colors.white60,
                        fontSize: 10,
                        fontWeight: isReached || isNext
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      );
    }

    Widget overtimeStrip = const SizedBox.shrink();
    if (overtime != null && overtime.overtimeRatePerHour > 0) {
      overtimeStrip = Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            const Text('⚡', style: TextStyle(fontSize: 12)),
            const SizedBox(width: 4),
            Text(
              '${l10n.text('Overtime: ')}${_fmt(overtime.overtimeRatePerHour)}${l10n.text('/hour beyond shift end')}',
              style: TextStyle(
                color: Colors.white.withAlpha(190),
                fontSize: 11,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF5C2A78), context.jf.brand],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [generalSection, overtimeStrip],
      ),
    );
  }
}

// ─── Pulsing SOS button ───────────────────────────────────────────────────────

class _SosButton extends ConsumerStatefulWidget {
  const _SosButton();

  @override
  ConsumerState<_SosButton> createState() => _SosButtonState();
}

class _SosButtonState extends ConsumerState<_SosButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 1.0,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _dial(BuildContext context, String number) async {
    if (number.trim().isEmpty) return;
    final uri = Uri(scheme: 'tel', path: number);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No dialer available'))),
      );
    }
  }

  void _showSosSheet() {
    final support = ref.read(appSettingsProvider).support;

    // Build the list of available emergency contacts (skip empty)
    final entries = <_SosEntry>[
      if (support.sosPhone.isNotEmpty)
        _SosEntry(
          icon: Icons.sos,
          color: context.jf.danger,
          label: context.l10n.text('SOS / Emergency'),
          number: support.sosPhone,
        ),
      if (support.supportPhone.isNotEmpty)
        _SosEntry(
          icon: Icons.phone,
          color: context.jf.success,
          label: context.l10n.text('Call Support'),
          number: support.supportPhone,
        ),
      if (support.headphoneNumber.isNotEmpty)
        _SosEntry(
          icon: Icons.headset_mic,
          color: const Color(0xFF6D3A8A),
          label: support.headphoneTitle.isEmpty
              ? context.l10n.text('Voice Support')
              : support.headphoneTitle,
          number: support.headphoneNumber,
        ),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: context.jf.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.jf.divider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: context.jf.dangerSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.sos,
                        color: context.jf.danger,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.l10n.text('Emergency Contacts'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: context.jf.textPrimary,
                            ),
                          ),
                          Text(
                            context.l10n.text('Tap any number to call'),
                            style: TextStyle(
                              fontSize: 11,
                              color: context.jf.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (entries.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      context.l10n.text(
                        'No emergency contacts configured. Please ask admin to add them in Settings.',
                      ),
                      style: TextStyle(
                        color: context.jf.textSecondary,
                        fontSize: 13,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  ...entries.map(
                    (e) => _SosRow(
                      entry: e,
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _dial(context, e.number);
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _showSosSheet,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (_, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: context.jf.dangerSoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            context.l10n.text('SOS'),
            style: TextStyle(
              color: context.jf.danger,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _SosEntry {
  final IconData icon;
  final Color color;
  final String label;
  final String number;
  const _SosEntry({
    required this.icon,
    required this.color,
    required this.label,
    required this.number,
  });
}

class _SosRow extends StatelessWidget {
  final _SosEntry entry;
  final VoidCallback onTap;
  const _SosRow({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: context.jf.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.jf.divider),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: entry.color.withAlpha(30),
                  shape: BoxShape.circle,
                ),
                child: Icon(entry.icon, color: entry.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: context.jf.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      entry.number,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.jf.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.call, color: context.jf.success, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Dot data (pre-generated, stable across frames) ──────────────────────────

class _DotData {
  final double angle;
  final double radiusFraction; // fraction of maxRadius (0–1)
  final double phase; // 0–1 offset so each dot blinks at a different time

  const _DotData({
    required this.angle,
    required this.radiusFraction,
    required this.phase,
  });

  Offset position(Offset center, double maxRadius) => Offset(
    center.dx + maxRadius * radiusFraction * cos(angle),
    center.dy + maxRadius * radiusFraction * sin(angle),
  );
}

// ─── Radar Painter ────────────────────────────────────────────────────────────

class _RadarPainter extends CustomPainter {
  final double pingProgress;
  final double dotProgress;
  final List<_DotData> dots;

  /// Handed in rather than read from a theme: a painter has no context, and
  /// the radar has to change colour with the rest of the screen.
  final Color ringColor;

  const _RadarPainter({
    required this.pingProgress,
    required this.dotProgress,
    required this.dots,
    required this.ringColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = min(size.width, size.height) * 0.42;

    // Bold static rings — opacity increases toward outer ring
    final ringAlphas = [90, 120, 150];
    for (int i = 1; i <= 3; i++) {
      canvas.drawCircle(
        center,
        maxRadius * i / 3,
        Paint()
          ..color = ringColor.withAlpha(ringAlphas[i - 1])
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    // Animated ping ring — expands outward and fades
    final pingRadius = maxRadius * pingProgress;
    final pingAlpha = ((1 - pingProgress) * 180).toInt();
    canvas.drawCircle(
      center,
      pingRadius,
      Paint()
        ..color = ringColor.withAlpha(pingAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Blinking dots — each has a phase offset so they appear/disappear independently
    for (final dot in dots) {
      // Shift the global clock by this dot's phase offset → value 0–1
      final t = (dotProgress + dot.phase) % 1.0;
      // Dot is visible for the first 45% of its cycle; fades in then out
      if (t < 0.45) {
        final opacity = t < 0.12
            ? t /
                  0.12 // fade in
            : t > 0.33
            ? (0.45 - t) /
                  0.12 // fade out
            : 1.0; // fully visible
        canvas.drawCircle(
          dot.position(center, maxRadius),
          5.5,
          Paint()..color = ringColor.withAlpha((opacity * 220).toInt()),
        );
        // Small white center highlight on fully-visible dots
        if (opacity > 0.6) {
          canvas.drawCircle(
            dot.position(center, maxRadius),
            2.0,
            Paint()..color = Colors.white.withAlpha((opacity * 180).toInt()),
          );
        }
      }
    }

    // Center hub dot
    canvas.drawCircle(center, 13, Paint()..color = ringColor.withAlpha(50));
    canvas.drawCircle(center, 9, Paint()..color = ringColor);
    canvas.drawCircle(center, 5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_RadarPainter old) =>
      old.pingProgress != pingProgress || old.dotProgress != dotProgress;
}

// ─── Locked to a job ─────────────────────────────────────────────────────────

/// What Home shows while the hero has a job they have not finished.
///
/// Home stays reachable during the lock for two reasons and offers exactly
/// those two: the way back to the work, and the way to end the shift. Help is
/// the third, because a job that cannot be finished has to be reportable. The
/// radar, today's earnings and the nav bar out to Shop and Social are not
/// drawn at all — see JobLock.
class _LockedBody extends ConsumerWidget {
  const _LockedBody({required this.booking, required this.destination});

  final BookingModel booking;

  /// The job's own screen: the team screen while it is short of people, the
  /// booking once it can be started.
  final String destination;

  void _punchOut(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _PunchOutSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final short = booking.readiness.stillNeeded;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const JfWordmark(height: 26),
          const Spacer(),
          Icon(Icons.work_history_outlined, size: 56, color: context.jf.brand),
          const SizedBox(height: 18),
          Text(
            l10n.text('You are on a job'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          Text(
            short > 0
                ? l10n.text('Add someone to your team, then finish this job. The rest of the app opens again when it is done.')
                : l10n.text('Finish it and the rest of the app opens again. A customer is waiting.'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: context.jf.textSecondary),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.jf.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.jf.outline, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  booking.bookingNo,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  booking.serviceAddress,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: context.jf.textSecondary),
                ),
              ],
            ),
          ),
          const Spacer(),
          SizedBox(
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () => context.go(destination),
              icon: const Icon(Icons.arrow_forward),
              label: Text(
                short > 0 ? l10n.text('Build your team') : l10n.text('Back to the job'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 10),
          // A shift has to be able to end even with a job open. The office
          // sees an unfinished booking either way; a hero who cannot punch out
          // is simply stuck.
          OutlinedButton.icon(
            onPressed: () => _punchOut(context),
            icon: const Icon(Icons.logout),
            label: Text(l10n.text('Punch out')),
          ),
          TextButton.icon(
            onPressed: () => context.go('/profile/help'),
            icon: const Icon(Icons.help_outline, size: 18),
            label: Text(l10n.text('Cannot finish this job? Get help')),
          ),
        ],
      ),
    );
  }
}
