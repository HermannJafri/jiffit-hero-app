import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app_access_status.dart';
import 'router.dart';
import 'system_audio.dart';

class AppAccessGuard extends StatefulWidget {
  final Widget child;
  const AppAccessGuard({super.key, required this.child});

  @override
  State<AppAccessGuard> createState() => _AppAccessGuardState();
}

class _AppAccessGuardState extends State<AppAccessGuard>
    with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<void>? _audioAccessSub;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
    _audioAccessSub = SystemAudio.audioAccessChanges.listen((_) {
      unawaited(_check());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _audioAccessSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_check());
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    _checking = true;
    try {
      final status = await AppAccessStatus.fetch();
      if (!mounted || status.allOk) return;

      final path = appRouter.routeInformationProvider.value.uri.path;
      // The splash ('/') runs this same check itself once the session has
      // loaded and sends the hero to /permissions then. Redirecting from here
      // cut the offer poster off the moment it appeared on a fresh install.
      if (path != '/permissions' && path != '/') {
        appRouter.go('/permissions');
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
