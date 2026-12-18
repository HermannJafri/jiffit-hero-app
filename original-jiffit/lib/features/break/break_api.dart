import '../../core/api_client.dart';
import '../../core/api_endpoints.dart';

/// A break the server has on record. The countdown is to [endsAt], not a
/// number held by the screen, so closing and reopening the app picks it up
/// exactly where it was.
class ActiveBreak {
  final int id;
  final String type;
  final DateTime startedAt;
  final DateTime endsAt;

  const ActiveBreak({
    required this.id,
    required this.type,
    required this.startedAt,
    required this.endsAt,
  });

  factory ActiveBreak.fromJson(Map<String, dynamic> j) => ActiveBreak(
    id: (j['id'] as num).toInt(),
    type: j['type']?.toString() ?? 'LUNCH',
    startedAt: DateTime.parse(j['startedAt'] as String),
    endsAt: DateTime.parse(j['endsAt'] as String),
  );

  Duration get total => endsAt.difference(startedAt);
}

class BreakLunchRules {
  final int durationMinutes;
  final String allowedFromTime;
  final String allowedToTime;

  const BreakLunchRules({
    required this.durationMinutes,
    required this.allowedFromTime,
    required this.allowedToTime,
  });

  factory BreakLunchRules.fromJson(Map<String, dynamic> j) => BreakLunchRules(
    durationMinutes: (j['durationMinutes'] as num?)?.toInt() ?? 30,
    allowedFromTime: j['allowedFromTime']?.toString() ?? '12:30',
    allowedToTime: j['allowedToTime']?.toString() ?? '15:00',
  );
}

class BreakStatus {
  final ActiveBreak? active;
  final BreakLunchRules lunch;
  final bool lunchTakenToday;

  /// Past today's window, but the hero worked through it on a job: the
  /// server still lets them start lunch, for its full length.
  final bool lateLunchAllowed;

  /// Server time minus this phone's time, when the answer arrived. Added to
  /// the phone's clock so a phone set a few minutes wrong still counts down
  /// to the right moment.
  final Duration clockOffset;

  const BreakStatus({
    required this.active,
    required this.lunch,
    required this.lunchTakenToday,
    this.lateLunchAllowed = false,
    required this.clockOffset,
  });

  factory BreakStatus.fromJson(Map<String, dynamic> j) {
    final serverNow = DateTime.tryParse(j['serverNow']?.toString() ?? '');
    final rawBreak = j['break'];
    return BreakStatus(
      active: rawBreak is Map ? ActiveBreak.fromJson(rawBreak.cast<String, dynamic>()) : null,
      lunch: BreakLunchRules.fromJson((j['lunch'] as Map?)?.cast<String, dynamic>() ?? {}),
      lunchTakenToday: j['lunchTakenToday'] == true,
      lateLunchAllowed: j['lateLunchAllowed'] == true,
      clockOffset: serverNow == null ? Duration.zero : serverNow.difference(DateTime.now()),
    );
  }

  /// "Now" on the server's clock.
  DateTime now() => DateTime.now().add(clockOffset);

  /// Time left on the running break; zero once it is over or when none runs.
  Duration remaining() {
    final running = active;
    if (running == null) return Duration.zero;
    final left = running.endsAt.difference(now());
    return left.isNegative ? Duration.zero : left;
  }
}

BreakStatus _status(dynamic body) =>
    BreakStatus.fromJson(((body as Map)['data'] as Map).cast<String, dynamic>());

Future<BreakStatus> fetchBreakStatus() async =>
    _status((await dio.get(APIEndpoints.heroBreakCurrent)).data);

Future<BreakStatus> startLunchBreak() async =>
    _status((await dio.post(APIEndpoints.heroBreakLunchStart)).data);

Future<BreakStatus> finishBreak() async =>
    _status((await dio.post(APIEndpoints.heroBreakFinish)).data);
