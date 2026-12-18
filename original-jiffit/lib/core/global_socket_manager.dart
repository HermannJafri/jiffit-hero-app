import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'router.dart';
import 'socket_service.dart';
import 'hero_location_service.dart';
import 'booking_notification_service.dart';
import 'system_audio.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/bookings/providers/booking_provider.dart';
import '../features/bookings/models/booking_model.dart';
import '../features/attendance/providers/attendance_provider.dart';
import '../features/team/providers/team_provider.dart';
import '../features/team/providers/day_team_provider.dart';
import '../features/app_settings/app_settings_provider.dart';

class GlobalSocketManager extends ConsumerStatefulWidget {
  final Widget child;
  const GlobalSocketManager({super.key, required this.child});

  @override
  ConsumerState<GlobalSocketManager> createState() =>
      _GlobalSocketManagerState();
}

class _GlobalSocketManagerState extends ConsumerState<GlobalSocketManager>
    with WidgetsBindingObserver {
  int? _connectedHeroId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(HeroLocationService.instance.stop());
    socketService.disconnect();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ref.read(attendanceProvider).isOnline) {
      unawaited(HeroLocationService.instance.sendImmediate());
    }
  }

  void _connect(int heroId, String accessToken) {
    if (_connectedHeroId == heroId && socketService.isConnected) return;
    _connectedHeroId = heroId;

    socketService.connect(accessToken);
    socketService.on('connect', (_) {
      if (ref.read(attendanceProvider).isOnline) {
        unawaited(HeroLocationService.instance.sendImmediate());
      }
    });

    void handleBookingOffer(dynamic data) {
      final alert = Map<String, dynamic>.from(data as Map);
      if (BookingNotificationService.instance.isExpired(alert)) return;
      if (!ref.read(bookingProvider.notifier).setIncomingAlert(alert)) return;
      // Navigate to alert screen regardless of which screen is currently active
      unawaited(SystemAudio.prepareBookingAlertWindow());
      appRouter.go('/booking-alert');
      // If the app is not in the foreground (hero using another app or screen off),
      // fire a local notification with fullScreenIntent so Android brings the app
      // to the front and rings the phone — same behaviour as the FCM path.
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != AppLifecycleState.resumed) {
        unawaited(
          BookingNotificationService.instance.showBookingAlertNotification(
            // Tagged with the hero it is for, so tapping it after a sign-out
            // and someone else's sign-in opens nothing.
            {...alert, 'heroId': heroId},
          ),
        );
      }
    }

    socketService.on('hero:booking_alert', handleBookingOffer);
    socketService.on('hero:booking_offer', handleBookingOffer);

    socketService.on('hero:booking_offer_terminal', (data) {
      if (data is! Map) return;
      final event = Map<String, dynamic>.from(data);
      ref.read(bookingProvider.notifier).terminalOffer(event);
      unawaited(
        BookingNotificationService.instance.cancelBookingNotification(
          event['bookingId'],
        ),
      );
      unawaited(ref.read(bookingProvider.notifier).loadActiveOffers());
    });

    socketService.on('hero:booking_reminder', (data) {
      if (data is! Map) return;
      final reminder = Map<String, dynamic>.from(data);
      ref.read(bookingProvider.notifier).receiveReminder(reminder);
      unawaited(
        BookingNotificationService.instance.showBookingReminderNotification(
          reminder,
        ),
      );
      unawaited(ref.read(bookingProvider.notifier).loadMyBookings());
    });

    socketService.on('hero:booking_team_request', (data) {
      final alert = Map<String, dynamic>.from(data as Map);
      if (BookingNotificationService.instance.isExpired(alert)) return;
      ref.read(teamProvider.notifier).setIncomingAlert(alert);
      unawaited(SystemAudio.prepareBookingAlertWindow());
      appRouter.go('/team-request-alert');
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle != AppLifecycleState.resumed) {
        unawaited(
          BookingNotificationService.instance.showTeamRequestAlertNotification(
            {...alert, 'heroId': heroId},
          ),
        );
      }
    });

    socketService.on('hero:booking_cancelled', (data) {
      if (data is Map) {
        unawaited(
          BookingNotificationService.instance.cancelBookingNotification(
            data['bookingId'],
          ),
        );
      }
      // Only the alert for this booking. A cancellation of any other one —
      // a booking the hero holds, another broadcast someone else claimed —
      // used to close whatever alert happened to be on screen.
      final showing = ref.read(bookingProvider).incomingAlert;
      if (showing == null ||
          data is! Map ||
          showing['bookingId']?.toString() == data['bookingId']?.toString()) {
        ref.read(bookingProvider.notifier).clearAlert();
      }
      unawaited(ref.read(bookingProvider.notifier).loadMyBookings());
      // A booking another hero claimed must leave the offers inbox too, not
      // sit there until the next refresh inviting a tap that can only fail.
      unawaited(ref.read(bookingProvider.notifier).loadActiveOffers());
    });

    // Today's two-hero team was made or broken up — by the lead, the office,
    // or a punch-out.
    socketService.on('hero:day_team', (_) {
      unawaited(ref.read(dayTeamProvider.notifier).load());
    });

    socketService.on('hero:booking_team_state', (data) {
      if (data is! Map) return;
      final event = Map<String, dynamic>.from(data);
      final requestId = event['requestId'];
      final action = event['action']?.toString();
      if (requestId != null &&
          const {
            'ACCEPTED',
            'REJECTED',
            'EXPIRED',
            'CANCELLED',
          }.contains(action)) {
        unawaited(
          BookingNotificationService.instance.cancelTeamRequestNotification(
            requestId,
          ),
        );
        final incoming = ref.read(teamProvider).incomingRequestAlert;
        if (incoming?['requestId'].toString() == requestId.toString()) {
          ref.read(teamProvider.notifier).clearIncomingAlert();
        }
      }
      unawaited(ref.read(teamProvider.notifier).loadAll());
      unawaited(ref.read(bookingProvider.notifier).loadMyBookings());
    });

    unawaited(ref.read(bookingProvider.notifier).loadActiveOffers());
    unawaited(ref.read(bookingProvider.notifier).loadMyBookings());
  }

  void _disconnect() {
    _connectedHeroId = null;
    socketService.disconnect();
  }

  void _startDutyTracking(int heroId) {
    final hero = ref.read(authProvider).hero;
    if (hero == null || hero.id != heroId) return;
    final tracking = ref.read(appSettingsProvider).trackingNotification;
    unawaited(BookingNotificationService.instance.cancelPresenceNotification());
    unawaited(() async {
      await HeroLocationService.instance.startDuty(
        attendanceId: ref.read(attendanceProvider).attendanceId,
        notificationTitle: tracking.title,
        notificationBody: tracking.body,
        notificationChannelName: tracking.channelName,
        updateIntervalSeconds: tracking.updateIntervalSeconds,
      );

      // A restored session may load booking state before attendance state. In
      // that ordering the earlier active-mode request is intentionally ignored
      // until duty is established, so reconcile the current booking now.
      final active = _onTheWayBooking(ref.read(bookingProvider));
      if (active != null) {
        await HeroLocationService.instance.startActiveBooking(
          bookingId: active.id,
          participantRole: active.capabilities.participantRole,
        );
      }
    }());
  }

  BookingModel? _onTheWayBooking(BookingState state) {
    for (final booking in state.bookings) {
      if (trackingModeForBookingStatus(booking.status) ==
          HeroTrackingMode.activeBooking) {
        return booking;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (next.hero != null &&
          next.accessToken != null &&
          next.outcome?.allowsOperationalAccess == true) {
        _connect(next.hero!.id, next.accessToken!);
      } else {
        _disconnect();
        unawaited(HeroLocationService.instance.stop());
        if (prev?.hero != null && next.hero == null) {
          ref.read(bookingProvider.notifier).clearAlert();
          ref.read(teamProvider.notifier).clearIncomingAlert();
          // Signed out: nothing of this hero's stays in the tray.
          unawaited(BookingNotificationService.instance.cancelAllNotifications());
        }
      }
    });

    // Start only after the backend attendance response made state online.
    ref.listen<AttendanceState>(attendanceProvider, (prev, next) {
      final hero = ref.read(authProvider).hero;
      if (hero == null) return;
      if (next.isOnline && (prev?.isOnline ?? false) == false) {
        _startDutyTracking(hero.id);
      } else if (!next.isOnline && (prev?.isOnline ?? false)) {
        unawaited(HeroLocationService.instance.stop());
      }
    });

    // Tracking mode is owned by durable booking state, not by the map widget.
    ref.listen<BookingState>(bookingProvider, (prev, next) {
      final active = _onTheWayBooking(next);
      final previous = prev == null ? null : _onTheWayBooking(prev);
      if (active != null) {
        unawaited(
          HeroLocationService.instance.startActiveBooking(
            bookingId: active.id,
            participantRole: active.capabilities.participantRole,
          ),
        );
      } else if (previous != null) {
        unawaited(
          HeroLocationService.instance.stopActiveBooking(
            bookingId: previous.id,
          ),
        );
      }
    });

    ref.listen<AppSettings>(appSettingsProvider, (prev, next) {
      final hero = ref.read(authProvider).hero;
      if (hero != null && ref.read(attendanceProvider).isOnline) {
        _startDutyTracking(hero.id);
      }
    });

    // Handle hero already logged in on first build
    final auth = ref.watch(authProvider);
    final hero = auth.hero;
    if (hero != null &&
        auth.accessToken != null &&
        auth.outcome?.allowsOperationalAccess == true &&
        (_connectedHeroId != hero.id || !socketService.isConnected)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _connect(hero.id, auth.accessToken!),
      );
    }
    // Also handle case where hero was already online when app started
    final attendance = ref.watch(attendanceProvider);
    if (hero != null &&
        attendance.isOnline &&
        !HeroLocationService.instance.isRunning) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _startDutyTracking(hero.id);
      });
    }

    return widget.child;
  }
}
