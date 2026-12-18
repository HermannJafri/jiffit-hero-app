import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/api_client.dart';
import 'package:jiffit_hero_app/core/api_endpoints.dart';
import 'package:jiffit_hero_app/core/hero_session_events.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/hero_auth_test_support.dart';

class ChallengeThenSuccessAdapter implements HttpClientAdapter {
  int calls = 0;
  String? retryAuthorization;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (calls == 1) {
      return ResponseBody.fromString(
        jsonEncode({'message': 'expired'}),
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    retryAuthorization = options.headers['Authorization']?.toString();
    return ResponseBody.fromString(
      jsonEncode({'ok': true}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class AlwaysUnauthorizedAdapter implements HttpClientAdapter {
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode({'message': 'unauthorized'}),
      401,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  // SharedPreferences reaches the platform over a method channel, which needs
  // a binding to carry it. Without this the store fails on its first write
  // rather than on anything the test is actually asserting.
  TestWidgetsFlutterBinding.ensureInitialized();
  useInMemorySecureStorage();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'verify OTP and other sensitive auth POSTs are never automatically replayed',
    () {
      for (final path in const [
        APIEndpoints.sendOtp,
        APIEndpoints.verifyOtp,
        APIEndpoints.refreshToken,
        APIEndpoints.logout,
      ]) {
        expect(
          shouldRetryHeroRequest(
            RequestOptions(path: path, method: 'POST'),
            401,
          ),
          isFalse,
        );
      }
      expect(
        shouldRetryHeroRequest(RequestOptions(path: '/hero/bookings'), 401),
        isTrue,
      );
      expect(
        shouldRetryHeroRequest(
          RequestOptions(
            path: '/hero/bookings',
            extra: {'disableAuthRetry': true},
          ),
          401,
        ),
        isFalse,
      );
    },
  );

  test(
    'refresh retry updates storage and publishes provider synchronization event',
    () async {
      final store = FakeHeroSessionStore(storedHeroSession());
      final refreshClient = Dio();
      var refreshCalls = 0;
      refreshClient.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            refreshCalls++;
            final data = heroAuthData()..['accessToken'] = 'new-access-token';
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'data': data},
              ),
            );
          },
        ),
      );
      final adapter = ChallengeThenSuccessAdapter();
      final client = createDio(
        refreshClient: refreshClient,
        sessionStoreLoader: () async => store,
      )..httpClientAdapter = adapter;
      final event = heroSessionEvents.stream
          .where((value) => value is HeroSessionRefreshed)
          .first;

      final response = await client.get('/hero/bookings');
      final refreshed = await event as HeroSessionRefreshed;

      expect(response.statusCode, 200);
      expect(refreshCalls, 1);
      expect(adapter.calls, 2);
      expect(adapter.retryAuthorization, 'Bearer new-access-token');
      expect(store.session?.accessToken, 'new-access-token');
      expect(refreshed.accessToken, 'new-access-token');
    },
  );

  test('401 from verify OTP is returned without refresh or replay', () async {
    final store = FakeHeroSessionStore(storedHeroSession());
    final refreshClient = Dio();
    var refreshCalls = 0;
    refreshClient.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          refreshCalls++;
          handler.next(options);
        },
      ),
    );
    final adapter = AlwaysUnauthorizedAdapter();
    final client = createDio(
      refreshClient: refreshClient,
      sessionStoreLoader: () async => store,
    )..httpClientAdapter = adapter;

    await expectLater(
      client.post(
        APIEndpoints.verifyOtp,
        data: {'phone': '9876543210', 'otp': '123456'},
      ),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
    expect(refreshCalls, 0);
  });

  // A token that expires on weak mobile data must not sign the hero out: the
  // session used to be wiped, and every later call went with no token at all.
  test('a refresh that cannot reach the server keeps the session', () async {
    final store = FakeHeroSessionStore(storedHeroSession());
    final refreshClient = Dio();
    refreshClient.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          ),
        ),
      ),
    );
    final client = createDio(
      refreshClient: refreshClient,
      sessionStoreLoader: () async => store,
    )..httpClientAdapter = AlwaysUnauthorizedAdapter();

    await expectLater(
      client.get('/hero/bookings'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.connectionError,
        ),
      ),
    );
    expect(store.session, isNotNull);
  });

  test('a refresh the server refuses ends the session', () async {
    final store = FakeHeroSessionStore(storedHeroSession());
    final refreshClient = Dio();
    refreshClient.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.reject(
          DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 401),
            type: DioExceptionType.badResponse,
          ),
        ),
      ),
    );
    final client = createDio(
      refreshClient: refreshClient,
      sessionStoreLoader: () async => store,
    )..httpClientAdapter = AlwaysUnauthorizedAdapter();

    await expectLater(
      client.get('/hero/bookings'),
      throwsA(isA<DioException>()),
    );
    expect(store.session, isNull);
  });

  test('structured blocked-state response is definitive', () {
    final options = RequestOptions(path: '/hero/bookings');
    final error = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 403,
        data: {
          'errors': {
            'code': ['HERO_SUSPENDED'],
          },
        },
      ),
    );
    expect(isDefinitiveBlockedHeroResponse(error), isTrue);
  });
}
