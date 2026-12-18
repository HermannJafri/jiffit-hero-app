import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/app_language.dart';
import 'core/app_access_guard.dart';
import 'core/app_update_gate.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'core/global_socket_manager.dart';
import 'core/api_client.dart';
import 'core/api_endpoints.dart';
import 'core/hero_session_events.dart';
import 'core/booking_notification_service.dart';
import 'core/services/sound_cache_service.dart';
import 'core/system_audio.dart';
import 'core/constants.dart';
import 'core/device_installation.dart';
import 'features/bookings/providers/booking_provider.dart';
import 'features/app_settings/app_settings_provider.dart';
import 'features/auth/screens/splash_screen.dart';
import 'features/team/providers/team_provider.dart';
import 'core/widgets/minimum_canvas.dart';

// Pending FCM data — picked up by the alert screen if app was launched cold
Map<String, dynamic>? pendingBookingAlertData;
Map<String, dynamic>? pendingTeamRequestAlertData;

// Global ProviderContainer ref so the background isolate / notification tap
// can write into Riverpod state from outside the widget tree.
ProviderContainer? globalContainer;

Future<bool> _messageBelongsToCurrentHero(Map<String, dynamic> data) async {
  final expectedHeroId = int.tryParse((data['heroId'] ?? '').toString());
  if (expectedHeroId == null) return false;
  final prefs = await SharedPreferences.getInstance();
  final rawHero = prefs.getString(kHeroKey);
  if (rawHero == null) return false;
  try {
    final hero = jsonDecode(rawHero) as Map<String, dynamic>;
    return int.tryParse(hero['id'].toString()) == expectedHeroId;
  } catch (_) {
    return false;
  }
}

// ── Build alert payload that matches what socket sends ───────────────────────
Map<String, dynamic> _alertFromFcmData(Map<String, dynamic> data) {
  return {
    'bookingId': int.tryParse((data['bookingId'] ?? '0').toString()) ?? 0,
    'bookingNo': data['bookingNo'] ?? '',
    'customerName': data['customerName'] ?? '',
    'customerPhone': data['customerPhone'] ?? '',
    'serviceCategory': data['serviceCategory'] ?? '',
    'serviceNames': data['serviceNames'] ?? '',
    'serviceAddress': data['serviceAddress'] ?? '',
    'cityName': data['cityName'] ?? '',
    'scheduledDate': data['scheduledDate'] ?? '',
    'scheduledFromTime': data['scheduledFromTime'] ?? '',
    'scheduledToTime': data['scheduledToTime'] ?? '',
    'payableTotal':
        double.tryParse((data['payableTotal'] ?? '0').toString()) ?? 0.0,
    'alertCreatedAt': data['alertCreatedAt'],
    'alertExpiresAt': data['alertExpiresAt'],
    'alertReceivedAt': data['alertReceivedAt'],
    'offerId': int.tryParse((data['offerId'] ?? '').toString()),
    'eventId': data['eventId'] ?? '',
    'service': data['service'] ?? '',
    'scheduledStartAt': data['scheduledStartAt'],
    'offerExpiresAt': data['offerExpiresAt'],
    'etaSeconds': int.tryParse((data['etaSeconds'] ?? '0').toString()) ?? 0,
    'distanceMeters': int.tryParse((data['distanceMeters'] ?? '0').toString()) ?? 0,
    'expectedArrivalAt': data['expectedArrivalAt'],
    'payout': double.tryParse((data['payout'] ?? '0').toString()) ?? 0.0,
    'role': data['role'] ?? 'PRIMARY',
    'requiredTeamCount': int.tryParse((data['requiredTeamCount'] ?? '1').toString()) ?? 1,
    'safeArea': data['safeArea'] ?? '',
  };
}

bool _isBookingOfferType(dynamic type) => type == 'BOOKING_ALERT' || type == 'BOOKING_OFFER';

// ── Background handler (app killed / background) ─────────────────────────────
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await Firebase.initializeApp();
  await _setupLocalNotifications();
  if (!await _messageBelongsToCurrentHero(message.data)) return;
  if (_isBookingOfferType(message.data['type'])) {
    await BookingNotificationService.instance.showBookingNotification(message);
  } else if (message.data['type'] == 'BOOKING_FINAL_REMINDER') {
    await BookingNotificationService.instance.showBookingReminderNotification(message.data);
  } else if (message.data['type'] == 'BOOKING_TEAM_REQUEST') {
    await BookingNotificationService.instance.showTeamRequestAlertNotification(
      BookingNotificationService.instance.dataFromRemoteMessage(message),
    );
  } else if (message.data['type'] == 'WELCOME') {
    await BookingNotificationService.instance.showSimpleNotification(
      message.data['title'] as String? ?? 'Welcome to Jiffit Hero!',
      message.data['body'] as String? ??
          'Your account is verified. Welcome aboard! 🎉',
    );
  }
}

