import 'package:dio/dio.dart';
import 'api_endpoints.dart';
import 'hero_session_events.dart';
import 'hero_session_store.dart';
import 'secure_token_storage.dart';

bool shouldRetryHeroRequest(RequestOptions options, int? statusCode) {
  if (statusCode != 401 || options.extra['disableAuthRetry'] == true) {
    return false;
  }
  final path = options.path;
  const sensitive = {
    APIEndpoints.sendOtp,
    APIEndpoints.verifyOtp,
    APIEndpoints.refreshToken,
    APIEndpoints.logout,
  };
  return !sensitive.any(
    (endpoint) => path == endpoint || path.endsWith(endpoint),
  );
}

Map<String, dynamic> heroOutcomeFields(Map<String, dynamic> data) => {
  'applicationStatus': data['applicationStatus'],
  'requiresOnboarding': data['requiresOnboarding'],
  'onboardingStep': data['onboardingStep'],
  'profileComplete': data['profileComplete'],
  'accessLevel': data['accessLevel'],
  'isVerified': data['isVerified'],
  'isActive': data['isActive'],
  'isBlacklisted': data['isBlacklisted'],
  // What the office still needs before this hero can be verified.
  'profile': data['profile'],
};

String? _heroAccountErrorCode(DioException error) {
  final data = error.response?.data;
  if (data is! Map || data['errors'] is! Map) return null;
  final raw = (data['errors'] as Map)['code'];
  if (raw is List && raw.isNotEmpty) return raw.first?.toString();
  return raw?.toString();
}

bool isDefinitiveBlockedHeroResponse(DioException error) => const {
  'HERO_INACTIVE',
  'HERO_BLACKLISTED',
  'HERO_SUSPENDED',
  'HERO_DELETED',
  'HERO_UNAVAILABLE',
}.contains(_heroAccountErrorCode(error));

Dio createDio({
  Dio? refreshClient,
  Future<HeroSessionStore> Function()? sessionStoreLoader,
}) {
  final storeLoader = sessionStoreLoader ?? loadHeroSessionStore;
  final dio = Dio(
    BaseOptions(
      baseUrl: APIEndpoints.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        // SECURITY (CWE-312): read from the Android Keystore / iOS Keychain,
        // not the plaintext SharedPreferences XML file used previously.
        final token = await secureTokenStorage.readAccessToken();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        if (isDefinitiveBlockedHeroResponse(error)) {
          await (await storeLoader()).clear(deleteFcmToken: true);
          heroSessionEvents.add(const HeroSessionCleared());
          return handler.next(error);
        }
        if (shouldRetryHeroRequest(
          error.requestOptions,
          error.response?.statusCode,
        )) {
          final store = await storeLoader();
          final session = await store.load();
          if (session != null) {
            String newToken;
            try {
              final refreshDio =
                  refreshClient ??
                  Dio(BaseOptions(baseUrl: APIEndpoints.baseUrl));
              final res = await refreshDio.post(
                APIEndpoints.refreshToken,
                data: {'refreshToken': session.refreshToken},
              );
              final data = res.data['data'] as Map<String, dynamic>;
              newToken = data['accessToken'] as String;
              final hero = data['hero'] as Map<String, dynamic>;
              final outcome = heroOutcomeFields(data);
              await store.updateAfterRefresh(
                accessToken: newToken,
                hero: hero,
                outcome: outcome,
              );
              heroSessionEvents.add(
                HeroSessionRefreshed(newToken, hero, outcome),
              );
            } catch (refreshError) {
              // Only a refresh the server actually refused ends the session.
              // Any failure used to: a hero on weak mobile data whose token
              // happened to expire lost the session to one dropped request,
              // and from then on every tap answered "Unauthorized" with no
              // token sent at all — at a customer's door, unable to mark on
              // the way or arrived (4 Oct 2026, JB-20261003-674481). A refresh
              // that never reached the server, or that the server could not
              // answer, keeps the session; the next call tries again.
              final refused = refreshError is DioException &&
                  (refreshError.response?.statusCode == 401 ||
                      refreshError.response?.statusCode == 403);
              if (refused) {
                await store.clear(deleteFcmToken: true);
                heroSessionEvents.add(const HeroSessionCleared());
                return handler.next(error);
              }
              // Say what actually went wrong — usually no connection — rather
              // than the 401 that started it.
              return handler.next(
                refreshError is DioException ? refreshError : error,
              );
            }
            // The retry is outside that try on purpose: the job's own answer
            // (a 403 for a booking that moved on, a dropped connection) is the
            // job's problem, not a reason to sign the hero out.
            error.requestOptions.headers['Authorization'] = 'Bearer $newToken';
            error.requestOptions.extra['disableAuthRetry'] = true;
            try {
              return handler.resolve(await dio.fetch(error.requestOptions));
            } on DioException catch (retryError) {
              return handler.next(retryError);
            }
          } else {
            heroSessionEvents.add(const HeroSessionCleared());
          }
        }
        handler.next(error);
      },
    ),
  );

  return dio;
}

final dio = createDio();
