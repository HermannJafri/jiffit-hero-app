import 'dart:async';
import 'package:booking_alert_native/booking_alert_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/booking_notification_service.dart';
import '../../../core/system_audio.dart';
import '../../../core/theme.dart';
import '../providers/team_provider.dart';
import '../team_request_expiry.dart';
import '../../../core/app_language.dart';
import '../../../core/widgets/fill_scroll_view.dart';

class TeamRequestAlertScreen extends ConsumerStatefulWidget {
  const TeamRequestAlertScreen({super.key});

  @override
  ConsumerState<TeamRequestAlertScreen> createState() =>
      _TeamRequestAlertScreenState();
}

class _TeamRequestAlertScreenState
    extends ConsumerState<TeamRequestAlertScreen> {
  Timer? _countdown;
  int _secondsLeft = 60;
  bool _acting = false;

  @override
  void initState() {
    super.initState();
    final alert = ref.read(teamProvider).incomingRequestAlert;
    final expiresAt = DateTime.tryParse(
      (alert?['alertExpiresAt'] ?? '').toString(),
    )?.toUtc();
    if (expiresAt != null) {
      _secondsLeft = expiresAt
          .difference(DateTime.now().toUtc())
          .inSeconds
          .clamp(0, 60);
    }
    unawaited(SystemAudio.prepareBookingAlertWindow());
    if (alert?['requestId'] != null) {
      unawaited(
        BookingNotificationService.instance.cancelTeamRequestNotification(
          alert!['requestId'],
        ),
      );
    }
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) {
        timer.cancel();
        _expireAndClose();
      }
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    unawaited(BookingAlertNative.stopRinging());
    unawaited(SystemAudio.clearBookingAlertWindow());
    super.dispose();
  }

  Future<void> _approve() async {
    final alert = ref.read(teamProvider).incomingRequestAlert;
    final requestId = int.tryParse((alert?['requestId'] ?? '').toString());
    if (_acting || requestId == null) return;
    setState(() => _acting = true);
    await BookingAlertNative.stopRinging();
    await ref.read(teamProvider.notifier).approve(requestId);
    if (!mounted) return;
    context.go('/bookings');
  }

  Future<void> _rejectAndClose() async {
    final alert = ref.read(teamProvider).incomingRequestAlert;
    final requestId = int.tryParse((alert?['requestId'] ?? '').toString());
    await BookingAlertNative.stopRinging();
    if (requestId != null) {
      await ref.read(teamProvider.notifier).reject(requestId);
    } else {
      ref.read(teamProvider.notifier).clearIncomingAlert();
    }
    if (!mounted) return;
    context.go('/team');
  }

  Future<void> _expireAndClose() async {
    final alert = ref.read(teamProvider).incomingRequestAlert;
    await BookingAlertNative.stopRinging();
    await BookingNotificationService.instance.cancelTeamRequestNotification(
      alert?['requestId'],
    );
    // Countdown is display-only. The backend owns expiry and loadAll performs
    // the authoritative lazy expiry/refetch; never convert expiry to REJECTED.
    ref.read(teamProvider.notifier).clearIncomingAlert();
    await handleTeamRequestCountdownExpiry(
      refetch: ref.read(teamProvider.notifier).loadAll,
    );
    if (!mounted) return;
    context.go('/team');
  }

  @override
  Widget build(BuildContext context) {
    final alert = ref.watch(teamProvider).incomingRequestAlert;
    if (alert == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/team');
      });
      return const SizedBox.shrink();
    }

    final preview = alert['preview'] is Map
        ? Map<String, dynamic>.from(alert['preview'] as Map)
        : alert;
    final inviter = preview['mainHeroName']?.toString() ?? 'Primary Hero';
    final bookingNo = alert['bookingNo']?.toString() ?? '';
    final effectiveBookingNo = bookingNo.isNotEmpty
        ? bookingNo
        : preview['bookingNo']?.toString() ?? '';
    final service = preview['serviceName']?.toString() ?? 'Service';
    final area = preview['approximateArea']?.toString() ?? '';
    final role = preview['requiredRole']?.toString() ?? 'HELPER';
    final currentCount = preview['currentParticipantCount']?.toString() ?? '0';
    final requiredCount = preview['requiredWorkerCount']?.toString() ?? '1';
    // How far from the job, when the server could work it out.
    final meters = num.tryParse(preview['distanceMeters']?.toString() ?? '');
    final distance = meters == null
        ? null
        : meters < 1000
            ? '${meters.round()} m'
            : '${(meters / 1000).toStringAsFixed(1)} km';

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF5C2A78),
        body: SafeArea(
          child: FillScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                const Text(
                  '🤝',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 44),
                ),
                const SizedBox(height: 6),
                Text(context.l10n.text('Join Request'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  inviter,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Colors.white70,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6D3A8A),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${_secondsLeft}s',
                        style: const TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(context.l10n.text('Time left to join this booking'),
                        style: TextStyle(fontSize: 12, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _InfoCard(label: 'Booking', value: effectiveBookingNo),
                const SizedBox(height: 10),
                _InfoCard(label: 'Service', value: service),
                const SizedBox(height: 10),
                _InfoCard(label: 'Role', value: role),
                const SizedBox(height: 10),
                _InfoCard(label: 'Approximate area', value: area),
                if (distance != null) ...[
                  const SizedBox(height: 10),
                  _InfoCard(label: 'Distance from you', value: distance),
                ],
                const SizedBox(height: 10),
                _InfoCard(label: 'Team', value: '$currentCount / $requiredCount active'),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _acting ? null : _rejectAndClose,
                        // The theme fills outlined buttons with the card
                        // surface — white in light mode — which left white
                        // text on white. On this purple page it is clear.
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: Colors.transparent,
                          disabledForegroundColor: Colors.white38,
                          disabledBackgroundColor: Colors.transparent,
                          side: const BorderSide(color: Colors.white70, width: 2),
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: Text(context.l10n.text('Reject')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _acting ? null : _approve,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.jf.success,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        child: _acting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(context.l10n.text('Join Booking')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              color: context.jf.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value.isEmpty ? '—' : value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: context.jf.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
