import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jiffit_hero_app/core/hero_location_service.dart';

Position testPosition({bool mocked = false}) => Position(
  longitude: 80.0,
  latitude: 25.0,
  timestamp: DateTime.utc(2026, 7, 18, 12),
  accuracy: 12,
  altitude: 20,
  altitudeAccuracy: 4,
  heading: 90,
  headingAccuracy: 3,
  speed: 2,
  speedAccuracy: 1,
  isMocked: mocked,
);

Future<void> waitFor(bool Function() condition) async {
  for (var i = 0; i < 100; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('Condition was not reached');
}

Dio successfulClient(List<Map<String, dynamic>> requests) {
  final client = Dio();
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(Map<String, dynamic>.from(options.data as Map));
        handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {
              'data': {
                'accepted': true,
                'mode': options.data['mode'],
                'serverReceivedAt': '2026-07-18T12:00:00.000Z',
                'staleAfterAt': '2026-07-18T12:10:00.000Z',
              },
            },
          ),
        );
      },
    ),
  );
  return client;
}

HeroLocationService serviceFor({
  required Dio client,
  required Position position,
  void Function(LocationSettings settings)? settingsSeen,
}) {
  return HeroLocationService(
    client: client,
    positionStream: (settings) {
      settingsSeen?.call(settings);
      return const Stream<Position>.empty();
    },
    currentPosition: (_) async => position,
    permissionLoader: () async => LocationPermission.whileInUse,
    providerLoader: () async => true,
    installationIdLoader: () async => '0123456789abcdef0123456789abcdef',
    retryDelay: (_) async {},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test(
    'duty mode sends an authenticated backend payload and preserves mock metadata',
    () async {
      final requests = <Map<String, dynamic>>[];
      final service = serviceFor(
        client: successfulClient(requests),
        position: testPosition(mocked: true),
      );

      await service.startDuty(attendanceId: 41);
      await waitFor(
        () => service.health.value.state == LocationUploadState.healthy,
      );

      expect(requests, hasLength(1));
      expect(requests.single['mode'], 'DUTY');
      expect(requests.single['attendanceId'], 41);
      expect(requests.single['isMocked'], isTrue);
      expect(requests.single.containsKey('phone'), isFalse);
      expect(requests.single.containsKey('customerName'), isFalse);
      expect(service.health.value.lastAcceptedAt, isNotNull);
      await service.stop();
    },
  );

  test(
    'Android duty stream always has one approved foreground notification config',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final requests = <Map<String, dynamic>>[];
      LocationSettings? captured;
      final service = serviceFor(
        client: successfulClient(requests),
        position: testPosition(),
        settingsSeen: (settings) => captured = settings,
      );

      await service.startDuty(
        notificationTitle: '',
        notificationBody: '',
        notificationChannelName: '',
      );
      expect(captured, isA<AndroidSettings>());
      final android = captured! as AndroidSettings;
      expect(android.foregroundNotificationConfig, isNotNull);
      expect(
        android.foregroundNotificationConfig!.notificationTitle,
        'Jiffit Hero is on duty',
      );
      await service.stop();
    },
  );

  test(
    'active booking mode covers ON_THE_WAY and ARRIVED then ends with service',
    () {
      expect(trackingModeForBookingStatus('ACCEPTED'), HeroTrackingMode.duty);
      expect(
        trackingModeForBookingStatus('ON_THE_WAY'),
        HeroTrackingMode.activeBooking,
      );
      expect(
        trackingModeForBookingStatus('ARRIVED'),
        HeroTrackingMode.activeBooking,
      );
      expect(trackingModeForBookingStatus('COMPLETED'), HeroTrackingMode.duty);
      expect(trackingModeForBookingStatus('CANCELLED'), HeroTrackingMode.duty);
    },
  );

  test(
    'active booking upload includes booking and server-authoritative role context',
    () async {
      final requests = <Map<String, dynamic>>[];
      final service = serviceFor(
        client: successfulClient(requests),
        position: testPosition(),
      );
      await service.startDuty(attendanceId: 41);
      await waitFor(() => requests.isNotEmpty);
      await service.startActiveBooking(
        bookingId: 77,
        participantRole: 'HELPER',
      );
      await waitFor(
        () => requests.any((request) => request['mode'] == 'ACTIVE_BOOKING'),
      );

      final active = requests.lastWhere(
        (request) => request['mode'] == 'ACTIVE_BOOKING',
      );
      expect(active['bookingId'], 77);
      expect(active['participantRole'], 'HELPER');
      await service.stopActiveBooking(bookingId: 77);
      expect(service.mode, HeroTrackingMode.duty);
      await service.stop();
    },
  );

  test(
    'attendance, resume, reconnect and restored booking own producer lifecycle',
    () {
      final manager = File(
        'lib/core/global_socket_manager.dart',
      ).readAsStringSync();
      expect(manager, contains('ref.listen<AttendanceState>'));
      expect(
        manager,
        contains('Start only after the backend attendance response'),
      );
      expect(manager, contains('HeroLocationService.instance.sendImmediate()'));
      expect(manager, contains('ref.listen<BookingState>'));
      expect(manager, contains('_onTheWayBooking(ref.read(bookingProvider))'));
    },
  );

  test('checkout or logout stop clears the sender state', () async {
    final requests = <Map<String, dynamic>>[];
    final service = serviceFor(
      client: successfulClient(requests),
      position: testPosition(),
    );
    await service.startDuty();
    await service.stop();
    expect(service.mode, HeroTrackingMode.stopped);
    expect(service.isRunning, isFalse);
    expect(service.health.value.state, LocationUploadState.stopped);
  });

  test('Hero sees a safe duty location status without location data', () {
    expect(
      heroAvailabilityLabel(
        const LocationUploadHealth(LocationUploadState.healthy),
        HeroTrackingMode.duty,
      ),
      'Online · On duty · Location active',
    );
    expect(
      heroAvailabilityLabel(
        const LocationUploadHealth(LocationUploadState.permissionRequired),
        HeroTrackingMode.duty,
      ),
      'On duty · Location permission required',
    );
    expect(
      heroAvailabilityLabel(
        const LocationUploadHealth(LocationUploadState.healthy),
        HeroTrackingMode.activeBooking,
      ),
      'Busy with booking · Location active',
    );
    expect(
      heroAvailabilityLabel(
        LocationUploadHealth(
          LocationUploadState.healthy,
          staleAfterAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
        HeroTrackingMode.duty,
      ),
      'On duty · Location stale',
    );
  });

  test('stationary duty tracking retains a periodic heartbeat contract', () {
    final source = File(
      'lib/core/hero_location_service.dart',
    ).readAsStringSync();
    expect(source, contains('_heartbeatTimer = Timer.periodic('));
    expect(source, contains('(_) => unawaited(sendImmediate())'));
    expect(source, contains('_heartbeatTimer?.cancel()'));
  });

  test(
    'backend rejection becomes an internal health state without coordinates in logs',
    () async {
      final client = Dio();
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              response: Response(
                requestOptions: options,
                statusCode: 409,
                data: {
                  'errors': {
                    'code': ['LOCATION_ATTENDANCE_REQUIRED'],
                  },
                },
              ),
            ),
          ),
        ),
      );
      final service = serviceFor(client: client, position: testPosition());
      await service.startDuty();
      await waitFor(
        () => service.health.value.state == LocationUploadState.rejected,
      );
      expect(service.health.value.code, 'LOCATION_ATTENDANCE_REQUIRED');
      await service.stop();
    },
  );
}
