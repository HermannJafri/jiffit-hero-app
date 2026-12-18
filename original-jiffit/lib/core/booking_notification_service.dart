import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:booking_alert_native/booking_alert_native.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'services/sound_cache_service.dart';
import 'booking_notification_dedupe.dart';

const bookingAlertExpiry = Duration(seconds: 60);

// Service-completion warning fires this long before the booking's scheduled
// end time. Scheduled locally (zonedSchedule), so it fires even if the
// hero's phone has no internet at that moment.
const serviceCompletionWarningLead = Duration(minutes: 10);

class BookingNotificationService {
  BookingNotificationService._();

  static final BookingNotificationService instance =
      BookingNotificationService._();

  // v3: channel recreated with alarm audio + insistent ring.
  // Old channel (booking_alerts) may have been cached without sound by Android.
  static const _channelId = 'booking_alerts_v3_full_screen';
  static const _channelName = 'Booking Alerts';
  static const _soundFile = 'jiffit_booking';
  static const _insistentFlag = 4; // Notification.FLAG_INSISTENT

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const _completionChannelId = 'service_completion_warning';
  static const _completionChannelName = 'Service Time Remaining';
  static const _reminderChannelId = 'booking_departure_reminders';
  static const _reminderChannelName = 'Booking Departure Reminders';

  // Legacy optional presence notification. Phase A never creates it; the ID
  // remains only so upgrades can explicitly cancel an already-posted copy.
  static const _legacyPresenceNotificationId = 999000001;
  static const _legacyPresenceChannelId = 'jiffit_presence';

