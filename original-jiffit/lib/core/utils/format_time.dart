import 'package:intl/intl.dart';

String formatTime12h(String? hhmm) {
  if (hhmm == null || hhmm.isEmpty) return '';
  try {
    final parts = hhmm.split(':');
    if (parts.length < 2) return hhmm;
    final h = int.parse(parts[0]);
    final m = int.parse(parts[1]);
    final dt = DateTime(2000, 1, 1, h, m);
    return DateFormat('h:mm a').format(dt); // e.g. "6:00 AM"
  } catch (_) {
    return hhmm;
  }
}
