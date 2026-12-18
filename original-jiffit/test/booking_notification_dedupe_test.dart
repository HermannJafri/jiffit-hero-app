import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/booking_notification_dedupe.dart';
import 'package:jiffit_hero_app/core/booking_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BookingNotificationDeduplicator.resetForTest();
  });

  test('socket and FCM delivery of one logical event display once', () async {
    final prefs = await SharedPreferences.getInstance();
    final payload = {
      'eventId': 'booking-alert:test-event',
      'bookingId': '101',
      'alertCreatedAt': '2026-07-23T10:00:00.000Z',
    };
    final first = await BookingNotificationDeduplicator.claim(
      payload,
      payloadType: 'BOOKING_ALERT',
      preferences: prefs,
      now: DateTime.utc(2026, 7, 23, 10),
    );
    final duplicate = await BookingNotificationDeduplicator.claim(
      payload,
      payloadType: 'BOOKING_ALERT',
      preferences: prefs,
      now: DateTime.utc(2026, 7, 23, 10, 0, 1),
    );
    expect(first, isTrue);
    expect(duplicate, isFalse);
  });

  test('fallback identity is stable when eventId is absent', () {
    final payload = {
      'bookingId': '101',
      'alertCreatedAt': '2026-07-23T10:00:00.000Z',
    };
    expect(
      BookingNotificationDeduplicator.eventKey(
        payload,
        payloadType: 'BOOKING_ALERT',
      ),
      BookingNotificationDeduplicator.eventKey(
        Map<String, dynamic>.from(payload),
        payloadType: 'BOOKING_ALERT',
      ),
    );
  });

  test('a new event for the same booking is not suppressed', () async {
    final prefs = await SharedPreferences.getInstance();
    final first = await BookingNotificationDeduplicator.claim(
      {'eventId': 'event-one', 'bookingId': '101'},
      payloadType: 'BOOKING_ALERT',
      preferences: prefs,
    );
    final second = await BookingNotificationDeduplicator.claim(
      {'eventId': 'event-two', 'bookingId': '101'},
      payloadType: 'BOOKING_ALERT',
      preferences: prefs,
    );
    expect(first, isTrue);
    expect(second, isTrue);
  });

  test('notification diagnostics are structured and PII-free', () {
    final source = File(
      'lib/core/booking_notification_service.dart',
    ).readAsStringSync();
    expect(source, contains('booking_notification_decision'));
    expect(source, contains('bookingId='));
    expect(source, contains('eventType='));
    expect(source, contains('source='));
    expect(source, contains('dedupeHit='));
    expect(source, contains('notificationId='));
    expect(source, isNot(contains('customerName=')));
    expect(source, isNot(contains('serviceAddress=')));
  });

  test('notification IDs are stable for a booking', () {
    final service = BookingNotificationService.instance;
    expect(service.notificationId(101), service.notificationId('101'));
  });
}