// ── Tap handler for local notifications ──────────────────────────────────────
@pragma('vm:entry-point')
void _onNotificationTap(NotificationResponse response) {
  final raw = response.payload;
  if (raw == null) return;
  unawaited(_handleNotificationTap(raw));
}

Future<void> _handleNotificationTap(String raw) async {
  try {
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    final data = payload['data'] is Map
        ? Map<String, dynamic>.from(payload['data'] as Map)
        : const <String, dynamic>{};
    // A tray entry from another hero's session on this phone opens nothing.
    // Entries from before this check carry no hero id; the server re-checks
    // those before anything is shown.
    if (data['heroId'] != null && !await _messageBelongsToCurrentHero(data)) {
      return;
    }
    if (_isBookingOfferType(payload['type']) && payload['data'] is Map) {
      pendingBookingAlertData = Map<String, dynamic>.from(
        payload['data'] as Map,
      );
      unawaited(_applyPendingAlert());
    } else if (payload['type'] == 'BOOKING_FINAL_REMINDER') {
      appRouter.go('/bookings');
    } else if (payload['type'] == 'BOOKING_TEAM_REQUEST' &&
        payload['data'] is Map) {
      pendingTeamRequestAlertData = Map<String, dynamic>.from(
        payload['data'] as Map,
      );
      unawaited(_applyPendingTeamRequest());
    }
  } catch (_) {}
}

// ── Apply pending alert into Riverpod + navigate to screen ───────────────────
Future<void> _applyPendingAlert() async {
  final data = pendingBookingAlertData;
  if (data == null || globalContainer == null) return;
  pendingBookingAlertData = null;

  await BookingNotificationService.instance.cancelFromData(data);
  final notifier = globalContainer!.read(bookingProvider.notifier);
  if (BookingNotificationService.instance.isExpired(data)) {
    notifier.clearAlert();
    appRouter.go('/bookings');
    return;
  }

  final alert = _alertFromFcmData(data);
  final bookingId = alert['bookingId'] as int;
  final offerId = alert['offerId'] as int?;
  // The socket usually brings the same offer a moment earlier, so it is
  // already on screen. Checking it again can only take it away.
  final showing = globalContainer!.read(bookingProvider).incomingAlert;
  if (showing != null &&
      showing['bookingId']?.toString() == '$bookingId' &&
      showing['offerId']?.toString() == offerId?.toString()) {
    return;
  }
  if (offerId != null) {
    // Could not reach the server: show the offer rather than drop it. If it
    // has gone, accepting says so.
    final checked = await notifier.loadActiveOffers();
    if (checked &&
        !globalContainer!.read(bookingProvider).activeOffers.any((offer) => offer.offerId == offerId)) {
      notifier.clearAlert();
      appRouter.go('/bookings');
      return;
    }
  } else if (!await _bookingAlertIsStillAssignable(bookingId)) {
    notifier.clearAlert();
    appRouter.go('/bookings');
    return;
  }

  if (!notifier.setIncomingAlert(alert)) return;
  await SystemAudio.prepareBookingAlertWindow();
  appRouter.go('/booking-alert');
}

Future<void> _applyPendingTeamRequest() async {
  final data = pendingTeamRequestAlertData;
  if (data == null || globalContainer == null) return;
  pendingTeamRequestAlertData = null;

  await BookingNotificationService.instance.cancelTeamRequestNotification(
    data['requestId'],
  );
  if (BookingNotificationService.instance.isExpired(data)) {
    globalContainer!.read(teamProvider.notifier).clearIncomingAlert();
    appRouter.go('/team');
    return;
  }

  globalContainer!.read(teamProvider.notifier).setIncomingAlert(data);
  await SystemAudio.prepareBookingAlertWindow();
  appRouter.go('/team-request-alert');
}

Future<bool> _bookingAlertIsStillAssignable(int bookingId) async {
  if (bookingId <= 0) return false;
  try {
    final res = await dio.get(APIEndpoints.bookingById(bookingId));
    final data = res.data['data'];
    if (data is! Map) return false;
    return data['status'] == 'ASSIGNED';
  } catch (_) {
    return false;
  }
}

