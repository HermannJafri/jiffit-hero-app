import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api_error.dart';
import '../../../core/theme.dart';
import '../../../core/time_window.dart';
import '../../app_settings/app_settings_provider.dart' hide unawaited;
import '../../../core/app_language.dart';
import '../break_api.dart';
import '../../../core/widgets/fill_scroll_view.dart';

const Color _kLunchPurple = Color(0xFF5C2A78);

String _formatWindow(String from, String to) => '$from – $to';

/// Start screen — big orange button on purple.
///
/// The break itself lives on the server. Opening this while one is already
/// running (the app was closed mid-break) goes straight back to its countdown
/// instead of offering a fresh one.
class LunchBreakStartScreen extends ConsumerStatefulWidget {
  const LunchBreakStartScreen({super.key});

  @override
  ConsumerState<LunchBreakStartScreen> createState() => _LunchBreakStartScreenState();
}

class _LunchBreakStartScreenState extends ConsumerState<LunchBreakStartScreen> {
  BreakStatus? _status;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final status = await fetchBreakStatus();
      if (!mounted) return;
      if (status.active != null) {
        context.pushReplacement('/break/lunch/active');
        return;
      }
      setState(() => _status = status);
    } catch (_) {
      // Offline: the screen still shows the window from settings, and Start
      // asks the server again anyway.
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await startLunchBreak();
      if (!mounted) return;
      context.pushReplacement('/break/lunch/active');
    } catch (error) {
      if (!mounted) return;
      final code = apiErrorCode(error);
      final title = switch (code) {
        'LUNCH_WINDOW_OVER' => '⏰ Lunch time is over',
        'LUNCH_TOO_EARLY' => '🍽️ Too early for lunch',
        'LUNCH_ALREADY_TAKEN' => '🍽️ Lunch already taken',
        _ => '⏰ Lunch not allowed right now',
      };
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.l10n.text(title)),
          content: Text(apiErrorMessage(error, fallback: 'Could not start the break. Please try again.')),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(context.l10n.text('OK'))),
          ],
        ),
      );
      unawaited(_load());
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = ref.watch(appSettingsProvider).lunch;
    final rules = _status?.lunch;
    final from = rules?.allowedFromTime ?? fallback.allowedFromTime;
    final to = rules?.allowedToTime ?? fallback.allowedToTime;
    final minutes = rules?.durationMinutes ?? fallback.durationMinutes;
    final taken = _status?.lunchTakenToday ?? false;
    final inWindow =
        (isNowInWindow(from, to) || (_status?.lateLunchAllowed ?? false)) && !taken;

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        title: Text(context.l10n.text('Lunch Break'), style: TextStyle(fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: Container(
        color: _kLunchPurple,
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: context.jf.outline.withAlpha(31),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'Allowed window: ${_formatWindow(from, to)}  ·  $minutes min',
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 24),
            Material(
              color: inWindow ? const Color(0xFFEA580C) : Colors.white24,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _starting ? null : _start,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 24),
                  child: _starting
                      ? const SizedBox(
                          width: 32,
                          height: 32,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
                        )
                      : Text(
                          context.l10n.text(taken ? 'Lunch taken' : inWindow ? 'Start' : 'Not in window'),
                          style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800),
                        ),
                ),
              ),
            ),
            if (!inWindow) ...[
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  context.l10n.text(taken ? "You have had today's lunch break" : 'Tap to see why'),
                  style: TextStyle(color: Colors.white.withAlpha(180), fontSize: 13),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Active timer screen — countdown to the end the server recorded.
///
/// Nothing is counted here. Each tick works out what is left from the break's
/// end time, on the server's clock, so the timer is right after the app is
/// backgrounded, killed or reopened, and on a phone whose clock is off.
class LunchBreakActiveScreen extends ConsumerStatefulWidget {
  const LunchBreakActiveScreen({super.key});

  @override
  ConsumerState<LunchBreakActiveScreen> createState() => _LunchBreakActiveScreenState();
}

class _LunchBreakActiveScreenState extends ConsumerState<LunchBreakActiveScreen> {
  Timer? _timer;
  BreakStatus? _status;
  Duration _left = Duration.zero;
  bool _finishing = false;
  bool _closed = false;
  bool _reloading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  Future<void> _load() async {
    try {
      final status = await fetchBreakStatus();
      if (!mounted) return;
      if (status.active == null) {
        // Ended while the app was shut, or never started.
        _leave("Break finished. Back to work!");
        return;
      }
      setState(() {
        _status = status;
        _left = status.remaining();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(error, fallback: 'Could not load your break.'))),
      );
    }
  }

  void _tick() {
    final status = _status;
    if (!mounted || status == null || _closed) return;
    final left = status.remaining();
    if (left != _left) setState(() => _left = left);
    // Time is up: ask the server, which closes the break, then leave. Once
    // at a time, so a slow network does not stack a request per second.
    if (left == Duration.zero && !_reloading) {
      _reloading = true;
      unawaited(_load().whenComplete(() => _reloading = false));
    }
  }

  Future<void> _finish() async {
    if (_finishing) return;
    setState(() => _finishing = true);
    try {
      await finishBreak();
      _leave("Break finished. Back to work!");
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(error, fallback: 'Could not finish the break. Please try again.'))),
      );
    } finally {
      if (mounted) setState(() => _finishing = false);
    }
  }

  void _leave(String note) {
    if (!mounted || _closed) return;
    _closed = true;
    _timer?.cancel();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.text(note)), backgroundColor: Colors.green),
    );
    context.go('/home');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _format(Duration d) {
    final s = d.inSeconds;
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final total = _status?.active?.total ?? Duration.zero;
    final progress = total.inSeconds == 0 ? 0.0 : _left.inSeconds / total.inSeconds;
    return Scaffold(
      backgroundColor: _kLunchPurple,
      body: SafeArea(
        child: FillScrollView(
          child: Column(
          children: [
            const SizedBox(height: 60),
            Text(context.l10n.text('Lunch Break'),
                style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            Text(context.l10n.text('Take a break & relax'),
                style: TextStyle(color: Colors.white70, fontSize: 18)),
            const SizedBox(height: 40),
            const Text('🍽️', style: TextStyle(fontSize: 80)),
            const SizedBox(height: 40),
            _status == null
                ? const SizedBox(
                    height: 76,
                    child: Center(child: CircularProgressIndicator(color: Colors.white)),
                  )
                : Text(_format(_left),
                    style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 60),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  minHeight: 8,
                  color: const Color(0xFF22C55E),
                  backgroundColor: Colors.white24,
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(bottom: 60),
              child: Material(
                color: context.jf.surface,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _finishing ? null : _finish,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 18),
                    child: _finishing
                        ? const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3))
                        : Text(context.l10n.text('Finish'),
                            style: TextStyle(color: Colors.black, fontSize: 24, fontWeight: FontWeight.w800)),
                  ),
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
