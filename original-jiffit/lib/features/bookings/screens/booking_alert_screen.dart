import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:booking_alert_native/booking_alert_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';
import '../../../core/booking_notification_service.dart';
import '../../../core/api_error.dart';
import '../../../core/services/sound_cache_service.dart';
import '../../../core/system_audio.dart';
import '../providers/booking_provider.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';

class BookingAlertScreen extends ConsumerStatefulWidget {
  const BookingAlertScreen({super.key});

  @override
  ConsumerState<BookingAlertScreen> createState() => _BookingAlertScreenState();
}

class _BookingAlertScreenState extends ConsumerState<BookingAlertScreen>
    with TickerProviderStateMixin {
  late AnimationController _bellController;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  Timer? _countdownTimer;
  Timer? _ringtoneWatchdog;
  int _secondsLeft = bookingAlertExpiry.inSeconds;
  int _totalSeconds = bookingAlertExpiry.inSeconds;
  bool _isActing = false;
  final AudioPlayer _ringtone = AudioPlayer();
  bool _vibrating = false;
  // Resolved once per alert so the watchdog's restarts reuse the same
  // source instead of re-checking the cache file on every tick.
  Source _ringtoneSource = AssetSource('sounds/jiffit-booking.mp3');

  @override
  void initState() {
    super.initState();
    _bellController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..repeat(reverse: true);

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    final alert = ref.read(bookingProvider).incomingAlert;
    _secondsLeft = _secondsRemaining(alert);
    _totalSeconds = _secondsLeft > 0 ? _secondsLeft : 1;
    unawaited(BookingAlertNative.stopRinging());
    unawaited(SystemAudio.prepareBookingAlertWindow());

    // Cancel any tray notification for this booking — the screen is now visible
    // so the notification banner / fullScreenIntent is no longer needed.
    if (alert != null) {
      unawaited(
        BookingNotificationService.instance.cancelBookingNotification(
          alert['bookingId'],
        ),
      );
    }

    if (_secondsLeft <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _expireAlert());
    } else {
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _secondsLeft--);
        if (_secondsLeft <= 0) {
          t.cancel();
          _expireAlert();
        }
      });
      _startRingtone();
      _startVibration();
    }
  }

  int _secondsRemaining(Map<String, dynamic>? alert) {
    final rawExpiresAt = alert?['offerExpiresAt'] ?? alert?['alertExpiresAt'];
    final expiresAt = rawExpiresAt == null
        ? null
        : DateTime.tryParse(rawExpiresAt.toString())?.toUtc();
    if (expiresAt == null) return bookingAlertExpiry.inSeconds;

    final remaining = expiresAt.difference(DateTime.now().toUtc()).inSeconds;
    if (remaining <= 0) return 0;
    return remaining;
  }

  Future<void> _startRingtone() async {
    // Prefer the dashboard-configured custom sound (downloaded/cached by
    // SoundCacheService); fall back to the bundled asset if none is cached
    // or the cache lookup fails for any reason.
    final cachedPath = await SoundCacheService.instance.getCachedSoundPath();
    _ringtoneSource = cachedPath != null
        ? DeviceFileSource(cachedPath)
        : AssetSource('sounds/jiffit-booking.mp3');

    try {
      // Use ringtone audio context so playback survives notification sound /
      // audio focus changes and routes through the ringer (loud) channel.
      await _ringtone.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notificationRingtone,
            audioFocus: AndroidAudioFocus.gain,
          ),
        ),
      );
      await _ringtone.setReleaseMode(ReleaseMode.loop);
      await _ringtone.setVolume(1.0);
      await _ringtone.play(_ringtoneSource);
    } catch (_) {}

    // Safety net: if the player stops for any reason during the 60s window,
    // restart it. Runs every 2 seconds.
    _ringtoneWatchdog?.cancel();
    _ringtoneWatchdog = Timer.periodic(const Duration(seconds: 2), (t) async {
      if (!mounted || _isActing) {
        t.cancel();
        return;
      }
      if (_ringtone.state != PlayerState.playing) {
        try {
          await _ringtone.setReleaseMode(ReleaseMode.loop);
          await _ringtone.setVolume(1.0);
          await _ringtone.play(_ringtoneSource);
        } catch (_) {}
      }
    });
  }

  Future<void> _stopRingtone() async {
    _ringtoneWatchdog?.cancel();
    _ringtoneWatchdog = null;
    try {
      await _ringtone.stop();
    } catch (_) {}
  }

  Future<void> _startVibration() async {
    if (_vibrating) return;
    try {
      final has = await Vibration.hasVibrator();
      if (!has) return;
      _vibrating = true;
      // Repeating phone-ringer pattern: wait 0ms, vibrate 800ms, pause 600ms, repeat.
      Vibration.vibrate(
        pattern: [0, 800, 600, 800, 600, 800, 600],
        intensities: [0, 255, 0, 255, 0, 255, 0],
        repeat: 0,
      );
    } catch (_) {}
  }

  Future<void> _stopVibration() async {
    if (!_vibrating) return;
    _vibrating = false;
    try {
      await Vibration.cancel();
    } catch (_) {}
  }

  @override
  void dispose() {
    _bellController.dispose();
    _pulseController.dispose();
    _countdownTimer?.cancel();
    _ringtoneWatchdog?.cancel();
    _stopVibration();
    unawaited(BookingAlertNative.stopRinging());
    unawaited(SystemAudio.clearBookingAlertWindow());
    _ringtone.dispose();
    super.dispose();
  }

  Future<void> _expireAlert() async {
    _stopRingtone();
    _stopVibration();
    final alert = ref.read(bookingProvider).incomingAlert;
    final offerId = int.tryParse(alert?['offerId']?.toString() ?? '');
    await ref.read(bookingProvider.notifier).refreshExpiredOffer(offerId);
    if (mounted) context.go('/bookings');
  }

  Future<void> _accept() async {
    if (_isActing) return;
    setState(() => _isActing = true);
    _countdownTimer?.cancel();
    _stopRingtone();
    _stopVibration();
    final alert = ref.read(bookingProvider).incomingAlert;
    if (alert == null) return;
    final bookingId = int.tryParse(alert['bookingId']?.toString() ?? '');
    final offerId = int.tryParse(alert['offerId']?.toString() ?? '');
    if (bookingId == null) return;

    // Capture acceptance location — records where hero was when they confirmed
    double? lat, lng;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      lat = pos.latitude;
      lng = pos.longitude;
    } catch (_) {}

    try {
      final notifier = ref.read(bookingProvider.notifier);
      await notifier.acceptBooking(bookingId, offerId: offerId, lat: lat, lng: lng);
      if (!mounted) return;
      // A job that takes more than one person opens on the team screen, not
      // the list — see teamRouteIfNeeded.
      context.go(notifier.teamRouteIfNeeded(bookingId) ?? '/bookings');
    } catch (e) {
      if (!mounted) return;
      // Read the server's reason instead of guessing it from the exception's
      // text. Every refusal here is a 409, so "contains 409" used to tell a
      // hero whose offer simply went to someone faster that they already had
      // an active job and this booking was queued — neither of which was true.
      final String message;
      if (apiErrorCode(e) == 'BOOKING_ALREADY_TAKEN') {
        message = context.l10n.text('Another hero accepted this booking first.');
      } else {
        message = apiErrorMessage(
          e,
          fallback: context.l10n.text('Could not accept. Please try from My Bookings.'),
        );
      }
      ref.read(bookingProvider.notifier).clearAlert();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 4),
        ),
      );
      context.go('/bookings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final alert = ref.watch(bookingProvider).incomingAlert;
    if (alert == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.go('/bookings');
      });
      return const SizedBox.shrink();
    }

    // Use real service names; fall back to category name
    final serviceNames =
        alert['service'] as String? ??
        alert['serviceNames'] as String? ??
        alert['serviceCategory'] as String? ??
        'Service';
    final location = alert['safeArea']?.toString() ?? alert['cityName']?.toString() ?? '';
    final payable = alert['payout'] ?? alert['payableTotal'];
    final earning = payable != null
        ? '₹${double.tryParse(payable.toString())?.toStringAsFixed(0) ?? payable}'
        : '—';
    final progress = (_secondsLeft / _totalSeconds).clamp(0.0, 1.0).toDouble();
    final scheduled = DateTime.tryParse(alert['scheduledStartAt']?.toString() ?? '')?.toLocal();
    final etaMinutes = ((int.tryParse(alert['etaSeconds']?.toString() ?? '') ?? 0) / 60).ceil();
    final distanceKm = (int.tryParse(alert['distanceMeters']?.toString() ?? '') ?? 0) / 1000;
    final role = alert['role']?.toString() ?? 'PRIMARY';
    final requiredTeamCount = int.tryParse(alert['requiredTeamCount']?.toString() ?? '') ?? 1;
    final scheduleLabel = scheduled == null
        ? 'Scheduled time unavailable'
        : '${scheduled.day.toString().padLeft(2, '0')}/${scheduled.month.toString().padLeft(2, '0')} ${scheduled.hour.toString().padLeft(2, '0')}:${scheduled.minute.toString().padLeft(2, '0')} · $etaMinutes min · ${distanceKm.toStringAsFixed(1)} km';

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF5C2A78),
        body: SafeArea(
          // Scrolls, so a small phone or a large system font never pushes the
          // cards below the screen (an overflow stripe with them cut off).
          // On a phone with room it looks the same: the column starts at the
          // top and Accept stays under the title, no scrolling needed.
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Bell + title (compact)
                AnimatedBuilder(
                  animation: _bellController,
                  builder: (_, child) => Transform.rotate(
                    angle: (_bellController.value - 0.5) * 0.25,
                    child: child,
                  ),
                  child: const Text(
                    '🔔',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 44),
                  ),
                ),
                const SizedBox(height: 6),
                Text(context.l10n.text('New Booking!'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                Text(context.l10n.text('You have got a new booking.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.white70),
                ),
                Text(context.l10n.text('Accept it before it goes.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),

                const SizedBox(height: 12),

                _acceptButton(context),

                const SizedBox(height: 12),

                // Timer card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6D3A8A),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      const Text('⏳', style: TextStyle(fontSize: 20)),
                      Text(
                        '${_secondsLeft}s',
                        style: const TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                      Text(context.l10n.text('Time remainig to accept'),
                        style: TextStyle(fontSize: 11, color: Colors.white70),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF22C55E),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // Assigned pill
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF97316),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.circle, size: 7, color: Colors.white),
                        const SizedBox(width: 7),
                        Text(
                          'Offer role: $role · Team: $requiredTeamCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 10),

                // Service + Location in two compact rows
                _CompactCard(
                  icon: Icons.home_repair_service_outlined,
                  label: 'SERVICE TYPE',
                  value: serviceNames,
                ),
                const SizedBox(height: 8),
                _CompactCard(
                  icon: Icons.schedule_outlined,
                  label: 'SCHEDULE · ROUTE ETA · DISTANCE',
                  value: scheduleLabel,
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _CompactCard(icon: Icons.location_on_outlined, label: 'SAFE AREA', value: location),
                ],

                const SizedBox(height: 8),

                // Earning card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: context.jf.success,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.l10n.text('ESTIMATED EARNING'),
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            earning,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      const Text('💰', style: TextStyle(fontSize: 28)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Accept, at the top under the title: the first thing the hero sees, and
  /// in reach before they read anything else. Pulses to draw attention.
  Widget _acceptButton(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (_, child) => Transform.scale(
        scale: _isActing ? 1.0 : _pulseAnim.value,
        child: child,
      ),
      child: ElevatedButton(
        onPressed: _isActing ? null : _accept,
        style: ElevatedButton.styleFrom(
          backgroundColor: context.jf.success,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: _isActing
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.5,
                ),
              )
            : Text(context.l10n.text('Accept Booking'),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }
}

class _CompactCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _CompactCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 24, color: context.jf.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(label),
                  style: TextStyle(
                    fontSize: 10,
                    color: context.jf.textSecondary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
