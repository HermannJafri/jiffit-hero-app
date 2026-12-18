import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_language.dart';
import '../break_api.dart';

/// "Lunch break · 12:40 left" on Home while a break is running.
///
/// A break now lives on the server, so it can be running when the app opens
/// cold on Home. Without this the hero would have to find their way back
/// through Take Break to see it; with it, one tap returns to the countdown.
/// Shows nothing when no break is running or the server cannot be reached.
class RunningBreakBanner extends StatefulWidget {
  const RunningBreakBanner({super.key});

  @override
  State<RunningBreakBanner> createState() => _RunningBreakBannerState();
}

class _RunningBreakBannerState extends State<RunningBreakBanner> with WidgetsBindingObserver {
  BreakStatus? _status;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _status?.active == null) return;
      if (_status!.remaining() == Duration.zero) {
        setState(() => _status = null);
        return;
      }
      setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final status = await fetchBreakStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Quietly nothing: a banner that cannot be shown is not worth an error.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || status.active == null) return const SizedBox.shrink();
    final left = status.remaining();
    final mm = (left.inSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (left.inSeconds % 60).toString().padLeft(2, '0');

    return GestureDetector(
      onTap: () async {
        await context.push('/break/lunch/active');
        unawaited(_load());
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF5C2A78),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Text('🍽️', style: TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.l10n.text('Lunch break running'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
            Text(
              '$mm:$ss',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: Colors.white),
          ],
        ),
      ),
    );
  }
}
