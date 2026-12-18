import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../core/app_access_status.dart';
import '../../../core/system_audio.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';

class PermissionGateScreen extends StatefulWidget {
  /// Where to navigate once every required permission is granted.
  /// Defaults to '/' (splash re-evaluates routing).
  final String redirectTo;
  const PermissionGateScreen({super.key, this.redirectTo = '/'});

  @override
  State<PermissionGateScreen> createState() => _PermissionGateScreenState();
}

class _PermissionGateScreenState extends State<PermissionGateScreen>
    with WidgetsBindingObserver {
  late AppAccessStatus _statuses;
  final AudioPlayer _accessWarningPlayer = AudioPlayer();
  Timer? _warningWatchdog;
  StreamSubscription<void>? _audioAccessSub;
  bool _checking = true;
  bool _warningActive = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _statuses = AppAccessStatus.unknown();
    _audioAccessSub = SystemAudio.audioAccessChanges.listen((_) {
      unawaited(_refresh());
    });
    _refresh();
  }

  @override
  void dispose() {
    unawaited(_stopAccessWarning());
    _audioAccessSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _accessWarningPlayer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-check when user returns from Settings
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    setState(() => _checking = true);
    final s = await AppAccessStatus.fetch();
    if (!mounted) return;
    setState(() {
      _statuses = s;
      _checking = false;
    });
    await _syncAccessWarning(s);
    if (s.allOk) {
      // Tiny delay so the user sees green ticks before navigating
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) context.go(widget.redirectTo);
    }
  }

  Future<void> _syncAccessWarning(AppAccessStatus status) async {
    if (status.allOk) {
      await _stopAccessWarning();
    } else {
      await _startAccessWarning();
    }
  }

  Future<void> _startAccessWarning() async {
    if (_warningActive) return;
    _warningActive = true;
    try {
      await _accessWarningPlayer.setAudioContext(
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
      await _accessWarningPlayer.setReleaseMode(ReleaseMode.loop);
      await _accessWarningPlayer.setVolume(1.0);
      await _accessWarningPlayer.play(AssetSource('sounds/access_warning.mp3'));
    } catch (_) {}

    _warningWatchdog?.cancel();
    _warningWatchdog = Timer.periodic(const Duration(seconds: 2), (
      timer,
    ) async {
      if (!_warningActive || !mounted || _statuses.allOk) {
        timer.cancel();
        return;
      }
      if (_accessWarningPlayer.state != PlayerState.playing) {
        try {
          await _accessWarningPlayer.setReleaseMode(ReleaseMode.loop);
          await _accessWarningPlayer.setVolume(1.0);
          await _accessWarningPlayer.play(
            AssetSource('sounds/access_warning.mp3'),
          );
        } catch (_) {}
      }
    });
  }

  Future<void> _stopAccessWarning() async {
    _warningActive = false;
    _warningWatchdog?.cancel();
    _warningWatchdog = null;
    try {
      await _accessWarningPlayer.stop();
    } catch (_) {}
  }

  Future<void> _requestCamera() async {
    final st = await Permission.camera.request();
    if (st.isPermanentlyDenied) await openAppSettings();
    await _refresh();
  }

  Future<void> _requestLocation() async {
    final st = await Permission.locationWhenInUse.request();
    if (st.isPermanentlyDenied) await openAppSettings();
    await _refresh();
  }

  Future<void> _openLocationSettings() async {
    await AppSettings.openAppSettings(type: AppSettingsType.location);
  }

  Future<void> _requestNotification() async {
    final st = await Permission.notification.request();
    if (st.isPermanentlyDenied) await openAppSettings();
    final current = await AppAccessStatus.fetch();
    if (current.notification != true) {
      await AppSettings.openAppSettings(type: AppSettingsType.notification);
    }
    await _refresh();
  }

  Future<void> _openSoundSettings() async {
    await AppSettings.openAppSettings(type: AppSettingsType.sound);
  }

  Future<void> _openFullScreenAlertSettings() async {
    await SystemAudio.openFullScreenIntentSettings();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop) await SystemNavigator.pop();
      },
      child: Scaffold(
        backgroundColor: context.jf.bg,
        body: SafeArea(
          child: _checking && _statuses.allUnknown
              ? Center(child: CircularProgressIndicator(color: context.jf.brand))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  children: [
                    Icon(Icons.shield_outlined, size: 56, color: context.jf.brand),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(context.l10n.text('Permissions Required'),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: context.jf.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        context.l10n.text(
                          'Jiffit Hero needs these to alert you about bookings, verify hub attendance, and let you complete jobs.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: context.jf.textSecondary),
                      ),
                    ),
                    const SizedBox(height: 24),

                    _PermissionTile(
                      icon: Icons.camera_alt_outlined,
                      title: 'Camera',
                      subtitle: 'Take selfies for hub attendance & job photos',
                      ok: _statuses.camera,
                      onAction: _requestCamera,
                    ),
                    _PermissionTile(
                      icon: Icons.location_on_outlined,
                      title: 'Location Permission',
                      subtitle: 'Required to verify hub check-in & track jobs',
                      ok: _statuses.location,
                      onAction: _requestLocation,
                    ),
                    _PermissionTile(
                      icon: Icons.gps_fixed,
                      title: 'Location Services (GPS)',
                      subtitle: 'Turn on device location (GPS) in settings',
                      ok: _statuses.locationService,
                      actionLabel: 'Open Settings',
                      onAction: _openLocationSettings,
                    ),
                    _PermissionTile(
                      icon: Icons.notifications_active_outlined,
                      title: 'Notifications',
                      subtitle:
                          'Booking alert notifications must be enabled with sound',
                      ok: _statuses.notification,
                      onAction: _requestNotification,
                    ),
                    _PermissionTile(
                      icon: Icons.volume_up_outlined,
                      title: 'Phone Sound',
                      subtitle:
                          'Phone must be on ring mode with sound volume above zero',
                      ok: _statuses.ringerOk,
                      actionLabel: 'Open Sound Settings',
                      onAction: _openSoundSettings,
                    ),
                    _PermissionTile(
                      icon: Icons.call_received_outlined,
                      title: 'Full-screen Booking Alerts',
                      subtitle:
                          'Allow Jiffit to open the booking screen over lock screen',
                      ok: _statuses.fullScreenAlerts,
                      actionLabel: 'Open Alert Settings',
                      onAction: _openFullScreenAlertSettings,
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(context.l10n.text(_checking ? 'Checking…' : 'Re-check')),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: context.jf.brandFill,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    if (!_statuses.allOk) ...[
                      const SizedBox(height: 14),
                      Center(
                        child: Text(context.l10n.text('Grant all permissions to continue'),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.red.shade400,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool? ok; // null = unknown / checking
  final String actionLabel;
  final Future<void> Function() onAction;

  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.onAction,
    this.actionLabel = 'Grant',
  });

  @override
  Widget build(BuildContext context) {
    final granted = ok == true;
    final unknown = ok == null;
    final color = granted
        ? context.jf.success
        : unknown
        ? Colors.grey
        : context.jf.danger;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: granted
              ? context.jf.success.withValues(alpha: 0.4)
              : context.jf.divider,
          width: granted ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.text(title),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: context.jf.textPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      granted ? Icons.check_circle : Icons.cancel,
                      size: 18,
                      color: color,
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n.text(subtitle),
                  style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                ),
                if (!granted) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      onPressed: onAction,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.jf.brand,
                        side: BorderSide(color: context.jf.brand),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        context.l10n.text(actionLabel),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
