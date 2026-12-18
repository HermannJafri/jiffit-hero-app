import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';

// ─── Models ──────────────────────────────────────────────────────────────────

class IncentiveTier {
  final int id;
  final double targetRevenue;
  final double bonusAmount;
  final String? label;
  final int sortOrder;

  const IncentiveTier({
    required this.id,
    required this.targetRevenue,
    required this.bonusAmount,
    this.label,
    required this.sortOrder,
  });

  factory IncentiveTier.fromJson(Map<String, dynamic> j) => IncentiveTier(
        id: j['id'] as int,
        targetRevenue: (j['targetRevenue'] as num).toDouble(),
        bonusAmount: (j['bonusAmount'] as num).toDouble(),
        label: j['label'] as String?,
        sortOrder: j['sortOrder'] as int? ?? 0,
      );
}

class IncentivePlan {
  final int id;
  final String planType; // GENERAL | OVERTIME
  final String scope;    // STATE | HUB
  final String name;
  final double overtimeRatePerHour;
  final List<IncentiveTier> tiers;
  final String source; // HUB | STATE

  const IncentivePlan({
    required this.id,
    required this.planType,
    required this.scope,
    required this.name,
    required this.overtimeRatePerHour,
    required this.tiers,
    required this.source,
  });

  factory IncentivePlan.fromJson(Map<String, dynamic> j) => IncentivePlan(
        id: j['id'] as int,
        planType: j['planType'] as String? ?? 'GENERAL',
        scope: j['scope'] as String? ?? 'STATE',
        name: j['name'] as String? ?? '',
        overtimeRatePerHour:
            (j['overtimeRatePerHour'] as num?)?.toDouble() ?? 0,
        tiers: ((j['tiers'] as List?) ?? const [])
            .map((t) => IncentiveTier.fromJson(t as Map<String, dynamic>))
            .toList(),
        source: j['source'] as String? ?? 'STATE',
      );

  /// The tier the hero has already completed (highest whose target ≤ revenue).
  IncentiveTier? earnedTier(double revenue) {
    if (tiers.isEmpty) return null;
    final reached = tiers.where((t) => t.targetRevenue <= revenue).toList();
    if (reached.isEmpty) return null;
    return reached.reduce((a, b) => a.targetRevenue > b.targetRevenue ? a : b);
  }

  /// The next tier the hero hasn't reached yet.
  IncentiveTier? nextTier(double revenue) {
    final pending = tiers.where((t) => t.targetRevenue > revenue).toList();
    if (pending.isEmpty) return null;
    return pending.reduce((a, b) => a.targetRevenue < b.targetRevenue ? a : b);
  }
}

// ─── State ───────────────────────────────────────────────────────────────────

class HeroIncentiveState {
  final IncentivePlan? general;
  final IncentivePlan? overtime;
  final double todayRevenue;
  final bool isLoading;

  const HeroIncentiveState({
    this.general,
    this.overtime,
    this.todayRevenue = 0,
    this.isLoading = false,
  });

  HeroIncentiveState copyWith({
    IncentivePlan? general,
    IncentivePlan? overtime,
    double? todayRevenue,
    bool? isLoading,
  }) =>
      HeroIncentiveState(
        general: general ?? this.general,
        overtime: overtime ?? this.overtime,
        todayRevenue: todayRevenue ?? this.todayRevenue,
        isLoading: isLoading ?? this.isLoading,
      );
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class HeroIncentiveNotifier extends StateNotifier<HeroIncentiveState> {
  HeroIncentiveNotifier() : super(const HeroIncentiveState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true);
    try {
      final res = await dio.get(APIEndpoints.heroIncentivesMe);
      final data = res.data['data'] as Map<String, dynamic>;
      state = HeroIncentiveState(
        general: data['general'] != null
            ? IncentivePlan.fromJson(data['general'] as Map<String, dynamic>)
            : null,
        overtime: data['overtime'] != null
            ? IncentivePlan.fromJson(data['overtime'] as Map<String, dynamic>)
            : null,
        todayRevenue:
            (data['todayRevenue'] as num?)?.toDouble() ?? 0,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(isLoading: false);
    }
  }
}

final heroIncentiveProvider =
    StateNotifierProvider<HeroIncentiveNotifier, HeroIncentiveState>(
  (ref) => HeroIncentiveNotifier(),
);
