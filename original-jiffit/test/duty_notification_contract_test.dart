import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('legacy You are Online notification is cancelled and never created', () {
    final notifications = File(
      'lib/core/booking_notification_service.dart',
    ).readAsStringSync();
    final home = File(
      'lib/features/home/screens/home_screen.dart',
    ).readAsStringSync();
    expect(notifications, isNot(contains("You're Online")));
    expect(notifications, isNot(contains('showPresenceNotification')));
    expect(
      notifications,
      contains('_legacyPresenceNotificationId = 999000001'),
    );
    expect(notifications, contains('cancel(_legacyPresenceNotificationId)'));
    expect(home, isNot(contains('PresenceNotification')));
  });
}
