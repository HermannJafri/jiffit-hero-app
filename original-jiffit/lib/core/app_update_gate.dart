import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../features/app_settings/app_settings_provider.dart';
import 'app_language.dart';
import 'theme.dart';

/// Holds a hero on an update screen when their build is too old to work.
///
/// A release sometimes needs the app and the backend to agree — a new field, a
/// new rule about starting a job. An old build against a new backend does not
/// announce that: the hero taps a button and nothing happens, or a job will not
/// start, while they are standing at a customer's door with no idea why. The
/// floor is `heroApp.minBuildNumber`, set from the dashboard and normally 0,
/// which blocks nobody.
///
/// Nothing is signed out. Updating from the store keeps the app's storage, so
/// the tokens survive and the hero comes back to the same session — that is the
/// whole reason this screen does not clear anything, not even on the way past.
class AppUpdateGate extends ConsumerStatefulWidget {
  final Widget child;
  const AppUpdateGate({super.key, required this.child});

  @override
  ConsumerState<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends ConsumerState<AppUpdateGate> {
  int? _buildNumber;

  @override
  void initState() {
    super.initState();
    _readBuildNumber();
  }

  /// The real build number from the package, not a constant kept by hand.
  ///
  /// A number that has to be edited alongside pubspec drifts, and a stale one
  /// here locks working heroes out of a working app.
  Future<void> _readBuildNumber() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final parsed = int.tryParse(info.buildNumber);
      if (mounted) setState(() => _buildNumber = parsed);
    } catch (_) {
      // Unknown build: let the hero through. Guessing they are out of date and
      // blocking them is the worse mistake of the two.
      if (mounted) setState(() => _buildNumber = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final minBuild = settings.heroApp.minBuildNumber;
    final current = _buildNumber;

    final mustUpdate = current != null && minBuild > 0 && current < minBuild;
    if (!mustUpdate) return widget.child;

    return _UpdateRequiredScreen(
      message: settings.heroApp.updateMessage,
      storeUrl: settings.heroApp.storeUrl,
    );
  }
}

class _UpdateRequiredScreen extends StatelessWidget {
  final String message;
  final String storeUrl;
  const _UpdateRequiredScreen({required this.message, required this.storeUrl});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: context.jf.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.system_update, size: 72, color: context.jf.brand),
                const SizedBox(height: 20),
                Text(
                  l10n.text('Update the app to carry on'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: context.jf.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.text(message),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
                ),
                const SizedBox(height: 8),
                // Said plainly, because it is the thing a hero worries about.
                Text(
                  l10n.text('You stay signed in — your jobs and earnings are safe.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
                const SizedBox(height: 26),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => launchUrl(
                      Uri.parse(storeUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.jf.brand,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l10n.text('Update now'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
