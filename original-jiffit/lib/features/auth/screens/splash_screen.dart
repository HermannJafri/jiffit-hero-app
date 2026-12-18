import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/app_access_status.dart';
import '../../../core/services/splash_poster_cache.dart';
import '../../app_settings/app_settings_provider.dart';
import '../../bookings/providers/booking_provider.dart';
import '../providers/auth_provider.dart';
import '../models/hero_auth_outcome.dart';

/// The Brahmastra offer poster (Oct 2026), built into the app. It loops by
/// design — the wheels spin and the notes fall — so it is shown with an Image,
/// which loops it. The office can replace it from the dashboard (Settings →
/// Splash screens); this is what shows when it has not, or the replacement is
/// not on the phone yet.
const _poster = 'assets/images/brand/splash-brahmastra-hero.webp';

/// The poster's average edge yellow, shown before the first frame decodes.
/// The native launch screens (splash_field on Android, LaunchScreen.storyboard
/// on iOS) use it too, so opening the app goes straight to it.
const _posterField = Color(0xFFF5BC3E);

/// The poster's edges run through sunburst rays, deeper yellow at the top and
/// bottom and lighter through the middle; any band the fit leaves follows
/// that, so it reads as the poster continuing rather than a border.
const _bandGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFF1A814), Color(0xFFF9C656), Color(0xFFF0A50E)],
);

/// One full loop of the poster, counted from when it is first on screen, so
/// a fast session check does not cut it off.
const _posterLoop = Duration(seconds: 3);

/// How long to wait for the poster to appear before moving on without it.
const _posterGiveUp = Duration(seconds: 6);

/// The poster this launch plays: the one kept on the phone from an earlier
/// launch, if there is one, otherwise the built-in one.
class _Poster {
  final ImageProvider image;

  /// The colour the office chose to sit behind it; null for the app's own.
  final Color? background;

  /// Whether this is a poster set in the dashboard rather than the built-in one.
  final bool kept;

  const _Poster(this.image, this.background, {required this.kept});
}

Future<_Poster>? _posterFuture;

Future<_Poster> _loadPoster() async {
  final kept = await SplashPosterCache.cached();
  if (kept == null) {
    return const _Poster(AssetImage(_poster), null, kept: false);
  }
  return _Poster(MemoryImage(kept.bytes), kept.background, kept: true);
}

ImageStream? _preloadStream;
ImageStreamListener? _preloadListener;

/// Starts decoding the poster before the app has a screen to put it on.
///
/// Called at the top of `main`, so the decode runs alongside the Firebase and
/// notification setup `runApp` waits on. Decoding it only once the splash was
/// built left a slow phone on the bare background for most of the splash. The
/// listener keeps the image cache entry alive until the splash takes it.
void preloadSplashPoster() {
  if (_posterFuture != null) return;
  final loading = _posterFuture = _loadPoster();
  unawaited(
    loading.then((poster) {
      if (_preloadStream != null) return;
      _preloadListener = ImageStreamListener((_, _) {}, onError: (_, _) {});
      _preloadStream = poster.image.resolve(ImageConfiguration.empty)
        ..addListener(_preloadListener!);
    }, onError: (_) {}),
  );
}

void _releasePreload() {
  if (_preloadListener != null) {
    _preloadStream?.removeListener(_preloadListener!);
  }
  _preloadStream = null;
  _preloadListener = null;
}

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  /// true once the poster is on screen; false if it failed to load.
  final _posterShown = Completer<bool>();

  late final Future<_Poster> _posterChoice = _posterFuture ??= _loadPoster();

  /// A poster from the dashboard that would not decode: the built-in one takes
  /// its place rather than the app opening on a bare background.
  bool _builtInOnly = false;

  void _markPoster({required bool shown}) {
    if (!_posterShown.isCompleted) _posterShown.complete(shown);
  }

  @override
  void initState() {
    super.initState();
    // Looks for a new poster set in the dashboard and keeps it for the next
    // launch; this one plays what the last launch left.
    unawaited(SplashPosterCache.refresh());
    _navigate();
  }

  Future<void> _navigate() async {
    // The session and settings load while the poster plays, rather than after
    // a fixed wait; the app moves on when both are done.
    await Future.wait([
      () async {
        final shown = await _posterShown.future.timeout(
          _posterGiveUp,
          onTimeout: () => false,
        );
        if (shown) await Future<void>.delayed(_posterLoop);
      }(),
      () async {
        await ref.read(authProvider.notifier).loadFromStorage();
        await ref.read(appSettingsProvider.notifier).refresh();
      }(),
    ]);

    if (!mounted) return;

    // Block app entry until all critical permissions are granted.
    final permissionsOk = (await AppAccessStatus.fetch()).allOk;
    if (!mounted) return;
    if (!permissionsOk) {
      context.go('/permissions');
      return;
    }

    // If a booking alert was already set (app opened from notification tap),
    // don't override the navigation — the booking-alert screen is already shown.
    if (ref.read(bookingProvider).incomingAlert != null) return;

    final state = ref.read(authProvider);
    final route = state.hero == null || state.outcome == null
        ? '/welcome'
        : heroAuthDestination(state.outcome!);

    context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Poster>(
      future: _posterChoice,
      builder: (context, snapshot) {
        final poster = snapshot.data;
        final background = _builtInOnly ? null : poster?.background;
        final field = background ?? _posterField;
        // Dark status bar icons on the yellow: white ones vanish against it.
        // A colour chosen in the dashboard gets whichever reads on it.
        final onDark = ThemeData.estimateBrightnessForColor(field) == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: onDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: Scaffold(
            backgroundColor: field,
            body: DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                gradient: background != null ? null : _bandGradient,
              ),
              child: SizedBox.expand(
                // Fitted, never cropped: the built-in poster is 9:20 and a
                // crop would cut the headline or the offer dates on a 16:9
                // phone.
                child: poster == null
                    ? null
                    : Image(
                        image: _builtInOnly ? const AssetImage(_poster) : poster.image,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        frameBuilder: (context, child, frame, _) {
                          if (frame != null) {
                            _markPoster(shown: true);
                            _releasePreload();
                          }
                          return child;
                        },
                        errorBuilder: (context, _, _) {
                          if (poster.kept && !_builtInOnly) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) setState(() => _builtInOnly = true);
                            });
                          } else {
                            _markPoster(shown: false);
                          }
                          return const SizedBox.shrink();
                        },
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}
