import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';

class HeroWorkSchedule {
  final String kind;
  final String scope;
  final String name;
  final String label;
  final String shiftStart;
  final String shiftEnd;
  final List<String> weeklyOffs;
  final bool isTodayOff;
  final String? scheduleColor;

  const HeroWorkSchedule({
    required this.kind,
    required this.scope,
    required this.name,
    required this.label,
    required this.shiftStart,
    required this.shiftEnd,
    required this.weeklyOffs,
    required this.isTodayOff,
    this.scheduleColor,
  });

  factory HeroWorkSchedule.fromJson(Map<String, dynamic> j) {
    return HeroWorkSchedule(
      kind: j['kind']?.toString() ?? 'DEFAULT',
      scope: j['scope']?.toString() ?? 'GLOBAL',
      name: j['name']?.toString() ?? 'Working shift',
      label: j['label']?.toString() ?? 'Global default',
      shiftStart: j['shiftStart']?.toString() ?? '09:30',
      shiftEnd: j['shiftEnd']?.toString() ?? '18:30',
      weeklyOffs: ((j['weeklyOffs'] as List?) ?? const [])
          .map((day) => day.toString())
          .toList(),
      isTodayOff: j['isTodayOff'] == true,
      scheduleColor: j['scheduleColor']?.toString(),
    );
  }
}

class HeroWorkScheduleState {
  final HeroWorkSchedule? schedule;
  final bool isLoading;

  const HeroWorkScheduleState({
    this.schedule,
    this.isLoading = false,
  });

  HeroWorkScheduleState copyWith({
    HeroWorkSchedule? schedule,
    bool? isLoading,
  }) {
    return HeroWorkScheduleState(
      schedule: schedule ?? this.schedule,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class HeroWorkScheduleNotifier extends StateNotifier<HeroWorkScheduleState> {
  HeroWorkScheduleNotifier() : super(const HeroWorkScheduleState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    try {
      final res = await dio.get(APIEndpoints.heroWorkSchedule);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>();
      state = HeroWorkScheduleState(
        schedule: data == null ? null : HeroWorkSchedule.fromJson(data),
      );
    } catch (_) {
      state = state.copyWith(isLoading: false);
    }
  }
}

final heroWorkScheduleProvider =
    StateNotifierProvider<HeroWorkScheduleNotifier, HeroWorkScheduleState>(
  (ref) => HeroWorkScheduleNotifier(),
);
