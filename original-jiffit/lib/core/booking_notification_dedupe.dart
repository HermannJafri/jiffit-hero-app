import 'package:shared_preferences/shared_preferences.dart';

const bookingNotificationDedupeTtl = Duration(minutes: 2);

class BookingNotificationDeduplicator {
  BookingNotificationDeduplicator._();

  static final Map<String, DateTime> _claimedInProcess = <String, DateTime>{};
  static const _storagePrefix = 'booking_notification_seen:';

  static String eventKey(
    Map<String, dynamic> data, {
    required String payloadType,
  }) {
    final eventId = data['eventId']?.toString().trim();
    if (eventId != null && eventId.isNotEmpty) {
      return '$payloadType:$eventId';
    }
    final logicalId =
        data['requestId']?.toString() ?? data['bookingId']?.toString() ?? '0';
    final createdAt =
        data['alertCreatedAt']?.toString() ??
        data['offerCreatedAt']?.toString() ??
        'unknown';
    return '$payloadType:$logicalId:$createdAt';
  }

  static Future<bool> claim(
    Map<String, dynamic> data, {
    required String payloadType,
    DateTime? now,
    SharedPreferences? preferences,
  }) async {
    final key = eventKey(data, payloadType: payloadType);
    final clock = (now ?? DateTime.now()).toUtc();
    final claimedAt = _claimedInProcess[key];
    if (claimedAt != null &&
        clock.difference(claimedAt) < bookingNotificationDedupeTtl) {
      return false;
    }
    _claimedInProcess[key] = clock;

    final prefs = preferences ?? await SharedPreferences.getInstance();
    final storageKey = '$_storagePrefix$key';
    final seenAtMillis = prefs.getInt(storageKey);
    if (seenAtMillis != null) {
      final seenAt = DateTime.fromMillisecondsSinceEpoch(
        seenAtMillis,
        isUtc: true,
      );
      if (clock.difference(seenAt) < bookingNotificationDedupeTtl) {
        return false;
      }
    }
    await prefs.setInt(storageKey, clock.millisecondsSinceEpoch);
    return true;
  }

  static void resetForTest() => _claimedInProcess.clear();
}