// ── Initialise local notifications + channel ─────────────────────────────────
Future<void> _setupLocalNotifications() async {
  await BookingNotificationService.instance.initialize(
    onTap: _onNotificationTap,
  );
}

// ── Simple (non-booking) local notification ───────────────────────────────────
Future<void> _showSimpleNotification(String title, String body) async {
  await BookingNotificationService.instance.showSimpleNotification(title, body);
}

// ── Broadcast tap report ─────────────────────────────────────────────────────
/// Tells the backend a dashboard broadcast was tapped, so the office can see
/// how many heroes opened it. Only broadcasts carry `notificationLogId`; the
/// backend checks it against this hero's session. Fire-and-forget: a failed
/// report must never hold up the screen the tap opens.
void _reportPushOpened(Map<String, dynamic> data) {
  final id = int.tryParse('${data['notificationLogId'] ?? ''}');
  if (id == null || id <= 0) return;
  unawaited(
    dio.post(APIEndpoints.pushOpened(id)).then((_) {}, onError: (_) {}),
  );
}

// ── FCM token + listeners ────────────────────────────────────────────────────
Future<void> _initFcm() async {
  final messaging = FirebaseMessaging.instance;

  final settings = await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );
  if (settings.authorizationStatus == AuthorizationStatus.denied) return;

  await messaging.setForegroundNotificationPresentationOptions(
    alert: true,
    badge: true,
    sound: true,
  );

  final token = await messaging.getToken();
  if (token != null) {
    try {
      await registerCurrentHeroDevice(token: token);
    } catch (_) {}
  }
  messaging.onTokenRefresh.listen((t) async {
    try {
      await registerCurrentHeroDevice(token: t);
    } catch (_) {}
  });

  // Foreground FCM — app is already open, so navigate without leaving a tray item.
  FirebaseMessaging.onMessage.listen((message) async {
    if (!await _messageBelongsToCurrentHero(message.data)) return;
    if (_isBookingOfferType(message.data['type'])) {
      pendingBookingAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(message);
      unawaited(_applyPendingAlert());
    } else if (message.data['type'] == 'BOOKING_FINAL_REMINDER') {
      globalContainer?.read(bookingProvider.notifier).receiveReminder(Map<String, dynamic>.from(message.data));
      unawaited(BookingNotificationService.instance.showBookingReminderNotification(message.data));
    } else if (message.data['type'] == 'BOOKING_TEAM_REQUEST') {
      pendingTeamRequestAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(message);
      unawaited(_applyPendingTeamRequest());
    } else if (message.data['type'] == 'WELCOME') {
      unawaited(
        _showSimpleNotification(
          message.data['title'] as String? ?? 'Welcome to Jiffit Hero!',
          message.data['body'] as String? ??
              'Your account is verified. Welcome aboard! 🎉',
        ),
      );
    }
  });

  // User tapped FCM notification while app was in background
  FirebaseMessaging.onMessageOpenedApp.listen((message) async {
    _reportPushOpened(message.data);
    if (!await _messageBelongsToCurrentHero(message.data)) return;
    if (_isBookingOfferType(message.data['type'])) {
      pendingBookingAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(message);
      unawaited(_applyPendingAlert());
    } else if (message.data['type'] == 'BOOKING_FINAL_REMINDER') {
      appRouter.go('/bookings');
    } else if (message.data['type'] == 'BOOKING_TEAM_REQUEST') {
      pendingTeamRequestAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(message);
      unawaited(_applyPendingTeamRequest());
    }
  });

  // App was launched by tapping an FCM notification (cold start)
  final initialMessage = await messaging.getInitialMessage();
  if (initialMessage != null) _reportPushOpened(initialMessage.data);
  if (initialMessage != null &&
      await _messageBelongsToCurrentHero(initialMessage.data)) {
    if (_isBookingOfferType(initialMessage.data['type'])) {
      pendingBookingAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(initialMessage);
    } else if (initialMessage.data['type'] == 'BOOKING_TEAM_REQUEST') {
      pendingTeamRequestAlertData = BookingNotificationService.instance
          .dataFromRemoteMessage(initialMessage);
    }
  }

  // App was launched by tapping a local notification (cold start)
  final launchDetails = await BookingNotificationService.instance
      .getLaunchDetails();
  if ((launchDetails?.didNotificationLaunchApp ?? false) &&
      launchDetails?.notificationResponse?.payload != null) {
    try {
      final payload =
          jsonDecode(launchDetails!.notificationResponse!.payload!)
              as Map<String, dynamic>;
      if (_isBookingOfferType(payload['type']) && payload['data'] is Map) {
        pendingBookingAlertData = Map<String, dynamic>.from(
          payload['data'] as Map,
        );
      } else if (payload['type'] == 'BOOKING_TEAM_REQUEST' &&
          payload['data'] is Map) {
        pendingTeamRequestAlertData = Map<String, dynamic>.from(
          payload['data'] as Map,
        );
      }
    } catch (_) {}
  }
}

