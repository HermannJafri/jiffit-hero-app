import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vibration/vibration.dart';

import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../../../core/services/sound_cache_service.dart';
import '../../../core/theme.dart';
import '../../incentives/providers/incentive_provider.dart';
import '../providers/booking_provider.dart';

/// What the hero sees the moment the customer's online payment is confirmed.
///
/// A green tick that draws itself, the amount, and the sound set in the
/// dashboard (Settings → Hero → Payment Received Sound) — or a vibration when
/// none is set. The job is completed here without a tap: the server usually
/// has done it already (payment verified + after photo in), and asking again
/// is harmless. Then home on its own after a few seconds, or at once on OK.
///
/// It used to stop on a "Continue Service" button. JB-20261003-175454 was paid
/// and never completed because that last tap was never made.
class PaymentDoneView extends ConsumerStatefulWidget {
  final int bookingId;
  final double? amount;

  const PaymentDoneView({super.key, required this.bookingId, this.amount});

  @override
  ConsumerState<PaymentDoneView> createState() => _PaymentDoneViewState();
}

class _PaymentDoneViewState extends ConsumerState<PaymentDoneView>
    with SingleTickerProviderStateMixin {
  static const _homeAfterSeconds = 5;

  late final AnimationController _tick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  final AudioPlayer _player = AudioPlayer();
  Timer? _countdown;
  int _secondsLeft = _homeAfterSeconds;
  bool _completing = true;
  bool _completed = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tick.forward();
    unawaited(_celebrate());
    unawaited(_complete());
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _tick.dispose();
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _celebrate() async {
    HapticFeedback.heavyImpact();
    final path =
        await SoundCacheService.instance.getCachedPaymentReceivedSoundPath();
    try {
      if (path != null) {
        await _player.play(DeviceFileSource(path));
      } else if (await Vibration.hasVibrator()) {
        await Vibration.vibrate(pattern: [0, 120, 80, 220]);
      }
    } catch (_) {
      // A sound that cannot play is not worth an error on this screen.
    }
  }

  Future<void> _complete() async {
    setState(() {
      _completing = true;
      _error = null;
    });
    try {
      await ref.read(bookingProvider.notifier).completeService(widget.bookingId);
      if (!mounted) return;
      unawaited(ref.read(heroIncentiveProvider.notifier).load());
      setState(() {
        _completing = false;
        _completed = true;
      });
      _startCountdown();
    } catch (error) {
      if (!mounted) return;
      // The server's own reason when it gave one, so the hero (and whoever
      // they call) can see what is actually stopping the job.
      setState(() {
        _completing = false;
        _error = apiErrorMessage(
          error,
          fallback: 'The payment is in, but the job could not be completed. Try again.',
        );
      });
    }
  }

  void _startCountdown() {
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsLeft <= 1) {
        timer.cancel();
        _goHome();
        return;
      }
      setState(() => _secondsLeft -= 1);
    });
  }

  void _goHome() {
    _countdown?.cancel();
    if (mounted) context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final amount = widget.amount;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: AnimatedBuilder(
              animation: _tick,
              builder: (context, _) {
                final grow = Curves.elasticOut.transform(
                  (_tick.value / 0.6).clamp(0.0, 1.0),
                );
                final draw = Curves.easeOut.transform(
                  ((_tick.value - 0.35) / 0.65).clamp(0.0, 1.0),
                );
                return Transform.scale(
                  scale: 0.4 + 0.6 * grow,
                  child: SizedBox.square(
                    dimension: 132,
                    child: CustomPaint(
                      painter: _TickPainter(
                        progress: draw,
                        fill: context.jf.success,
                        ring: context.jf.successSoft,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          Text(
            l10n.text('Payment received'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.jf.success,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (amount != null) ...[
            const SizedBox(height: 6),
            Text(
              '₹${amount.toStringAsFixed(amount == amount.roundToDouble() ? 0 : 2)} · UPI',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.jf.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (_completing)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  l10n.text('Completing the job…'),
                  style: TextStyle(color: context.jf.textSecondary),
                ),
              ],
            )
          else if (_completed)
            Text(
              '${l10n.text('Job completed')} · ${l10n.text('Going home in')} $_secondsLeft s',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.textSecondary),
            )
          else if (_error != null)
            Text(
              l10n.text(_error!),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.danger),
            ),
          const SizedBox(height: 24),
          if (_error != null)
            ElevatedButton(
              key: const Key('payment-done-retry-button'),
              onPressed: _complete,
              child: Text(l10n.text('Complete job')),
            )
          else
            ElevatedButton(
              key: const Key('payment-done-ok-button'),
              onPressed: _completed ? _goHome : null,
              child: Text(l10n.text('OK')),
            ),
        ],
      ),
    );
  }
}

/// A filled circle with a white tick that draws itself as [progress] goes 0→1.
class _TickPainter extends CustomPainter {
  final double progress;
  final Color fill;
  final Color ring;

  _TickPainter({required this.progress, required this.fill, required this.ring});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = ring);
    canvas.drawCircle(center, radius * 0.78, Paint()..color = fill);
    if (progress <= 0) return;

    final a = Offset(size.width * 0.30, size.height * 0.52);
    final b = Offset(size.width * 0.44, size.height * 0.66);
    final c = Offset(size.width * 0.72, size.height * 0.38);
    final first = (a - b).distance;
    final second = (c - b).distance;
    final drawn = (first + second) * progress;
    final path = Path()..moveTo(a.dx, a.dy);
    if (drawn <= first) {
      final p = Offset.lerp(a, b, drawn / first)!;
      path.lineTo(p.dx, p.dy);
    } else {
      path.lineTo(b.dx, b.dy);
      final p = Offset.lerp(b, c, math.min(1, (drawn - first) / second))!;
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.shortestSide * 0.08
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.progress != progress || old.fill != fill || old.ring != ring;
}
