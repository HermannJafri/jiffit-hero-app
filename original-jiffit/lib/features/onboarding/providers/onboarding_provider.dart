import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/constants.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/api_error.dart';

class OnboardingState {
  final String? language;
  final String? name;
  final List<int> jobRoleIds;
  final int? cityId;
  final String? cityName;
  final int? hubId;
  final String? hubName;
  final String? workType;
  final String? vehicleType;
  final String? earningsType;
  final String? discoverySource;
  final String? discoverySourceOther;
  final String? referralCode;
  final bool isSubmitting;
  final String? error;

  const OnboardingState({
    this.language,
    this.name,
    this.jobRoleIds = const [],
    this.cityId,
    this.cityName,
    this.hubId,
    this.hubName,
    this.workType,
    this.vehicleType,
    this.earningsType,
    this.discoverySource,
    this.discoverySourceOther,
    this.referralCode,
    this.isSubmitting = false,
    this.error,
  });

  OnboardingState copyWith({
    String? language,
    String? name,
    List<int>? jobRoleIds,
    int? cityId,
    String? cityName,
    int? hubId,
    String? hubName,
    String? workType,
    String? vehicleType,
    String? earningsType,
    String? discoverySource,
    String? discoverySourceOther,
    String? referralCode,
    bool clearReferralCode = false,
    bool? isSubmitting,
    String? error,
  }) {
    return OnboardingState(
      language: language ?? this.language,
      name: name ?? this.name,
      jobRoleIds: jobRoleIds ?? this.jobRoleIds,
      cityId: cityId ?? this.cityId,
      cityName: cityName ?? this.cityName,
      hubId: hubId ?? this.hubId,
      hubName: hubName ?? this.hubName,
      workType: workType ?? this.workType,
      vehicleType: vehicleType ?? this.vehicleType,
      earningsType: earningsType ?? this.earningsType,
      discoverySource: discoverySource ?? this.discoverySource,
      discoverySourceOther:
          discoverySourceOther ?? this.discoverySourceOther,
      referralCode: clearReferralCode
          ? null
          : referralCode ?? this.referralCode,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: error,
    );
  }
}

class OnboardingNotifier extends StateNotifier<OnboardingState> {
  final Ref _ref;
  OnboardingNotifier(this._ref) : super(const OnboardingState());

  void setLanguage(String lang) => state = state.copyWith(language: lang);
  void setName(String name) => state = state.copyWith(name: name);
  void setJobRoleIds(List<int> ids) => state = state.copyWith(jobRoleIds: ids);
  void setCity(int id, String name) => state = state.copyWith(
    cityId: id,
    cityName: name,
    hubId: null,
    hubName: null,
  );
  void setHub(int id, String name) =>
      state = state.copyWith(hubId: id, hubName: name);
  void setWorkType(String type) => state = state.copyWith(workType: type);
  void setVehicleType(String type) => state = state.copyWith(vehicleType: type);
  void setEarningsType(String type) =>
      state = state.copyWith(earningsType: type);
  void setDiscoverySource(String source, {String? other}) =>
      state = state.copyWith(
        discoverySource: source,
        discoverySourceOther: other,
      );
  void setReferralCode(String code) =>
      state = state.copyWith(referralCode: code);
  void clearReferralCode() => state = state.copyWith(clearReferralCode: true);
  void reset() => state = const OnboardingState();

  Future<void> submitProfile() async {
    state = state.copyWith(isSubmitting: true, error: null);
    try {
      await dio.put(
        APIEndpoints.updateProfile,
        data: {
          // The last sign-up answer leads to the profile form; only its
          // Submit sends the hero for verification.
          'submitSeparately': true,
          if (state.name != null) 'name': state.name,
          if (state.language != null) 'language': state.language,
          if (state.jobRoleIds.isNotEmpty) 'jobRoleIds': state.jobRoleIds,
          if (state.cityId != null) 'cityId': state.cityId,
          if (state.hubId != null) 'hubId': state.hubId,
          if (state.workType != null) 'workType': state.workType,
          if (state.vehicleType != null) 'vehicleType': state.vehicleType,
          if (state.earningsType != null) 'earningsType': state.earningsType,
          if (state.discoverySource != null)
            'discoverySource': state.discoverySource,
          if (state.discoverySourceOther != null)
            'discoverySourceOther': state.discoverySourceOther,
        },
      );

      // Refresh hero state from server
      await _ref.read(authProvider.notifier).refreshHero();
      state = state.copyWith(isSubmitting: false);
    } on Exception catch (e) {
      state = state.copyWith(isSubmitting: false, error: apiErrorMessage(e));
      rethrow;
    }
  }
}

final onboardingProvider =
    StateNotifierProvider<OnboardingNotifier, OnboardingState>((ref) {
      final notifier = OnboardingNotifier(ref);
      ref.listen<AuthState>(authProvider, (previous, next) {
        if (next.hero == null) notifier.reset();
      });
      return notifier;
    });

// City list provider
final citiesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final res = await dio.get(APIEndpoints.cities);
  final cities = res.data['data'] as List;
  return cities.cast<Map<String, dynamic>>();
});

// Hubs for selected city
final hubsProvider = FutureProvider.family<List<Map<String, dynamic>>, int>((
  ref,
  cityId,
) async {
  final res = await dio.get(APIEndpoints.hubs(cityId));
  final hubs = res.data['data'] as List;
  return hubs.cast<Map<String, dynamic>>();
});

List<Map<String, dynamic>> _fallbackJobRoles() {
  return [
    for (var i = 0; i < kJobRoles.length; i++)
      {'id': i + 1, 'name': kJobRoles[i]},
  ];
}

// Job roles from backend (admin managed), with a local dev fallback.
final jobRolesProvider = FutureProvider<List<Map<String, dynamic>>>((
  ref,
) async {
  try {
    final res = await dio.get(APIEndpoints.jobRolesPublic);
    final roles = (res.data['data'] as List).cast<Map<String, dynamic>>();
    return roles.isNotEmpty ? roles : _fallbackJobRoles();
  } on DioException catch (e) {
    final status = e.response?.statusCode;
    final shouldFallback =
        status == 404 ||
        e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout;

    if (!shouldFallback) rethrow;
    return _fallbackJobRoles();
  }
});
