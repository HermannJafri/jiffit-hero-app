import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/booking_notification_service.dart';
import '../../../core/theme.dart';
import '../../../core/time_window.dart';
import '../../../core/utils/format_time.dart';
import '../../app_settings/app_settings_provider.dart';
import '../models/booking_model.dart';
import '../providers/booking_provider.dart';
import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../utils/photo_location.dart';

class BookingDetailScreen extends ConsumerStatefulWidget {
  final int bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  ConsumerState<BookingDetailScreen> createState() =>
      _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen>
    with SingleTickerProviderStateMixin {
  bool _acting = false;
  late final AnimationController _bannerCtrl;
  late final Animation<Offset> _bannerSlide;

  // Before photo (optional)
  XFile? _beforePhotoFile;
  String? _beforePhotoUrl;
  bool _uploadingBeforePhoto = false;

  @override
  void initState() {
    super.initState();
    _bannerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _bannerSlide = Tween<Offset>(
      begin: const Offset(0, -0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _bannerCtrl, curve: Curves.easeOut));
    _bannerCtrl.forward();
  }

  @override
  void dispose() {
    _bannerCtrl.dispose();
    super.dispose();
  }

  Future<void> _callCustomer(String phone) async {
    final normalized = _normalizePhoneForDialer(phone);
    final uri = Uri(scheme: 'tel', path: normalized);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No dialer app found on this phone'))),
      );
    }
  }

  String _normalizePhoneForDialer(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10) return '+91$digits';
    if (digits.length == 12 && digits.startsWith('91')) return '+$digits';
    return phone.trim().startsWith('+') ? phone.trim() : '+$digits';
  }

  /// The before photo, straight from the camera.
  ///
  /// No gallery: this picture is the evidence that the hero was at the
  /// property and that the job had not been done yet. Anything already on the
  /// phone proves neither, and offering it as a choice invites exactly the
  /// shortcut the photo exists to close.
  Future<void> _captureBeforePhoto(int bookingId) async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null || !mounted) return;

    setState(() {
      _beforePhotoFile = file;
      _uploadingBeforePhoto = true;
      _beforePhotoUrl = null;
    });

    try {
      final res = await uploadJobPhoto(
        dio,
        APIEndpoints.bookingBeforePhoto(bookingId),
        file.path,
        'before.jpg',
      );
      final url = res.data['data']['url'] as String;
      if (mounted) setState(() => _beforePhotoUrl = url);
      // The screen's own copy of the URL dies with the screen. Reload the
      // booking so the photo is still there when the hero comes back to it.
      unawaited(ref.read(bookingProvider.notifier).loadMyBookings());
    } catch (e) {
      if (mounted) {
        setState(() {
          _beforePhotoFile = null;
          _beforePhotoUrl = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${context.l10n.text('Photo was not uploaded.')} ${apiErrorMessage(e)}',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingBeforePhoto = false);
    }
  }

  Future<void> _doSimpleAction(Future<void> Function() action) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorMessage(e)), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _startTask(BookingModel booking, {bool startWithoutWaiting = false}) async {
    if (_acting) return;
    // A package or subscription visit starts without a code: the backend says
    // so with startOtpFrom 'NONE'. Every other booking asks for it.
    String? otp;
    if (booking.startOtpFrom != 'NONE') {
      otp = await _askStartOtp(booking);
      if (otp == null) return;
    }
    setState(() => _acting = true);
    try {
      await ref
          .read(bookingProvider.notifier)
          .startBooking(booking.id, startOtp: otp, startWithoutWaiting: startWithoutWaiting);

      final scheduledEnd = _scheduledEndDateTime(booking);
      if (scheduledEnd != null) {
        await BookingNotificationService.instance
            .scheduleServiceCompletionWarning(
              bookingId: booking.id,
              scheduledEnd: scheduledEnd,
            );
      }

      if (!mounted) return;
      context.push('/complete-task/${booking.id}');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errorMessage(e)), backgroundColor: Colors.red),
      );
      setState(() => _acting = false);
    }
  }

  DateTime? _scheduledEndDateTime(BookingModel booking) {
    if (booking.scheduledDate == null || booking.scheduledToTime == null) {
      return null;
    }
    try {
      final d = DateTime.parse(booking.scheduledDate!);
      final t = parseHm(booking.scheduledToTime!);
      return DateTime(d.year, d.month, d.day, t.h, t.m);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _askStartOtp(BookingModel booking) async {
    final controller = TextEditingController();
    // A booking the office made has no customer app to read the code from:
    // the office holds it, and the hero calls in for it once at the door.
    // Heroes already have the office's number, so the dialog only says who to ask.
    final fromOffice = booking.startOtpFrom == 'OFFICE';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.text(fromOffice ? 'Enter Start OTP' : 'Enter Customer OTP')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.text(fromOffice
                  ? 'Call the office. They will read you the 4-digit start OTP.'
                  : 'Ask the customer for the Start Work OTP shown in their booking details.'),
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 4,
              autofocus: true,
              decoration: InputDecoration(
                labelText: context.l10n.text('4-digit start OTP'),
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.text('Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (value.length == 4) Navigator.pop(ctx, value);
            },
            child: Text(context.l10n.text('Start')),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  String _errorMessage(Object error) =>
      apiErrorMessage(error, fallback: 'Action failed. Please try again.');

  // Mark on the way, then open the navigation map where arrival is GPS-gated
  Future<void> _goOnTheWay(BookingModel booking) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await ref.read(bookingProvider.notifier).markOnTheWay(booking.id);
      if (!mounted) return;
      final fresh = ref
          .read(bookingProvider)
          .bookings
          .firstWhere((b) => b.id == booking.id, orElse: () => booking);
      context.push(
        '/booking-map',
        extra: {'booking': fresh, 'arrivalMode': true},
      );
    } catch (e) {
      // The refusal is also the newest answer about this booking: the server
      // has just worked out the departure time and whether it can see the
      // hero. Reloading turns the button into "On the Way available 07:54"
      // instead of leaving a live button that fails again on the next tap.
      await ref.read(bookingProvider.notifier).loadMyBookings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(e)),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _openNavigation(BookingModel booking) {
    context.push(
      '/booking-map',
      extra: {
        'booking': booking,
        'arrivalMode': booking.capabilities.canChangeGlobalStatus,
      },
    );
  }

  // ── Booking team ──────────────────────────────────────────────────────────

  bool _canManageTeam(BookingModel booking) {
    return booking.capabilities.canInviteTeam;
  }

  Widget _buildTeamSection(BuildContext context, BookingModel booking) {
    final canManageTeam = _canManageTeam(booking);
    final activeMembers = booking.teamMembers
        .where((member) => member.status == 'ACTIVE')
        .toList();
    final pendingRequests = booking.teamRequests
        .where((request) => request.status == 'PENDING')
        .toList();
    final requiredWorkers = booking.workerCount;
    final totalPeople = 1 + activeMembers.length;
    final remainingSlots =
        requiredWorkers - totalPeople - pendingRequests.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.jf.outline, width: JfBrutal.border),
        boxShadow: [
          BoxShadow(
            color: context.jf.hardShadow,
            blurRadius: 0,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.groups_2_outlined, size: 18, color: context.jf.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.l10n.text('My Team'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: context.jf.textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: context.jf.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalPeople/$requiredWorkers working',
                  style: TextStyle(
                    fontSize: 10,
                    color: context.jf.brand,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.jf.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.text('Main hero'),
                  style: TextStyle(
                    fontSize: 11,
                    color: context.jf.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(context.l10n.text(booking.assignedHero?['name'] as String? ?? 'You'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (activeMembers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(context.l10n.text('Joined heroes'),
              style: TextStyle(
                fontSize: 12,
                color: context.jf.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...activeMembers.map(
              (member) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TeamHeroTile(
                  name:
                      member.hero['name'] as String? ??
                      member.hero['phone'] as String? ??
                      'Hero',
                  subtitle:
                      member.hero['hub']?['name'] as String? ??
                      member.hero['city']?['name'] as String? ??
                      'No hub',
                  badgeLabel: 'Joined',
                  badgeColor: context.jf.success,
                ),
              ),
            ),
          ],
          if (pendingRequests.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(context.l10n.text('Pending join requests'),
              style: TextStyle(
                fontSize: 12,
                color: context.jf.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...pendingRequests.map(
              (request) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TeamHeroTile(
                  name:
                      request.inviteeHero?['name'] as String? ??
                      request.inviteeHero?['phone'] as String? ??
                      'Pending hero',
                  subtitle:
                      request.inviteeHero?['hub']?['name'] as String? ??
                      request.inviteeHero?['city']?['name'] as String? ??
                      'Waiting for response',
                  badgeLabel: 'Pending',
                  badgeColor: Colors.orange,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (canManageTeam && remainingSlots > 0)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                // One screen for building a team, not two. This used to
                // open its own search sheet, kept in step with
                // BuildTeamScreen by hand; now it is the same screen the
                // hero lands on when they accept a job that needs one.
                onPressed: () => context.go('/booking/${booking.id}/team'),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: Text(context.l10n.text('Add team member${remainingSlots > 1 ? 's' : ''}')),
                style: FilledButton.styleFrom(
                  backgroundColor: context.jf.brandFill,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            )
          else if (remainingSlots <= 0)
            Text(context.l10n.text('Required team size is already filled for this booking.'),
              style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
            )
          else
            Text(context.l10n.text('Only the main assigned hero can invite more heroes to this booking.'),
              style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
            ),
          const SizedBox(height: 6),
          Text(context.l10n.text('Team members are linked only to this booking. After completion, the live team closes and stays in history.'),
            style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }

  // ── Status banner ─────────────────────────────────────────────────────────

  Widget _buildBanner(String status) {
    final configs = {
      'ASSIGNED': (
        '📋',
        'Booking Assigned',
        'Accept or decline this booking',
        const Color(0xFF3B82F6),
      ),
      'ACCEPTED': (
        '🚗',
        'Head Out When Ready',
        'Drive to the customer location',
        const Color(0xFF3B82F6),
      ),
      'ON_THE_WAY': (
        '🛣️',
        "You're On The Way",
        'Customer is waiting for you',
        const Color(0xFF6366F1),
      ),
      'ARRIVED': (
        '📍',
        'You Have Arrived',
        'Mark started when you begin work',
        const Color(0xFF8B5CF6),
      ),
      'IN_PROGRESS': (
        '🔧',
        'Task In Progress',
        'Complete the job and take photos',
        const Color(0xFFF97316),
      ),
      'COMPLETED': (
        '✅',
        'Task Completed',
        'Great job on this booking!',
        context.jf.success,
      ),
    };
    final cfg =
        configs[status] ??
        (
          '📋',
          'Booking Confirmed',
          'Your task has been assigned',
          context.jf.success,
        );

    return SlideTransition(
      position: _bannerSlide,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: cfg.$4,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(cfg.$1, style: const TextStyle(fontSize: 32)),
            const SizedBox(height: 8),
            Text(
              cfg.$2,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              cfg.$3,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  // ── Day teams on the job ──────────────────────────────────────────────────

  /// An invited team's lead at the door: their only step on the job.
  Future<void> _markTeamArrived(BookingModel booking) async {
    await _doSimpleAction(() async {
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
        );
      } catch (_) {}
      await ref.read(bookingProvider.notifier).markTeamArrived(
            booking.id,
            lat: position?.latitude,
            lng: position?.longitude,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Your team has arrived')), backgroundColor: context.jf.success),
      );
    });
  }

  Future<void> _callOffice() async {
    final number = ref.read(appSettingsProvider).support.supportPhone.trim();
    if (number.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No number configured. Please contact admin.'))),
      );
      return;
    }
    await launchUrl(Uri(scheme: 'tel', path: number));
  }

  Future<void> _startWithoutWaiting(BookingModel booking) async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.text('Start without the other team?')),
        content: Text(l10n.text('They did not arrive in time. They will be taken off this job and get no share of it.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(l10n.text('Cancel'))),
          TextButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(l10n.text('Start work'))),
        ],
      ),
    );
    if (sure == true && mounted) await _startTask(booking, startWithoutWaiting: true);
  }

  /// Every team on the job, and whether it has arrived.
  Widget _buildTeamWork(BookingModel booking, BookingTeamWork work) {
    final l10n = context.l10n;
    String time(DateTime at) => '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.jf.outline, width: JfBrutal.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${l10n.text('Teams on this job')}: ${work.teams.length} / ${work.requiredTeams}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...work.teams.map((team) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      team.arrived ? Icons.check_circle : Icons.directions_bike,
                      size: 18,
                      color: team.arrived ? context.jf.success : context.jf.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        team.heroNames.whereType<String>().join(' + '),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      team.arrived
                          ? l10n.text('Arrived')
                          : team.expectedArrivalAt != null
                              ? '${l10n.text('Due')} ${time(team.expectedArrivalAt!)}'
                              : l10n.text('On the way'),
                      style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                    ),
                  ],
                ),
              )),
          if (work.teamsMissing > 0)
            Text(
              '${l10n.text('Still needed')}: ${work.teamsMissing} ${l10n.text(work.teamsMissing == 1 ? 'team' : 'teams')}',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.jf.warning),
            ),
        ],
      ),
    );
  }

  /// What the lead does when the job is short of teams: ask one, or call in.
  Widget _teamShortActions(BookingModel booking, BookingTeamWork work) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ActionBtn(
          label: work.teamsMissing == 1 ? 'Invite another team' : 'Invite ${work.teamsMissing} more teams',
          icon: Icons.group_add,
          color: context.jf.warning,
          loading: false,
          onTap: booking.capabilities.canInviteTeam ? () => context.go('/booking/${booking.id}/team') : null,
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: _callOffice,
          icon: const Icon(Icons.phone),
          label: Text(l10n.text('No team accepting? Call the office')),
        ),
      ],
    );
  }

  // ── Status-based action button ────────────────────────────────────────────

  Widget _buildActionButton(BookingModel booking) {
    final notifier = ref.read(bookingProvider.notifier);
    final allBookings = ref.read(bookingProvider).bookings;
    final teamWork = booking.teamWork;

    // An invited team's lead: their step is saying their team is at the door.
    if (teamWork != null && teamWork.canMarkTeamArrived) {
      return _ActionBtn(
        label: 'I have arrived',
        icon: Icons.where_to_vote,
        color: context.jf.success,
        loading: _acting,
        onTap: () => _markTeamArrived(booking),
      );
    }

    if (!booking.capabilities.canChangeGlobalStatus) {
      if (booking.capabilities.canNavigate) {
        return _ActionBtn(
          label: 'Open Navigation',
          icon: Icons.navigation,
          color: const Color(0xFF8B5CF6),
          loading: false,
          onTap: () => _openNavigation(booking),
        );
      }
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(context.l10n.text('The primary Hero controls booking status, payment, and completion.'),
          textAlign: TextAlign.center,
          style: TextStyle(color: context.jf.textSecondary, fontSize: 13),
        ),
      );
    }

    switch (booking.status) {
      case 'ASSIGNED':
        // Block Accept if hero already has a job in progress
        final hasActiveJob = allBookings.any(
          (b) => [
            'ACCEPTED',
            'ON_THE_WAY',
            'ARRIVED',
            'IN_PROGRESS',
          ].contains(b.status),
        );
        if (hasActiveJob) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule, color: Colors.orange, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(context.l10n.text('This booking is queued.\nComplete your current job first.'),
                    style: TextStyle(
                      color: Colors.orange,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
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
                onPressed: _acting
                    ? null
                    : () => _doSimpleAction(
                        () => notifier.declineBooking(
                          booking.id,
                          reason: 'Hero declined',
                        ),
                      ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  foregroundColor: Colors.red,
                  minimumSize: const Size(double.infinity, 54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(context.l10n.text('Decline'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ActionBtn(
                label: 'Accept',
                icon: Icons.check_circle_outline,
                color: context.jf.brand,
                loading: _acting,
                onTap: () => _doSimpleAction(() async {
                  await notifier.acceptBooking(booking.id);
                  if (!mounted) return;
                  // More than one person on this job: the team comes first.
                  final team = notifier.teamRouteIfNeeded(booking.id);
                  if (team != null) context.go(team);
                }),
              ),
            ),
          ],
        );
      case 'ACCEPTED':
        // Short of people, so setting off is not the next thing to do —
        // asking someone is. The server refuses On the Way in this state
        // anyway (assertBookingTeamReady); saying so before the tap, and
        // offering the screen that fixes it, beats a red error afterwards.
        if (!booking.readiness.canStartWork) {
          final short = booking.readiness.stillNeeded;
          // A helper cannot invite anybody, so telling them to is no help:
          // they are waiting on the lead, and the screen should say so.
          if (!booking.capabilities.canInviteTeam) {
            return _ActionBtn(
              label: 'Waiting for the team to fill',
              icon: Icons.hourglass_top,
              color: Colors.grey,
              loading: false,
              onTap: null,
            );
          }
          return _ActionBtn(
            label: short == 1
                ? 'Add 1 more to your team'
                : 'Add $short more to your team',
            icon: Icons.group_add,
            color: context.jf.warning,
            loading: false,
            onTap: () => context.go('/booking/${booking.id}/team'),
          );
        }
        final available = DateTime.tryParse(
          booking.capabilities.onTheWayAvailableAt ?? '',
        )?.toLocal();
        // Only a known departure time may hold the hero back. Without one
        // there is nothing to wait for, so the button goes — and if the
        // server does refuse, it says why, which beats a grey label that
        // never changes. This screen used to dead-end on every job the
        // office assigned by hand, and the way out was to leave it.
        final waiting = !booking.capabilities.canMarkOnTheWay && available != null;
        return _ActionBtn(
          label: waiting
              ? 'On the Way available ${available.hour.toString().padLeft(2, '0')}:${available.minute.toString().padLeft(2, '0')}'
              : "I'm On The Way",
          icon: Icons.directions_car,
          color: waiting ? Colors.grey : const Color(0xFF6366F1),
          loading: _acting,
          onTap: waiting ? null : () => _goOnTheWay(booking),
        );
      case 'ON_THE_WAY':
        // Arrival is gated by GPS on the navigation map — no direct button here
        return _ActionBtn(
          label: 'Open Navigation',
          icon: Icons.navigation,
          color: const Color(0xFF8B5CF6),
          loading: false,
          onTap: () => _openNavigation(booking),
        );
      case 'ARRIVED':
        final hasBeforePhoto =
            booking.beforePhotoUrl != null || _beforePhotoUrl != null;
        if (!hasBeforePhoto) {
          return _ActionBtn(
            label: _uploadingBeforePhoto
                ? 'Uploading photo…'
                : 'Take Before Photo to Start',
            icon: Icons.camera_alt,
            color: Colors.orange.shade700,
            loading: _uploadingBeforePhoto,
            onTap: () => _captureBeforePhoto(booking.id),
          );
        }
        if (teamWork != null && teamWork.teamsMissing > 0) {
          return _teamShortActions(booking, teamWork);
        }
        if (teamWork != null && teamWork.waitingForTeams) {
          if (teamWork.mayStartAnyway) {
            return _ActionBtn(
              label: 'Start without the other team',
              icon: Icons.play_arrow,
              color: Colors.orange.shade700,
              loading: _acting,
              onTap: () => _startWithoutWaiting(booking),
            );
          }
          return _ActionBtn(
            label: 'Waiting for the other team to arrive',
            icon: Icons.hourglass_top,
            color: Colors.grey,
            loading: false,
            onTap: null,
          );
        }
        return _ActionBtn(
          label: 'Start Task',
          icon: Icons.play_arrow,
          color: Colors.orange.shade700,
          loading: _acting,
          onTap: () => _startTask(booking),
        );
      case 'IN_PROGRESS':
        // The lead — or their partner standing in while the lead's phone is off.
        if (!booking.capabilities.canCompleteBooking) {
          return Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(context.l10n.text('Only the assigned hero can complete this booking'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.textSecondary, fontSize: 13),
            ),
          );
        }
        return _ActionBtn(
          label: 'Continue Task',
          icon: Icons.build_circle,
          color: Colors.orange.shade700,
          loading: false,
          onTap: () => context.push('/complete-task/${booking.id}'),
        );
      case 'COMPLETED':
        // Completed — no action button, just a tap-to-bookings prompt
        return SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => context.go('/bookings', extra: {'defaultTab': 1}),
            icon: Icon(
              Icons.list_alt_outlined,
              size: 18,
              color: context.jf.success,
            ),
            label: Text(context.l10n.text('View All Completed'),
              style: TextStyle(
                color: context.jf.success,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: context.jf.success),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        );
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(bookingProvider).bookings;
    BookingModel? booking;
    try {
      booking = bookings.firstWhere((b) => b.id == widget.bookingId);
    } catch (_) {}

    if (booking == null) {
      return Scaffold(
        backgroundColor: context.jf.bg,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: context.jf.brand),
              const SizedBox(height: 16),
              Text(context.l10n.text('Loading booking...')),
              const SizedBox(height: 24),
              TextButton(
                onPressed: () => context.go('/bookings'),
                child: Text(context.l10n.text('Back to Bookings')),
              ),
            ],
          ),
        ),
      );
    }

    String scheduledLabel = '—';
    if (booking.scheduledDate != null) {
      try {
        final d = DateTime.parse(booking.scheduledDate!);
        scheduledLabel = '${d.day}/${d.month}/${d.year}';
      } catch (_) {}
    }
    if (booking.scheduledFromTime != null && booking.scheduledToTime != null) {
      scheduledLabel =
          '$scheduledLabel  ${formatTime12h(booking.scheduledFromTime)} - ${formatTime12h(booking.scheduledToTime)}';
    }

    final isCompleted = booking.status == 'COMPLETED';

    return Scaffold(
      backgroundColor: context.jf.bg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      size: 18,
                      color: context.jf.textPrimary,
                    ),
                    onPressed: () => context.canPop()
                        ? context.pop()
                        : context.go('/bookings'),
                  ),
                  Expanded(
                    child: Text(context.l10n.text('Booking Details'),
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: context.jf.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    booking.bookingNo,
                    style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                  ),
                ],
              ),
            ),

            // ── Scrollable body ──────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildBanner(booking.status),
                    const SizedBox(height: 16),

                    // Standing in for a lead whose phone has gone silent.
                    if (booking.capabilities.actingForLead) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.jf.warningSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          context.l10n.text("Your lead's phone is off. You can move this job on for them until it is back."),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Every day team on the job, and who has arrived.
                    if (booking.teamWork != null && booking.teamWork!.requiredTeams > 1) ...[
                      _buildTeamWork(booking, booking.teamWork!),
                      const SizedBox(height: 16),
                    ],

                    // Team section (shown when service needs multiple workers)
                    if (booking.workerCount >= 2) ...[
                      _buildTeamSection(context, booking),
                      const SizedBox(height: 16),
                    ],

                    // Before-work photo (optional, shown for pre-start statuses)
                    if (booking.capabilities.canUploadBeforePhoto && [
                      'ACCEPTED',
                      'ON_THE_WAY',
                      'ARRIVED',
                    ].contains(booking.status)) ...[
                      GestureDetector(
                        onTap: _uploadingBeforePhoto
                            ? null
                            : () => _captureBeforePhoto(booking!.id),
                        child: Container(
                          width: double.infinity,
                          // Uploaded is uploaded, whether it happened on this
                          // visit or an earlier one — the server's copy counts
                          // as much as the one still held by this screen.
                          height: _beforePhotoFile != null ||
                                  (_beforePhotoUrl ?? booking.beforePhotoUrl) != null
                              ? 140
                              : 80,
                          decoration: BoxDecoration(
                            color: (_beforePhotoUrl ?? booking.beforePhotoUrl) != null
                                ? Colors.transparent
                                : context.jf.brand.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: (_beforePhotoUrl ?? booking.beforePhotoUrl) != null
                                  ? context.jf.success
                                  : context.jf.brand.withValues(alpha: 0.3),
                              width: (_beforePhotoUrl ?? booking.beforePhotoUrl) != null ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _uploadingBeforePhoto
                              ? Center(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: context.jf.brand,
                                        ),
                                      ),
                                      SizedBox(width: 10),
                                      Text(context.l10n.text('Uploading…'),
                                        style: TextStyle(
                                          color: context.jf.textSecondary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : _beforePhotoFile != null
                              ? Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(_beforePhotoFile!.path),
                                      fit: BoxFit.cover,
                                    ),
                                    if (_beforePhotoUrl != null)
                                      Positioned(
                                        top: 6,
                                        right: 6,
                                        child: Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: BoxDecoration(
                                            color: context.jf.success,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      bottom: 6,
                                      right: 6,
                                      child: GestureDetector(
                                        onTap: () =>
                                            _captureBeforePhoto(booking!.id),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.refresh,
                                                color: Colors.white,
                                                size: 12,
                                              ),
                                              SizedBox(width: 4),
                                              Text(context.l10n.text('Retake'),
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : (_beforePhotoUrl ?? booking.beforePhotoUrl) != null
                              ? _UploadedPhoto(
                                  url: (_beforePhotoUrl ?? booking.beforePhotoUrl)!,
                                  onRetake: () => _captureBeforePhoto(booking!.id),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.camera_alt_outlined,
                                      size: 24,
                                      color: context.jf.brand.withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(context.l10n.text(booking.status == 'ARRIVED'
                                          ? 'Take Before Photo (Required)'
                                          : 'Take Before Photo (Optional)'),
                                      style: TextStyle(
                                        color: context.jf.brand.withValues(alpha: 0.8),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Details list
                    _DetailCard(
                      children: [
                        _DetailRow(
                          icon: Icons.person_outline,
                          label: 'Customer',
                          value: booking.customerName,
                        ),
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: '+91 ${booking.customerPhone}',
                        ),
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.home_repair_service_outlined,
                          label: 'Service',
                          value: booking.serviceLabel,
                        ),
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.schedule_outlined,
                          label: 'Scheduled',
                          value: scheduledLabel,
                        ),
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.location_on_outlined,
                          label: 'Address',
                          value: booking.serviceAddress,
                        ),
                        const Divider(height: 1),
                        _DetailRow(
                          icon: Icons.currency_rupee,
                          label: 'Amount',
                          value:
                              '₹${booking.payableTotal.toStringAsFixed(0)}  ·  ${booking.paymentStatus}${booking.advancePaid > 0 ? '  ·  ₹${booking.advancePaid.toStringAsFixed(0)} advance paid' : ''}',
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Call + Map (hidden for completed bookings — no point navigating)
                    if (!isCompleted)
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _callCustomer(booking!.customerPhone),
                              icon: Icon(
                                Icons.phone,
                                size: 18,
                                color: context.jf.success,
                              ),
                              label: Text(context.l10n.text('Call Customer'),
                                style: TextStyle(
                                  color: context.jf.success,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: context.jf.success,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  context.push('/booking-map', extra: booking),
                              icon: Icon(
                                Icons.map_outlined,
                                size: 18,
                                color: context.jf.brand,
                              ),
                              label: Text(context.l10n.text('Map'),
                                style: TextStyle(
                                  color: context.jf.brand,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: context.jf.brand),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                    // Completion summary (for completed bookings)
                    if (isCompleted) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.green.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.check_circle,
                                  color: context.jf.success,
                                  size: 18,
                                ),
                                SizedBox(width: 8),
                                Text(context.l10n.text('Job Summary'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: context.jf.success,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            _SummaryRow('Service', booking.serviceLabel),
                            _SummaryRow('Customer', booking.customerName),
                            _SummaryRow(
                              'Earned',
                              '₹${booking.payableTotal.toStringAsFixed(0)}',
                            ),
                            _SummaryRow('Payment', booking.paymentStatus),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // ── Status-based bottom action ────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              child: _buildActionButton(booking),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Reusable widgets ──────────────────────────────────────────────────────────

class _ActionBtn extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool loading;
  final VoidCallback? onTap;

  const _ActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.loading,
    required this.onTap,
  });

  @override
  State<_ActionBtn> createState() => _ActionBtnState();
}

class _ActionBtnState extends State<_ActionBtn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shineCtrl;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    )..repeat();
  }

  @override
  void dispose() {
    _shineCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final btn = SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: widget.loading ? null : widget.onTap,
        icon: widget.loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Icon(widget.icon, size: 20),
        label: Text(context.l10n.text(widget.label)),
        style: ElevatedButton.styleFrom(
          backgroundColor: widget.color,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
    );

    return Listener(
      onPointerDown: (_) {
        if (!widget.loading && widget.onTap != null) setState(() => _pressed = true);
      },
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
        child: Stack(
          children: [
            btn,
            if (!widget.loading)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedBuilder(
                      animation: _shineCtrl,
                      builder: (_, _) {
                        final t = _shineCtrl.value;
                        final cx = t < 0.4 ? -1.5 + (t / 0.4) * 3.0 : 3.0;
                        return Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(cx - 0.5, 0),
                              end: Alignment(cx + 0.5, 0),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.25),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


class _TeamHeroTile extends StatelessWidget {
  final String name;
  final String subtitle;
  final String badgeLabel;
  final Color badgeColor;

  const _TeamHeroTile({
    required this.name,
    required this.subtitle,
    required this.badgeLabel,
    required this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.jf.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: badgeColor.withValues(alpha: 0.14),
            child: Text(
              name.substring(0, 1).toUpperCase(),
              style: TextStyle(color: badgeColor, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.text(subtitle),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              badgeLabel,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: badgeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  final List<Widget> children;
  const _DetailCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.outline, width: JfBrutal.border),
      ),
      child: Column(children: children),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.jf.brand.withValues(alpha: 0.1),
            ),
            child: Icon(icon, size: 18, color: context.jf.brand),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(label),
                  style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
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

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            context.l10n.text(label),
            style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.jf.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A before-photo that is already on the server, shown when the hero comes
/// back to the booking.
///
/// The picture used to live only in the screen that took it: leave and return
/// and the box asked for a photo that had already been uploaded, even though
/// the booking had its address all along.
class _UploadedPhoto extends StatelessWidget {
  const _UploadedPhoto({required this.url, required this.onRetake});
  final String url;
  final VoidCallback onRetake;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          url,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : Center(
                  child: CircularProgressIndicator(strokeWidth: 2, color: context.jf.brand),
                ),
          errorBuilder: (context, _, _) => Center(
            child: Icon(Icons.image_not_supported_outlined, color: context.jf.textSecondary),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: context.jf.success, shape: BoxShape.circle),
            child: const Icon(Icons.check, color: Colors.white, size: 14),
          ),
        ),
        Positioned(
          bottom: 6,
          right: 6,
          child: GestureDetector(
            onTap: onRetake,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.refresh, color: Colors.white, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    context.l10n.text('Retake'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
