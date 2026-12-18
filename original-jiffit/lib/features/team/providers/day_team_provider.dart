import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';

/// A hero as the day-team screen shows them.
class DayTeamHero {
  final int id;
  final String? name;
  final String phone;
  final String? photoUrl;
  final String? vehicleType;

  /// How far from you right now; null when either position is unknown.
  final int? distanceMeters;

  const DayTeamHero({
    required this.id,
    required this.name,
    required this.phone,
    this.photoUrl,
    this.vehicleType,
    this.distanceMeters,
  });

  factory DayTeamHero.fromJson(Map<String, dynamic> json) => DayTeamHero(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String?,
        phone: json['phone'] as String? ?? '',
        photoUrl: json['profilePhotoUrl'] as String?,
        vehicleType: json['vehicleType'] as String?,
        distanceMeters: (json['distanceMeters'] as num?)?.toInt(),
      );

  String get displayName => name ?? phone;
}

/// Today's team as the server sees it (hero-day-team.service.ts on the server).
class DayTeamView {
  /// Off: jobs still go to every hero alone, and a team changes nothing yet.
  final bool teamDispatchEnabled;

  /// Off for the few who work alone by design (the early-morning car wash).
  final bool teamEligible;
  final bool punchedIn;

  /// LEAD, PARTNER, or null when not on a team.
  final String? role;
  final DayTeamHero? lead;
  final DayTeamHero? partner;

  /// Heroes punched in and still without a team, nearest first.
  final List<DayTeamHero> candidates;

  const DayTeamView({
    this.teamDispatchEnabled = false,
    this.teamEligible = true,
    this.punchedIn = false,
    this.role,
    this.lead,
    this.partner,
    this.candidates = const [],
  });

  bool get hasTeam => role != null;
  bool get isLead => role == 'LEAD';

  /// The other hero on the team, seen from this hero's side.
  DayTeamHero? get teammate => isLead ? partner : lead;

  factory DayTeamView.fromJson(Map<String, dynamic> json) {
    final team = (json['team'] as Map?)?.cast<String, dynamic>();
    final lead = (team?['lead'] as Map?)?.cast<String, dynamic>();
    final partner = (team?['partner'] as Map?)?.cast<String, dynamic>();
    return DayTeamView(
      teamDispatchEnabled: json['teamDispatchEnabled'] as bool? ?? false,
      teamEligible: json['teamEligible'] as bool? ?? true,
      punchedIn: json['punchedIn'] as bool? ?? false,
      role: json['role'] as String?,
      lead: lead == null ? null : DayTeamHero.fromJson(lead),
      partner: partner == null ? null : DayTeamHero.fromJson(partner),
      candidates: (json['candidates'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => DayTeamHero.fromJson(row.cast<String, dynamic>()))
          .toList(),
    );
  }
}

class DayTeamState {
  final DayTeamView? view;
  final bool loading;

  const DayTeamState({this.view, this.loading = false});
}

class DayTeamNotifier extends StateNotifier<DayTeamState> {
  DayTeamNotifier() : super(const DayTeamState());

  /// A failed refresh keeps what was there: a team does not vanish from the
  /// screen because one request timed out.
  Future<void> load() async {
    state = DayTeamState(view: state.view, loading: true);
    try {
      final res = await dio.get(APIEndpoints.dayTeamMe);
      state = DayTeamState(view: DayTeamView.fromJson((res.data['data'] as Map).cast<String, dynamic>()));
    } catch (_) {
      state = DayTeamState(view: state.view);
    }
  }

  /// This hero leads; [partnerHeroId] is their partner for today. Throws the
  /// server's refusal (already in a team, not punched in…) for the screen.
  Future<void> makeTeam(int partnerHeroId) async {
    final res = await dio.post(APIEndpoints.dayTeamMe, data: {'partnerHeroId': partnerHeroId});
    state = DayTeamState(view: DayTeamView.fromJson((res.data['data'] as Map).cast<String, dynamic>()));
  }

  /// Only the lead, and only with no job in hand; the server says so otherwise.
  Future<void> breakUp() async {
    final res = await dio.delete(APIEndpoints.dayTeamMe);
    state = DayTeamState(view: DayTeamView.fromJson((res.data['data'] as Map).cast<String, dynamic>()));
  }
}

final dayTeamProvider = StateNotifierProvider<DayTeamNotifier, DayTeamState>((ref) => DayTeamNotifier());
