import 'package:flutter/services.dart';

class BookingAlertNative {
  static const _channel = MethodChannel('booking_alert_native');

  static Future<void> startRinging(Map<String, dynamic> data) async {
    try {
      await _channel.invokeMethod<void>('startRinging', {
        'bookingId': data['bookingId']?.toString() ?? '',
        'customerName': data['customerName']?.toString() ?? 'New Booking',
        'serviceCategory': data['serviceCategory']?.toString() ?? 'Service',
        'serviceAddress': data['serviceAddress']?.toString() ?? '',
        'durationMs': _durationMs(data),
        // Absolute file path of a dashboard-configured custom ringtone, if
        // one is cached. Null/omitted falls back to the bundled raw sound.
        'soundPath': data['soundPath']?.toString(),
      });
    } catch (_) {}
  }

  static Future<void> stopRinging() async {
    try {
      await _channel.invokeMethod<void>('stopRinging');
    } catch (_) {}
  }

  static int _durationMs(Map<String, dynamic> data) {
    final expiresAt = DateTime.tryParse(
      data['alertExpiresAt']?.toString() ?? '',
    )?.toUtc();
    if (expiresAt == null) return 60000;
    final remaining = expiresAt
        .difference(DateTime.now().toUtc())
        .inMilliseconds;
    if (remaining <= 0) return 1;
    return remaining > 60000 ? 60000 : remaining;
  }
}
