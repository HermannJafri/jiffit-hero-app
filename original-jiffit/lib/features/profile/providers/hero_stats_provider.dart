import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class HeroStats {
  final int completedOrders;
  final int onTimeCompleted;
  /// Null when there is nothing to judge it against.
  ///
  /// On-time is only answerable for bookings, which carry a slot to have been
  /// late against; a subscription visit records the day it was done and no
  /// time. A hero whose work is all visits has no percentage, and printing 0%
  /// for that reads as a hero who is never on time.
  final int? onTimePct;
  final int totalAssigned;

  const HeroStats({
    this.completedOrders = 0,
    this.onTimeCompleted = 0,
    this.onTimePct,
    this.totalAssigned = 0,
  });

  factory HeroStats.fromJson(Map<String, dynamic> j) => HeroStats(
        completedOrders: (j['completedOrders'] as num?)?.toInt() ?? 0,
        onTimeCompleted: (j['onTimeCompleted'] as num?)?.toInt() ?? 0,
        onTimePct: (j['onTimePct'] as num?)?.toInt(),
        totalAssigned: (j['totalAssigned'] as num?)?.toInt() ?? 0,
      );
}

final heroStatsProvider = FutureProvider<HeroStats>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.myStats);
    return HeroStats.fromJson(res.data['data'] as Map<String, dynamic>);
  } catch (_) {
    return const HeroStats();
  }
});
