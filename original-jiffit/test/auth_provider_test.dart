import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/auth_exceptions.dart';
import 'package:jiffit_hero_app/features/auth/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/hero_auth_test_support.dart';

Dio testDio(FutureOr<Response<dynamic>> Function(RequestOptions) respond) {
  final client = Dio();
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        try {
          handler.resolve(await respond(options));
        } on DioException catch (error) {
          handler.reject(error);
        }
      },
    ),
  );
  return client;
}

Response<dynamic> success(RequestOptions options, Map<String, dynamic> data) =>
    Response(requestOptions: options, statusCode: 200, data: {'data': data});

DioException failure(
  RequestOptions options,
  int status, {
  String? code,
  DioExceptionType? type,
}) => DioException(
  requestOptions: options,
  type: type ?? DioExceptionType.badResponse,
  response: type == null
      ? Response(
          requestOptions: options,
          statusCode: status,
          data: code == null
              ? null
              : {
                  'errors': {
                    'code': [code],
                  },
                },
        )
      : null,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'provider coalesces rapid verify calls and language sync cannot fail login',
    () async {
      final gate = Completer<void>();
      final store = FakeHeroSessionStore();
      var requests = 0;
      var languageSyncs = 0;
      final client = testDio((options) async {
        requests++;
        await gate.future;
        return success(options, heroAuthData());
      });
      final notifier = AuthNotifier(
        client: client,
        storeLoader: () async => store,
        languageSync: (_) async {
          languageSyncs++;
          throw StateError('language unavailable');
        },
        registerDevice: () async {},
      );

      final first = notifier.verifyOtp('9876543210', '123456');
      final duplicate = notifier.verifyOtp('9876543210', '123456');
      gate.complete();
      final outcomes = await Future.wait([first, duplicate]);
      await Future<void>.delayed(Duration.zero);

      expect(requests, 1);
      expect(store.persistCalls, 1);
      expect(outcomes[0].accessLevel, 'VERIFIED');
      expect(outcomes[1].accessLevel, 'VERIFIED');
      expect(notifier.state.hero?.id, 7);
      expect(languageSyncs, 1);
      notifier.dispose();
    },
  );

  test('failed verification permits a later retry', () async {
    final store = FakeHeroSessionStore();
    var requests = 0;
    final client = testDio((options) {
      requests++;
      if (requests == 1) throw failure(options, 400, code: 'OTP_INVALID');
      return success(options, heroAuthData());
    });
    final notifier = AuthNotifier(
      client: client,
      storeLoader: () async => store,
      languageSync: (_) async {},
      registerDevice: () async {},
    );

    await expectLater(
      notifier.verifyOtp('9876543210', '111111'),
      throwsA(isA<DioException>()),
    );
    expect(
      (await notifier.verifyOtp('9876543210', '222222')).accessLevel,
      'VERIFIED',
    );
    expect(requests, 2);
    notifier.dispose();
  });

  test(
    'session persistence failure clears partial state and is not reported as invalid OTP',
    () async {
      final store = FakeHeroSessionStore()..failPersistence = true;
      final client = testDio((options) => success(options, heroAuthData()));
      final notifier = AuthNotifier(
        client: client,
        storeLoader: () async => store,
        languageSync: (_) async {},
        registerDevice: () async {},
      );

      await expectLater(
        notifier.verifyOtp('9876543210', '123456'),
        throwsA(isA<HeroSessionSetupException>()),
      );
      expect(store.session, isNull);
      expect(notifier.state.hero, isNull);
      notifier.dispose();
    },
  );

  test(
    'transient restore failure preserves a complete cached session',
    () async {
      final store = FakeHeroSessionStore(storedHeroSession());
      final client = testDio(
        (options) =>
            throw failure(options, 0, type: DioExceptionType.connectionTimeout),
      );
      final notifier = AuthNotifier(
        client: client,
        storeLoader: () async => store,
      );

      await notifier.loadFromStorage();

      expect(notifier.state.hero?.id, 7);
      expect(notifier.state.outcome?.accessLevel, 'VERIFIED');
      expect(store.clearCalls, 0);
      notifier.dispose();
    },
  );

  test('definitive account denial clears the cached session', () async {
    final store = FakeHeroSessionStore(storedHeroSession());
    final client = testDio(
      (options) => throw failure(options, 403, code: 'HERO_BLACKLISTED'),
    );
    final notifier = AuthNotifier(
      client: client,
      storeLoader: () async => store,
    );

    await notifier.loadFromStorage();

    expect(notifier.state.hero, isNull);
    expect(store.session, isNull);
    expect(store.deletedFcmToken, isTrue);
    notifier.dispose();
  });

  test(
    'logout attempts revoke and device removal but always clears local state',
    () async {
      final store = FakeHeroSessionStore(storedHeroSession());
      var revokeCalls = 0;
      var deviceRemovals = 0;
      final client = testDio((options) {
        revokeCalls++;
        throw failure(options, 503);
      });
      final notifier = AuthNotifier(
        client: client,
        storeLoader: () async => store,
        unregisterDevice: () async => deviceRemovals++,
      );

      await notifier.logout();

      expect(revokeCalls, 1);
      expect(deviceRemovals, 1);
      expect(store.session, isNull);
      expect(store.deletedFcmToken, isTrue);
      notifier.dispose();
    },
  );
}
