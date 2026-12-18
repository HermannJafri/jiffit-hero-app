import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/services/sound_cache_service.dart';
import '../../../core/theme.dart';
import '../models/booking_model.dart';
import '../providers/booking_provider.dart';
import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../utils/photo_location.dart';

class CompleteTaskScreen extends ConsumerStatefulWidget {
  final int bookingId;
  const CompleteTaskScreen({super.key, required this.bookingId});

  @override
  ConsumerState<CompleteTaskScreen> createState() => _CompleteTaskScreenState();
}

class _CompleteTaskScreenState extends ConsumerState<CompleteTaskScreen>
    with TickerProviderStateMixin {
  static const _endWarningSeconds = 10 * 60;
  int _totalSeconds = 7200;
  int _secondsLeft = 7200;
  Timer? _timer;
  StreamSubscription<void>? _endSoundCompleteSub;
  final AudioPlayer _endWarningPlayer = AudioPlayer();
  final _notesController = TextEditingController();
  final bool _completing = false;
  bool _endWarningPlayed = false;
  bool _overrunWarningPlayed = false;
  bool _endWarningActive = false;
  bool _timerConfigured = false;
  int _endWarningLoops = 0;

  /// When the server recorded the hero starting work, which is what the
  /// countdown is measured against. Null when the booking has no recorded
  /// start — then the timer falls back to counting from when this screen
  /// opened, which is all there is to go on.
  DateTime? _workStartedAt;
  DateTime? _screenOpenedAt;

  /// Seconds left, worked out from wall-clock rather than held as a running
  /// total. Never negative: overrun is shown by the screen, not by the number
  /// going below zero.
  int _remainingSeconds() {
    final startedAt = _workStartedAt ?? _screenOpenedAt;
    if (startedAt == null) return _totalSeconds;
    final elapsed = DateTime.now().difference(startedAt).inSeconds;
    final left = _totalSeconds - elapsed;
    return left > 0 ? left : 0;
  }

  // After photo
  XFile? _afterPhotoFile;
  String? _afterPhotoUrl;
  bool _uploadingPhoto = false;

  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;
  late final AnimationController _shineCtrl;
  bool _btnPressed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_timerConfigured) return;
      // Recomputed from the start time every tick rather than decremented.
      // A decrementing counter only moves while this screen is alive, so it
      // stood still whenever the app was backgrounded and started over
      // whenever it was killed.
      final next = _remainingSeconds();
      if (next == _secondsLeft) return;
      final previous = _secondsLeft;
      setState(() => _secondsLeft = next);
      if (previous > 299 && next <= 299) _pulseCtrl.repeat(reverse: true);
      if (previous > _endWarningSeconds &&
          next <= _endWarningSeconds &&
          !_endWarningPlayed) {
        unawaited(_playEndWarning());
      }
      if (previous > 0 && next <= 0 && !_overrunWarningPlayed) {
        unawaited(_playOverrunWarning());
      }
    });

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _pulseAnim = Tween<double>(
      begin: 1.0,
      end: 1.025,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    )..repeat();

    // If after photo was already uploaded in a previous session, pick it up
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final bookings = ref.read(bookingProvider).bookings;
      try {
        final booking = bookings.firstWhere((b) => b.id == widget.bookingId);
        if (booking.afterPhotoUrl != null && mounted) {
          setState(() => _afterPhotoUrl = booking.afterPhotoUrl);
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _endSoundCompleteSub?.cancel();
    _endWarningPlayer.dispose();
    _pulseCtrl.dispose();
    _shineCtrl.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String get _timerLabel {
    final m = _secondsLeft ~/ 60;
    final s = _secondsLeft % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _playEndWarning() async {
    await _playWarningSound(markEndWarning: true);
  }

  Future<void> _playWarningSound({required bool markEndWarning}) async {
    if (markEndWarning) {
      if (_endWarningPlayed) return;
      _endWarningPlayed = true;
    }
    _endWarningLoops = 0;
    if (mounted) setState(() => _endWarningActive = true);

    final cachedEndPath =
        await SoundCacheService.instance.getCachedBookingEndSoundPath();
    final endSource = cachedEndPath != null
        ? DeviceFileSource(cachedEndPath)
        : AssetSource('sounds/booking_end.mp3') as Source;

    await _endSoundCompleteSub?.cancel();
    _endSoundCompleteSub = _endWarningPlayer.onPlayerComplete.listen((_) async {
      _endWarningLoops++;
      if (!_endWarningActive || _endWarningLoops >= 2) {
        if (mounted) setState(() => _endWarningActive = false);
        return;
      }
      await _endWarningPlayer.play(endSource);
    });

    await _endWarningPlayer.setReleaseMode(ReleaseMode.stop);
    await _endWarningPlayer.play(endSource);
  }

  Future<void> _playOverrunWarning() async {
    if (_overrunWarningPlayed) return;
    _overrunWarningPlayed = true;
    await _playOvertimeWarningSound();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.text('Taking more time than expected')),
        content: Text(context.l10n.text('This job has crossed the expected service duration. Please finish carefully and complete the task when work is done.'),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              _stopEndWarning();
              Navigator.pop(ctx);
            },
            child: Text(context.l10n.text('OK')),
          ),
        ],
      ),
    );
  }

  Future<void> _playOvertimeWarningSound() async {
    await _endSoundCompleteSub?.cancel();
    _endSoundCompleteSub = null;
    if (mounted) setState(() => _endWarningActive = true);

    try {
      await _endWarningPlayer.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.alarm,
            audioFocus: AndroidAudioFocus.gain,
          ),
        ),
      );
      await _endWarningPlayer.setReleaseMode(ReleaseMode.stop);
      await _endWarningPlayer.setVolume(1.0);
      final cachedOvertimePath =
          await SoundCacheService.instance.getCachedOvertimeWarningSoundPath();
      final overtimeSource = cachedOvertimePath != null
          ? DeviceFileSource(cachedOvertimePath)
          : AssetSource('sounds/overtime_warning.mp3') as Source;
      await _endWarningPlayer.play(overtimeSource);
    } catch (_) {}
  }

  Future<void> _stopEndWarning() async {
    await _endSoundCompleteSub?.cancel();
    _endSoundCompleteSub = null;
    await _endWarningPlayer.stop();
    if (mounted) setState(() => _endWarningActive = false);
  }

  /// The after photo, straight from the camera.
  ///
  /// No gallery: this picture is the evidence that the work was actually
  /// done. A file already on the phone evidences nothing, and offering it as
  /// a choice invites the shortcut the photo exists to close.
  Future<void> _captureAfterPhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (file == null || !mounted) return;

    setState(() {
      _afterPhotoFile = file;
      _uploadingPhoto = true;
      _afterPhotoUrl = null;
    });

    try {
      final res = await uploadJobPhoto(
        dio,
        APIEndpoints.bookingAfterPhoto(widget.bookingId),
        file.path,
        'after.jpg',
      );
      final url = res.data['data']['url'] as String;
      if (mounted) setState(() => _afterPhotoUrl = url);
    } catch (e) {
      if (mounted) {
        setState(() {
          _afterPhotoFile = null;
          _afterPhotoUrl = null;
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
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<void> _complete(BookingModel booking) async {
    if (_completing) return;
    // The lead, or their partner standing in while the lead's phone is off.
    if (!booking.capabilities.canCompleteBooking) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('Only the assigned hero can complete this booking')),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (_afterPhotoUrl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.text('Please upload the after photo first')),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    context.push('/payment/${booking.id}');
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
        body: Center(child: CircularProgressIndicator(color: context.jf.brand)),
      );
    }

    if (!_timerConfigured) {
      final durationSeconds = booking.serviceDurationMinutes * 60;
      _totalSeconds = durationSeconds > 0 ? durationSeconds : 7200;
      // Measured from when the server recorded the start, not from the moment
      // this screen happened to open. The countdown used to live only in
      // memory, so clearing the app from recents handed the hero a fresh full
      // duration however long they had already been working.
      _workStartedAt = booking.startOtpVerifiedAt?.toLocal();
      _screenOpenedAt ??= DateTime.now();
      _secondsLeft = _remainingSeconds();
      _timerConfigured = true;
    }

    final progress = _totalSeconds > 0 ? _secondsLeft / _totalSeconds : 0.0;
    final photoReady = _afterPhotoUrl != null;
    final isAssignedHero = booking.capabilities.canCompleteBooking;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: context.jf.bg,
        body: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.l10n.text('Complete Task'),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: context.jf.textPrimary,
                        ),
                      ),
                      Text(
                        'Order ID: ${booking.bookingNo}',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.jf.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Timer card
                      AnimatedBuilder(
                        animation: _pulseAnim,
                        builder: (_, child) => Transform.scale(
                          scale: _secondsLeft < 300 ? _pulseAnim.value : 1.0,
                          child: child,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 20,
                          ),
                          decoration: BoxDecoration(
                            color: context.jf.brandFill,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              const Text('⏳', style: TextStyle(fontSize: 28)),
                              const SizedBox(height: 8),
                              Text(
                                _timerLabel,
                                style: const TextStyle(
                                  fontSize: 52,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(context.l10n.text('Time remaining to Complete'),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.white70,
                                ),
                              ),
                              if (_endWarningActive) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _stopEndWarning,
                                  icon: const Icon(Icons.volume_off, size: 16),
                                  label: Text(context.l10n.text('Stop Reminder')),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor: Colors.transparent,
                                    side: const BorderSide(
                                      color: Colors.white70,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 8,
                                  backgroundColor: Colors.white24,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Color(0xFF22C55E),
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // ── After photo ────────────────────────────────────
                      Row(
                        children: [
                          Text(context.l10n.text('After Photo'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: context.jf.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(context.l10n.text('Required'),
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.red,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(context.l10n.text('Take a photo after completing the work'),
                        style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
                      ),
                      const SizedBox(height: 12),

                      GestureDetector(
                        onTap: _uploadingPhoto ? null : _captureAfterPhoto,
                        child: Container(
                          width: double.infinity,
                          height: 160,
                          decoration: BoxDecoration(
                            color: photoReady
                                ? Colors.transparent
                                : context.jf.brand.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: photoReady
                                  ? context.jf.success
                                  : context.jf.brand.withValues(alpha: 0.3),
                              width: photoReady ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _uploadingPhoto
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircularProgressIndicator(
                                        color: context.jf.brand,
                                        strokeWidth: 2.5,
                                      ),
                                      SizedBox(height: 10),
                                      Text(context.l10n.text('Uploading…'),
                                        style: TextStyle(
                                          color: context.jf.textSecondary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : _afterPhotoFile != null
                              ? Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(_afterPhotoFile!.path),
                                      fit: BoxFit.cover,
                                    ),
                                    if (photoReady)
                                      Positioned(
                                        top: 8,
                                        right: 8,
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: context.jf.success,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 16,
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      bottom: 8,
                                      right: 8,
                                      child: GestureDetector(
                                        onTap: _captureAfterPhoto,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black54,
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.refresh,
                                                color: Colors.white,
                                                size: 14,
                                              ),
                                              SizedBox(width: 4),
                                              Text(context.l10n.text('Retake'),
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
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
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.camera_alt_outlined,
                                      size: 40,
                                      color: context.jf.brand.withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(context.l10n.text('Tap to take after photo'),
                                      style: TextStyle(
                                        color: context.jf.brand.withValues(alpha: 0.8),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),

                      if (photoReady) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle,
                              color: context.jf.success,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(context.l10n.text('Photo uploaded successfully'),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.jf.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],

                      const SizedBox(height: 24),

                      // Notes
                      Text(context.l10n.text('Additional Notes (Optional)'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: context.jf.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),

                      TextField(
                        controller: _notesController,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: context.l10n.text('Add any notes about the service…'),
                          hintStyle: TextStyle(
                            color: context.jf.textSecondary,
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: context.jf.divider),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: context.jf.divider),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: context.jf.brand, width: 1.5),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Task summary
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: context.jf.surfaceAlt,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.l10n.text('Task Summary'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: context.jf.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            _SummaryRow('Customer:', booking.customerName),
                            _SummaryRow('Service:', booking.serviceLabel),
                            _SummaryRow('Order ID:', booking.bookingNo),
                            _SummaryRow(
                              'Payment:',
                              booking.advancePaid > 0
                                  ? '₹${booking.amountDue.toStringAsFixed(0)} to collect (₹${booking.advancePaid.toStringAsFixed(0)} advance paid)'
                                  : '₹${booking.payableTotal.toStringAsFixed(0)}',
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Complete Task button
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: isAssignedHero
                    ? Listener(
                        onPointerDown: (_) {
                          if (!_completing) setState(() => _btnPressed = true);
                        },
                        onPointerUp: (_) => setState(() => _btnPressed = false),
                        onPointerCancel: (_) =>
                            setState(() => _btnPressed = false),
                        child: AnimatedScale(
                          scale: _btnPressed ? 0.97 : 1.0,
                          duration: const Duration(milliseconds: 80),
                          curve: Curves.easeOut,
                          child: Stack(
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed:
                                      (_completing ||
                                          !photoReady ||
                                          _uploadingPhoto)
                                      ? null
                                      : () => _complete(booking!),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: photoReady
                                        ? context.jf.brand
                                        : Colors.grey,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(
                                      double.infinity,
                                      56,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: _completing
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : Text(context.l10n.text(photoReady
                                              ? 'Collect Payment & Complete'
                                              : 'Upload After Photo First'),
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                              if (!_completing && photoReady)
                                Positioned.fill(
                                  child: IgnorePointer(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: AnimatedBuilder(
                                        animation: _shineCtrl,
                                        builder: (_, _) {
                                          final t = _shineCtrl.value;
                                          final cx = t < 0.4
                                              ? -1.5 + (t / 0.4) * 3.0
                                              : 3.0;
                                          return Container(
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment(cx - 0.5, 0),
                                                end: Alignment(cx + 0.5, 0),
                                                colors: [
                                                  Colors.white.withValues(
                                                    alpha: 0,
                                                  ),
                                                  Colors.white.withValues(
                                                    alpha: 0.28,
                                                  ),
                                                  Colors.white.withValues(
                                                    alpha: 0,
                                                  ),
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
                      )
                    : Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text(context.l10n.text('Only the assigned hero can complete this booking'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: context.jf.textSecondary, fontSize: 13),
                        ),
                      ),
              ),
            ],
          ),
        ),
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
