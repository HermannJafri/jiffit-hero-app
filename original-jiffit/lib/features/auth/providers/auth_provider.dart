import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/app_language.dart';
import '../../../core/auth_exceptions.dart';
import '../../../core/device_installation.dart';
import '../../../core/hero_session_events.dart';
import '../../../core/hero_session_store.dart';
import '../models/hero_auth_outcome.dart';
import '../models/hero_model.dart';

class AuthState {
  final HeroModel? hero;
  final HeroAuthOutcome? outcome;
  final String? accessToken;
  final bool isLoading;
  final String? error;
  final String? devOtp;

  const AuthState({
    this.hero,
    this.outcome,
    this.accessToken,
    this.isLoading = false,
    this.error,
    this.devOtp,
  });

  AuthState copyWith({
    HeroModel? hero,
    HeroAuthOutcome? outcome,
    String? accessToken,
    bool? isLoading,
    String? error,
    String? devOtp,
    bool clearDevOtp = false,
  }) {
    return AuthState(
      hero: hero ?? this.hero,
      outcome: outcome ?? this.outcome,
      accessToken: accessToken ?? this.accessToken,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      devOtp: clearDevOtp ? null : devOtp ?? this.devOtp,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final Dio _client;
  final Future<HeroSessionStore> Function() _storeLoader;
  final Future<void> Function(String?) _languageSync;
  final Future<void> Function() _registerDevice;
  final Future<void> Function() _unregisterDevice;
  late final StreamSubscription<HeroSessionEvent> _sessionEvents;
  Future<HeroAuthOutcome>? _verifyInFlight;
  HeroAuthOutcome? _lastOutcome;
  bool _verifySucceeded = false;

  AuthNotifier({
    Dio? client,
    Future<HeroSessionStore> Function()? storeLoader,
    Future<void> Function(String?)? languageSync,
    Future<void> Function()? registerDevice,
    Future<void> Function()? unregisterDevice,
  }) : _client = client ?? dio,
       _storeLoader = storeLoader ?? loadHeroSessionStore,
       _languageSync =
           languageSync ?? AppLanguageController.instance.syncFromHeroLanguage,
       _registerDevice = registerDevice ?? registerCurrentHeroDevice,
       _unregisterDevice = unregisterDevice ?? unregisterCurrentHeroDevice,
       super(const AuthState()) {
    _sessionEvents = heroSessionEvents.stream.listen(_handleSessionEvent);
  }

  void _handleSessionEvent(HeroSessionEvent event) {
    if (event is HeroSessionCleared) {
      state = const AuthState();
      _verifySucceeded = false;
      _lastOutcome = null;
    } else if (event is HeroSessionRefreshed) {
      final hero = HeroModel.fromJson(event.hero);
      final outcome = HeroAuthOutcome.fromJson(event.outcome);
      state = AuthState(
        hero: hero,
        outcome: outcome,
        accessToken: event.accessToken,
      );
    }
  }

  Future<void> loadFromStorage() async {
    final store = await _storeLoader();
    final cached = await store.load();
    if (cached == null) {
      state = const AuthState();
      return;
    }

    final cachedHero = HeroModel.fromJson(cached.hero);
    final cachedOutcome = HeroAuthOutcome.fromJson(cached.outcome);
    state = AuthState(
      hero: cachedHero,
      outcome: cachedOutcome,
      accessToken: cached.accessToken,
      isLoading: true,
    );

    try {
      final res = await _client.get(APIEndpoints.getMe);
      final data = res.data['data'] as Map<String, dynamic>;
      final heroJson = data['hero'] as Map<String, dynamic>;
      final outcomeJson = heroOutcomeFields(data);
      await store.persist(
        StoredHeroSession(
          accessToken: cached.accessToken,
          refreshToken: cached.refreshToken,
          hero: heroJson,
          outcome: outcomeJson,
        ),
      );
      final hero = HeroModel.fromJson(heroJson);
      state = AuthState(
        hero: hero,
        outcome: HeroAuthOutcome.fromJson(outcomeJson),
        accessToken: cached.accessToken,
      );
      _syncLanguageInBackground(hero.language);
      _registerDeviceInBackground();
    } catch (error) {
      if (isDefinitiveHeroSessionFailure(error)) {
        await store.clear(deleteFcmToken: true);
        state = const AuthState();
      } else {
        state = state.copyWith(isLoading: false);
      }
    }
  }

  Future<void> sendOtp(String phone) async {
    _verifySucceeded = false;
    _lastOutcome = null;
    state = state.copyWith(isLoading: true, error: null, clearDevOtp: true);
    try {
      final res = await _client.post(
        APIEndpoints.sendOtp,
        data: {'phone': phone, 'deviceId': await getOrCreateInstallationId()},
        options: Options(extra: const {'disableAuthRetry': true}),
      );
      final devOtp = res.data['data']?['devOtp'] as String?;
      state = state.copyWith(isLoading: false, devOtp: devOtp);
    } catch (error) {
      state = state.copyWith(isLoading: false, error: error.toString());
      rethrow;
    }
  }

  Future<HeroAuthOutcome> verifyOtp(
    String phone,
    String otp, {
    String? referralCode,
  }) {
    if (_verifySucceeded && _lastOutcome != null) {
      return Future.value(_lastOutcome!);
    }
    final active = _verifyInFlight;
    if (active != null) return active;
    final operation = _performVerifyOtp(phone, otp, referralCode: referralCode);
    _verifyInFlight = operation;
    operation
        .then<void>(
          (outcome) {
            _verifySucceeded = true;
            _lastOutcome = outcome;
          },
          onError: (Object error, StackTrace _) {
            state = state.copyWith(isLoading: false, error: error.toString());
          },
        )
        .whenComplete(() => _verifyInFlight = null);
    return operation;
  }

  Future<HeroAuthOutcome> _performVerifyOtp(
    String phone,
    String otp, {
    String? referralCode,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    final res = await _client.post(
      APIEndpoints.verifyOtp,
      data: {
        'phone': phone,
        'otp': otp,
        'deviceId': await getOrCreateInstallationId(),
        if (referralCode != null && referralCode.trim().isNotEmpty)
          'referralCode': referralCode.trim().toUpperCase(),
      },
      options: Options(extra: const {'disableAuthRetry': true}),
    );

    try {
      final data = res.data['data'] as Map<String, dynamic>;
      final heroJson = data['hero'] as Map<String, dynamic>;
      final outcomeJson = heroOutcomeFields(data);
      final hero = HeroModel.fromJson(heroJson);
      final outcome = HeroAuthOutcome.fromJson(outcomeJson);
      final accessToken = data['accessToken'] as String;
      final refreshToken = data['refreshToken'] as String;
      final store = await _storeLoader();
      await store.persist(
        StoredHeroSession(
          accessToken: accessToken,
          refreshToken: refreshToken,
          hero: heroJson,
          outcome: outcomeJson,
        ),
      );
      state = AuthState(hero: hero, outcome: outcome, accessToken: accessToken);
      _syncLanguageInBackground(hero.language);
      _registerDeviceInBackground();
      return outcome;
    } catch (_) {
      await (await _storeLoader()).clear(deleteFcmToken: true);
      state = const AuthState();
      throw const HeroSessionSetupException();
    }
  }

  Future<void> refreshHero() async {
    try {
      final res = await _client.get(APIEndpoints.getMe);
      final data = res.data['data'] as Map<String, dynamic>;
      final heroJson = data['hero'] as Map<String, dynamic>;
      final outcomeJson = heroOutcomeFields(data);
      final store = await _storeLoader();
      final cached = await store.load();
      if (cached != null) {
        await store.persist(
          StoredHeroSession(
            accessToken: cached.accessToken,
            refreshToken: cached.refreshToken,
            hero: heroJson,
            outcome: outcomeJson,
          ),
        );
      }
      final hero = HeroModel.fromJson(heroJson);
      state = state.copyWith(
        hero: hero,
        outcome: HeroAuthOutcome.fromJson(outcomeJson),
      );
      _syncLanguageInBackground(hero.language);
    } catch (error) {
      if (isDefinitiveHeroSessionFailure(error)) {
        await (await _storeLoader()).clear(deleteFcmToken: true);
        state = const AuthState();
        heroSessionEvents.add(const HeroSessionCleared());
      }
    }
  }

  Future<void> updateLanguage(String language) async {
    // submitSeparately: switching language is not sending the profile in.
    await _client.put(
      APIEndpoints.updateProfile,
      data: {'language': language, 'submitSeparately': true},
    );
    await refreshHero();
    await AppLanguageController.instance.setLanguageCode(language);
  }

  Future<void> logout() async {
    final store = await _storeLoader();
    final session = await store.load();
    try {
      await _unregisterDevice();
    } catch (_) {}
    if (session != null) {
      try {
        await _client.post(
          APIEndpoints.logout,
          data: {
            'refreshToken': session.refreshToken,
            // Lets the server drop this phone from the hero's devices even when
            // the unregister call above could not get through.
            'installationId': await getOrCreateInstallationId(),
          },
          options: Options(extra: const {'disableAuthRetry': true}),
        );
      } catch (_) {}
    }
    await store.clear(deleteFcmToken: true);
    _verifySucceeded = false;
    _lastOutcome = null;
    state = const AuthState();
    heroSessionEvents.add(const HeroSessionCleared());
  }

  void _syncLanguageInBackground(String? language) {
    unawaited(_languageSync(language).catchError((_) {}));
  }

  void _registerDeviceInBackground() {
    unawaited(_registerDevice().catchError((_) {}));
  }

  bool get isLoggedIn => state.hero != null;

  @override
  void dispose() {
    _sessionEvents.cancel();
    super.dispose();
  }
}

bool isDefinitiveHeroSessionFailure(Object error) {
  if (error is! DioException) return false;
  return const {401, 403, 410}.contains(error.response?.statusCode);
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(),
);