// ── App entry ────────────────────────────────────────────────────────────────
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  preloadSplashPoster();
  await Firebase.initializeApp();
  await AppLanguageController.instance.load();
  await _setupLocalNotifications();
  FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
  await _initFcm();

  globalContainer = ProviderContainer();

  // A session that has ended — the server refused the refresh, the account
  // was blocked, or the hero signed out — takes the hero to sign-in at once.
  // The session used to be emptied while the screen stayed put, so every tap
  // after that went with no token and came back "Unauthorized" until the app
  // was closed and opened again (4 Oct 2026, JB-20261003-674481).
  heroSessionEvents.stream.listen((event) {
    if (event is! HeroSessionCleared) return;
    final path = appRouter.routeInformationProvider.value.uri.path;
    if (path == '/' || path == '/welcome' || path == '/access-blocked') return;
    appRouter.go('/welcome');
  });

  // Load app settings (cached + background refresh) so the rest of the app
  // can read content / support phones / shift time without waiting.
  unawaited(
    globalContainer!.read(appSettingsProvider.notifier).loadAndRefresh(),
  );

  // Re-check all dashboard-configured sounds on every app start —
  // downloads/caches each only if its URL changed since last time.
  unawaited(SoundCacheService.instance.refreshBookingAlertSound());
  unawaited(SoundCacheService.instance.refreshBookingEndSound());
  unawaited(SoundCacheService.instance.refreshOvertimeWarningSound());
  unawaited(SoundCacheService.instance.refreshPaymentReceivedSound());

  // If app was cold-started by a notification, apply the alert once the app is ready
  if (pendingBookingAlertData != null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_applyPendingAlert()),
    );
  } else if (pendingTeamRequestAlertData != null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_applyPendingTeamRequest()),
    );
  } else {
    unawaited(SystemAudio.clearBookingAlertWindow());
  }

  runApp(
    UncontrolledProviderScope(
      container: globalContainer!,
      child: const JiffitHeroApp(),
    ),
  );
}

class JiffitHeroApp extends ConsumerWidget {
  const JiffitHeroApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AnimatedBuilder(
      animation: AppLanguageController.instance,
      builder: (context, child) => AppLanguageScope(
        controller: AppLanguageController.instance,
        child: GlobalSocketManager(
          child: AppAccessGuard(
            child: MaterialApp.router(
              title: AppLanguageController.instance.t('app_title'),
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              // Light, always. The hero app is used at a customer's door and on
              // the road, and one look is what everyone supporting it is
              // describing — the setting in Profile made every screenshot and
              // every "what do you see?" ambiguous. darkTheme is left off
              // rather than set, so the system switching cannot reach it.
              themeMode: ThemeMode.light,
              routerConfig: appRouter,
              // Every screen, rendered at a text size the layouts can hold.
              //
              // Samsung phones ship two separate multipliers — Settings >
              // Display > Font size, and Screen zoom — and a hero who has
              // turned either up was getting a broken app: rows that no longer
              // fit, buttons pushed off the edge, text clipped mid-word. It
              // looked like the screens were wrong for that device. They are
              // not; nothing was bounding the scale they were asked to draw at.
              //
              // Bounded rather than pinned to 1.0: somebody who made the text
              // larger did it because they cannot read it otherwise, and
              // ignoring that outright is its own kind of broken. 1.3 is as
              // far as these layouts stretch without losing anything.
              //
              // MinimumCanvas does the same for the space itself: a small
              // phone, or Display size turned up, is drawn at the size the
              // screens were designed for and scaled to fit.
              builder: (context, child) => MediaQuery.withClampedTextScaling(
                minScaleFactor: 0.85,
                maxScaleFactor: 1.3,
                child: MinimumCanvas(
                  child: AppUpdateGate(child: child ?? const SizedBox.shrink()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
