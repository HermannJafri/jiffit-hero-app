/// Shared "HH:mm" time-window helpers — used by lunch break, shift-lock, and
/// shift-end auto-logout, so the same wall-clock comparison logic isn't
/// duplicated across features.
library;

({int h, int m}) parseHm(String s) {
  final parts = s.split(':');
  if (parts.length < 2) return (h: 0, m: 0);
  return (h: int.tryParse(parts[0]) ?? 0, m: int.tryParse(parts[1]) ?? 0);
}

/// Today's date combined with the given "HH:mm" wall-clock time.
DateTime todayAt(String hm, [DateTime? base]) {
  final now = base ?? DateTime.now();
  final t = parseHm(hm);
  return DateTime(now.year, now.month, now.day, t.h, t.m);
}

/// True if `now` (default: current time) falls within [fromHm, toHm], inclusive.
///
/// Handles overnight windows where `toHm` is earlier than `fromHm`
/// (e.g. 19:00–05:00) by rolling `end` to the next day, then also
/// checking yesterday's occurrence of the window for times just after
/// midnight.
///
/// Verified test cases:
///   Normal shift 09:00–19:00:
///     now=08:00 → false ✓
///     now=09:00 → true  ✓
///     now=14:00 → true  ✓
///     now=19:00 → true  ✓
///     now=20:00 → false ✓
///
///   Overnight shift 19:00–05:00:
///     now=18:00 → false ✓
///     now=19:00 → true  ✓
///     now=23:00 → true  ✓
///     now=01:28 → true  ✓ (the reported bug case)
///     now=05:00 → true  ✓
///     now=06:00 → false ✓
bool isNowInWindow(String fromHm, String toHm, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final start = todayAt(fromHm, n);
  var end = todayAt(toHm, n);

  // Overnight shift: end is before start on the same calendar day
  // e.g. 19:00–05:00 → end must be pushed to NEXT day
  if (end.isBefore(start)) {
    end = end.add(const Duration(days: 1));
  }

  // For overnight shifts, also check if now is in the window
  // that started YESTERDAY (e.g. it's 01:28 — window started
  // yesterday at 19:00 and ends today at 05:00)
  if (n.isBefore(start)) {
    // Try shifting start back one day
    final startYesterday = start.subtract(const Duration(days: 1));
    final endYesterday = end.subtract(const Duration(days: 1));
    if (!n.isBefore(startYesterday) && !n.isAfter(endYesterday)) {
      return true;
    }
  }

  return !n.isBefore(start) && !n.isAfter(end);
}