  Future<void> initialize({
    required void Function(NotificationResponse response) onTap,
  }) async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));

    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: onTap,
      onDidReceiveBackgroundNotificationResponse: onTap,
    );

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: 'Alerts for new booking assignments',
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(_soundFile),
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    const completionChannel = AndroidNotificationChannel(
      _completionChannelId,
      _completionChannelName,
      description: 'Reminder that a service\'s scheduled time is almost up',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );
    const reminderChannel = AndroidNotificationChannel(
      _reminderChannelId,
      _reminderChannelName,
      description: 'Urgent reminders for accepted upcoming bookings',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidPlugin?.createNotificationChannel(channel);
    await androidPlugin?.createNotificationChannel(reminderChannel);
    await androidPlugin?.createNotificationChannel(completionChannel);
    await _localNotifications.cancel(_legacyPresenceNotificationId);
    await androidPlugin?.deleteNotificationChannel(_legacyPresenceChannelId);
  }

  Future<void> cancelPresenceNotification() async {
    await _localNotifications.cancel(_legacyPresenceNotificationId);
  }

  /// Schedule a "10 minutes left" reminder for an in-progress booking, timed
  /// off the booking's scheduled end — fires locally even with no internet.
  Future<void> scheduleServiceCompletionWarning({
    required int bookingId,
    required DateTime scheduledEnd,
  }) async {
    final warningAt = scheduledEnd.subtract(serviceCompletionWarningLead);
    if (warningAt.isBefore(DateTime.now())) {
      return; // already inside the lead window
    }

    await _localNotifications.zonedSchedule(
      _completionWarningId(bookingId),
      '⏱️ 10 minutes left',
      'This service is scheduled to end soon — please wrap up.',
      tz.TZDateTime.from(warningAt, tz.local),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _completionChannelId,
          _completionChannelName,
          channelDescription:
              "Reminder that a service's scheduled time is almost up",
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
      ),
      // Inexact (not exactAllowWhileIdle) — avoids needing the special
      // "Alarms & reminders" permission Android 12+ requires for exact
      // alarms; a few minutes of slack is fine for a 10-minutes-left nudge.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: jsonEncode({
        'type': 'SERVICE_COMPLETION_WARNING',
        'bookingId': bookingId,
      }),
    );
  }

  Future<void> cancelServiceCompletionWarning(int bookingId) async {
    await _localNotifications.cancel(_completionWarningId(bookingId));
  }

  // Offset well clear of booking-alert ids (which key off the raw bookingId)
  // so the two notification kinds never collide/cancel each other.
  int _completionWarningId(int bookingId) => 500000000 + bookingId;

  Future<NotificationAppLaunchDetails?> getLaunchDetails() {
    return _localNotifications.getNotificationAppLaunchDetails();
  }

  Map<String, dynamic> dataFromRemoteMessage(RemoteMessage message) {
    final data = Map<String, dynamic>.from(message.data);
    final now = DateTime.now().toUtc();
    final createdAt =
        _readDate(data['alertCreatedAt']) ?? message.sentTime?.toUtc() ?? now;
    final expiresAt =
        _readDate(data['offerExpiresAt']) ??
        _readDate(data['alertExpiresAt']) ??
        createdAt.add(bookingAlertExpiry);

    data['alertCreatedAt'] = createdAt.toIso8601String();
    data['alertExpiresAt'] = expiresAt.toIso8601String();
    data['offerExpiresAt'] = expiresAt.toIso8601String();
    data['alertReceivedAt'] = now.toIso8601String();
    return data;
  }

  Future<void> showBookingNotification(RemoteMessage message) async {
    final data = dataFromRemoteMessage(message);
    await _showNotificationFromData(data, source: 'fcm');
  }

  /// Show the booking alert notification from raw socket/FCM data.
  /// Call this when the app is backgrounded (hero using another app) so
  /// the fullScreenIntent + channel sound wakes up the screen.
  Future<void> showBookingAlertNotification(Map<String, dynamic> data) async {
    final enriched = dataFromRemoteMessage(
      RemoteMessage(data: data.map((k, v) => MapEntry(k, v.toString()))),
    );
    await _showNotificationFromData(enriched, source: 'socket');
  }

  Future<void> showTeamRequestAlertNotification(
    Map<String, dynamic> data,
  ) async {
    final normalized = Map<String, dynamic>.from(data);
    if (data['preview'] is Map) {
      normalized.addAll(Map<String, dynamic>.from(data['preview'] as Map));
      normalized.remove('preview');
    }
    final enriched = dataFromRemoteMessage(
      RemoteMessage(data: normalized.map((k, v) => MapEntry(k, v.toString()))),
    );
    await _showNotificationFromData(
      enriched,
      payloadType: 'BOOKING_TEAM_REQUEST',
      source: 'socket',
    );
  }

  Future<void> _showNotificationFromData(
    Map<String, dynamic> data, {
    String payloadType = 'BOOKING_ALERT',
    required String source,
  }) async {
    final bookingId = int.tryParse(data['bookingId']?.toString() ?? '') ?? 0;
    final requestId = data['requestId'];
    final stableNotificationId = payloadType == 'BOOKING_TEAM_REQUEST'
        ? notificationId(requestId ?? bookingId)
        : notificationId(bookingId);
    final shouldShow = await BookingNotificationDeduplicator.claim(
      data,
      payloadType: payloadType,
    );
    developer.log(
      'booking_notification_decision bookingId=$bookingId '
      'eventType=$payloadType source=$source dedupeHit=${!shouldShow} '
      'notificationId=$stableNotificationId',
      name: 'booking.notifications',
    );
    if (!shouldShow) {
      return;
    }
    final cachedSoundPath = await SoundCacheService.instance
        .getCachedSoundPath();
    unawaited(
      BookingAlertNative.startRinging({...data, 'soundPath': cachedSoundPath}),
    );

    final category =
        data['service'] ??
        data['serviceCategory'] ??
        data['serviceName'] ??
        'Service';
    final address =
        data['safeArea'] ??
        data['serviceAddress'] ??
        data['approximateArea'] ??
        '';
    final inviterName = data['mainHeroName'] ?? 'Team Request';
    final body = [
      payloadType == 'BOOKING_TEAM_REQUEST'
          ? '$inviterName wants you on this booking'
          : category,
      address,
    ].where((s) => s.toString().isNotEmpty).join(' · ');
    final expiresAt = _readDate(data['alertExpiresAt']);
    final timeoutAfter = expiresAt == null
        ? bookingAlertExpiry.inMilliseconds
        : expiresAt.difference(DateTime.now().toUtc()).inMilliseconds;

    await _localNotifications.show(
      stableNotificationId,
      payloadType == 'BOOKING_TEAM_REQUEST'
          ? '🤝 Join Request — $category'
          : '🔔 Scheduled Booking Offer',
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Alerts for new booking assignments',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          playSound: true,
          enableVibration: true,
          ongoing: true,
          autoCancel: false,
          visibility: NotificationVisibility.public,
          sound: const RawResourceAndroidNotificationSound(_soundFile),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          additionalFlags: Int32List.fromList(<int>[_insistentFlag]),
          ticker: 'New booking alert',
          timeoutAfter: timeoutAfter > 0 ? timeoutAfter : 1,
        ),
      ),
      payload: jsonEncode({'type': payloadType, 'data': data}),
    );
  }

  /// Show a simple informational notification (no full-screen intent, no sound loop).
  /// Used for WELCOME, rejection, and other one-shot events.
  Future<void> showSimpleNotification(String title, String body) async {
    await _localNotifications.show(
      title.hashCode & 0x7FFFFFFF,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'jiffit_general',
          'General Notifications',
          channelDescription: 'Account updates and announcements',
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
      ),
    );
  }

  Future<void> showBookingReminderNotification(
    Map<String, dynamic> data,
  ) async {
    final bookingId = data['bookingId'] ?? data['eventId'] ?? 'reminder';
    await _localNotifications.show(
      700000000 + notificationId(bookingId).abs() % 100000000,
      'Upcoming booking — prepare to leave',
      'Open Jiffit for route guidance and team readiness.',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannelId,
          _reminderChannelName,
          channelDescription: 'Urgent reminders for accepted upcoming bookings',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.reminder,
          fullScreenIntent: true,
          playSound: true,
          enableVibration: true,
          visibility: NotificationVisibility.private,
        ),
      ),
      payload: jsonEncode({'type': 'BOOKING_FINAL_REMINDER', 'data': data}),
    );
  }

  /// Everything this app has in the tray. Used on sign-out, so an alert from
  /// one hero's session is never left for the next hero on the phone to tap.
  Future<void> cancelAllNotifications() async {
    await _localNotifications.cancelAll();
  }

  Future<void> cancelBookingNotification(dynamic bookingId) async {
    unawaited(BookingAlertNative.stopRinging());
    if (bookingId == null) return;
    await _localNotifications.cancel(notificationId(bookingId));
  }

  Future<void> cancelTeamRequestNotification(dynamic requestId) async {
    unawaited(BookingAlertNative.stopRinging());
    if (requestId == null) return;
    await _localNotifications.cancel(notificationId(requestId));
  }

  Future<void> cancelFromData(Map<String, dynamic> data) {
    return cancelBookingNotification(data['bookingId']);
  }

  bool isExpired(Map<String, dynamic> data) {
    final expiresAt =
        _readDate(data['offerExpiresAt']) ?? _readDate(data['alertExpiresAt']);
    if (expiresAt != null) {
      return !DateTime.now().toUtc().isBefore(expiresAt);
    }

    final createdAt =
        _readDate(data['alertCreatedAt']) ?? _readDate(data['alertReceivedAt']);
    if (createdAt == null) return false;
    return DateTime.now().toUtc().difference(createdAt) >= bookingAlertExpiry;
  }

  int notificationId(dynamic bookingId) {
    return int.tryParse(bookingId.toString()) ?? bookingId.toString().hashCode;
  }

  DateTime? _readDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value.toUtc();
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value).toUtc();
    return DateTime.tryParse(value.toString())?.toUtc();
  }
}
