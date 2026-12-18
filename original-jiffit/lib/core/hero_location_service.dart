import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'api_endpoints.dart';

enum HeroTrackingMode { stopped, duty, activeBooking }

HeroTrackingMode trackingModeForBookingStatus(String? status) =>
    status == 'ON_THE_WAY' || status == 'ARRIVED'
    ? HeroTrackingMode.activeBooking
    : HeroTrackingMode.duty;

enum LocationUploadState {
  stopped,
  starting,
  healthy,
  retrying,
  permissionRequired,
  providerOff,
  rejected,
  networkUnavailable,
}

@immutable
class LocationUploadHealth {
  final LocationUploadState state;
  final String? code;
  final DateTime? lastAcceptedAt;
  final DateTime? staleAfterAt;

  const LocationUploadHealth(
    this.state, {
    this.code,
    this.lastAcceptedAt,
    this.staleAfterAt,
  });
}

String heroAvailabilityLabel(
  LocationUploadHealth health,
  HeroTrackingMode mode,
) {
  if (mode == HeroTrackingMode.activeBooking) {
    return health.state == LocationUploadState.healthy
        ? 'Busy with booking · Location active'
        : 'Busy with booking · Location update needed';
  }
  if (health.state == LocationUploadState.healthy &&
      health.staleAfterAt != null &&
      !health.staleAfterAt!.isAfter(DateTime.now())) {
    return 'On duty · Location stale';
  }
  return switch (health.state) {
    LocationUploadState.healthy => 'Online · On duty · Location active',
    LocationUploadState.permissionRequired =>
      'On duty · Location permission required',
    LocationUploadState.providerOff => 'On duty · Turn on location services',
    LocationUploadState.retrying || LocationUploadState.networkUnavailable =>
      'On duty · Location update reconnecting',
    LocationUploadState.rejected => 'On duty · Location update rejected',
    LocationUploadState.starting => 'On duty · Starting location',
    LocationUploadState.stopped => 'On duty · Location inactive',
  };
}

@immutable
class LocationAcknowledgement {
  final bool accepted;
  final String mode;
  final DateTime serverReceivedAt;
  final DateTime staleAfterAt;

  const LocationAcknowledgement({
    required this.accepted,
    required this.mode,
    required this.serverReceivedAt,
    required this.staleAfterAt,
  });

  factory LocationAcknowledgement.fromJson(Map<String, dynamic> json) {
    return LocationAcknowledgement(
      accepted: json['accepted'] == true,
      mode: json['mode']?.toString() ?? 'DUTY',
      serverReceivedAt: DateTime.parse(json['serverReceivedAt'].toString()),
      staleAfterAt: DateTime.parse(json['staleAfterAt'].toString()),
    );
  }
}

/// Owns the single Android location stream used for both duty and booking
/// tracking. Location is sent only to the authenticated Jiffit backend; the
/// mobile client no longer writes dashboard location directly to Firestore.
class HeroLocationService {
  HeroLocationService({
    Dio? client,
    Stream<Position> Function(LocationSettings settings)? positionStream,
    Future<Position> Function(LocationSettings settings)? currentPosition,
    Future<LocationPermission> Function()? permissionLoader,
    Future<bool> Function()? providerLoader,
    Future<String> Function()? installationIdLoader,
    Future<void> Function(Duration delay)? retryDelay,
  }) : _client = client ?? dio,
       _positionStream =
           positionStream ??
           ((settings) =>
               Geolocator.getPositionStream(locationSettings: settings)),
       _currentPosition =
           currentPosition ??
           ((settings) =>
               Geolocator.getCurrentPosition(locationSettings: settings)),
       _permissionLoader = permissionLoader ?? Geolocator.checkPermission,
       _providerLoader = providerLoader ?? Geolocator.isLocationServiceEnabled,
       _installationIdLoader = installationIdLoader,
       _retryDelay = retryDelay ?? Future<void>.delayed;

  static final HeroLocationService instance = HeroLocationService();
  static const _installationKey = 'location_installation_id_v1';
  static const _defaultDutyInterval = Duration(minutes: 3);
  static const _activeInterval = Duration(seconds: 10);
  static const _dutyDistanceMeters = 150;
  static const _activeDistanceMeters = 15;

  final Dio _client;
  final Stream<Position> Function(LocationSettings settings) _positionStream;
  final Future<Position> Function(LocationSettings settings) _currentPosition;
  final Future<LocationPermission> Function() _permissionLoader;
  final Future<bool> Function() _providerLoader;
  final Future<String> Function()? _installationIdLoader;
  final Future<void> Function(Duration delay) _retryDelay;
  final ValueNotifier<LocationUploadHealth> health = ValueNotifier(
    const LocationUploadHealth(LocationUploadState.stopped),
  );

  StreamSubscription<Position>? _positionSubscription;
  Timer? _heartbeatTimer;
  HeroTrackingMode _mode = HeroTrackingMode.stopped;
  bool _dutyActive = false;
  bool _sending = false;
  DateTime? _lastAcceptedAt;
  int? _attendanceId;
  int? _bookingId;
  String? _participantRole;
  String _notificationTitle = 'Jiffit Hero is on duty';
  String _notificationBody =
      'Location sharing is active while you are checked in.';
  String _notificationChannelName = 'Duty location tracking';
  Duration _dutyInterval = _defaultDutyInterval;

  HeroTrackingMode get mode => _mode;
  bool get isRunning => _positionSubscription != null;

  Future<void> startDuty({
    int? attendanceId,
    String notificationTitle = 'Jiffit Hero is on duty',
    String notificationBody =
        'Location sharing is active while you are checked in.',
    String notificationChannelName = 'Duty location tracking',
    int updateIntervalSeconds = 180,
  }) async {
    _dutyActive = true;
    _attendanceId = attendanceId;
    _notificationTitle = notificationTitle.trim().isEmpty
        ? 'Jiffit Hero is on duty'
        : notificationTitle.trim();
    _notificationBody = notificationBody.trim().isEmpty
        ? 'Location sharing is active while you are checked in.'
        : notificationBody.trim();
    _notificationChannelName = notificationChannelName.trim().isEmpty
        ? 'Duty location tracking'
        : notificationChannelName.trim();
    _dutyInterval = Duration(seconds: updateIntervalSeconds.clamp(120, 300));
    if (_mode == HeroTrackingMode.activeBooking) return;
    await _configure(HeroTrackingMode.duty);
  }

  Future<void> startActiveBooking({
    required int bookingId,
    required String participantRole,
  }) async {
    if (!_dutyActive || bookingId <= 0) return;
    if (_mode == HeroTrackingMode.activeBooking && _bookingId == bookingId) {
      return;
    }
    _bookingId = bookingId;
    _participantRole = participantRole;
    await _configure(HeroTrackingMode.activeBooking);
  }

  Future<void> stopActiveBooking({int? bookingId}) async {
    if (bookingId != null && _bookingId != bookingId) return;
    _bookingId = null;
    _participantRole = null;
    if (_dutyActive) {
      await _configure(HeroTrackingMode.duty);
    } else {
      await stop();
    }
  }

  Future<void> stop() async {
    _dutyActive = false;
    _bookingId = null;
    _attendanceId = null;
    _participantRole = null;
    _mode = HeroTrackingMode.stopped;
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    health.value = const LocationUploadHealth(LocationUploadState.stopped);
  }

  Future<void> sendImmediate() async {
    if (_mode == HeroTrackingMode.stopped) return;
    try {
      final serviceEnabled = await _providerLoader();
      if (!serviceEnabled) {
        health.value = const LocationUploadHealth(
          LocationUploadState.providerOff,
          code: 'LOCATION_PROVIDER_OFF',
        );
        return;
      }
      final permission = await _permissionLoader();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        health.value = const LocationUploadHealth(
          LocationUploadState.permissionRequired,
          code: 'LOCATION_PERMISSION_REQUIRED',
        );
        return;
      }
      final position = await _currentPosition(
        LocationSettings(
          accuracy: _mode == HeroTrackingMode.activeBooking
              ? LocationAccuracy.high
              : LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 15),
        ),
      );
      await _handlePosition(position);
    } catch (error) {
      _safeDebug('immediate update unavailable', error);
    }
  }

  Future<void> _configure(HeroTrackingMode mode) async {
    if (_mode == mode && _positionSubscription != null) {
      unawaited(sendImmediate());
      return;
    }
    health.value = const LocationUploadHealth(LocationUploadState.starting);
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _mode = mode;

    final active = mode == HeroTrackingMode.activeBooking;
    final interval = active ? _activeInterval : _dutyInterval;
    final distance = active ? _activeDistanceMeters : _dutyDistanceMeters;
    final settings = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: active ? LocationAccuracy.high : LocationAccuracy.medium,
            distanceFilter: distance,
            intervalDuration: interval,
            // The Android foreground-service notification is mandatory while
            // background duty tracking is running. Admin settings can change
            // approved content but cannot remove this configuration.
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: _notificationTitle,
              notificationText: _notificationBody,
              notificationChannelName: _notificationChannelName,
              enableWakeLock: true,
              setOngoing: true,
              color: const Color(0xFF7C3AED),
            ),
          )
        : LocationSettings(
            accuracy: active ? LocationAccuracy.high : LocationAccuracy.medium,
            distanceFilter: distance,
          );

    _positionSubscription = _positionStream(settings).listen(
      (position) => unawaited(_handlePosition(position)),
      onError: (Object error) {
        health.value = LocationUploadHealth(
          LocationUploadState.networkUnavailable,
          code: 'LOCATION_STREAM_UNAVAILABLE',
          lastAcceptedAt: _lastAcceptedAt,
        );
        _safeDebug('location stream unavailable', error);
      },
    );
    _heartbeatTimer = Timer.periodic(
      interval,
      (_) => unawaited(sendImmediate()),
    );
    unawaited(sendImmediate());
  }

  Future<void> _handlePosition(Position position) async {
    if (_sending || _mode == HeroTrackingMode.stopped) return;
    final minimumLocalInterval = _mode == HeroTrackingMode.activeBooking
        ? const Duration(seconds: 3)
        : const Duration(seconds: 30);
    if (_lastAcceptedAt != null &&
        DateTime.now().difference(_lastAcceptedAt!) < minimumLocalInterval) {
      return;
    }
    _sending = true;
    try {
      final permission = await _permissionLoader();
      final providerEnabled = await _providerLoader();
      final payload = <String, dynamic>{
        'mode': _mode == HeroTrackingMode.activeBooking
            ? 'ACTIVE_BOOKING'
            : 'DUTY',
        'bookingId': _bookingId,
        'attendanceId': _attendanceId,
        'participantRole': _participantRole,
        'latitude': position.latitude,
        'longitude': position.longitude,
        'accuracyMeters': position.accuracy,
        'speedMetersPerSecond': position.speed,
        'headingDegrees': position.heading,
        'altitudeMeters': position.altitude,
        'deviceTimestamp': position.timestamp.toUtc().toIso8601String(),
        'isMocked': position.isMocked,
        'origin': 'UNKNOWN',
        'permissionState': permission.name.toUpperCase(),
        'providerState': providerEnabled ? 'ON' : 'OFF',
        'connectivityState': 'UNKNOWN',
        'deviceIdHash': await _installationId(),
      };
      final ack = await _sendWithBoundedRetry(payload);
      _lastAcceptedAt = ack.serverReceivedAt;
      health.value = LocationUploadHealth(
        LocationUploadState.healthy,
        lastAcceptedAt: ack.serverReceivedAt,
        staleAfterAt: ack.staleAfterAt,
      );
    } on DioException catch (error) {
      final code = _errorCode(error);
      health.value = LocationUploadHealth(
        error.response == null
            ? LocationUploadState.networkUnavailable
            : code == 'LOCATION_PERMISSION_REQUIRED'
            ? LocationUploadState.permissionRequired
            : code == 'LOCATION_PROVIDER_OFF'
            ? LocationUploadState.providerOff
            : LocationUploadState.rejected,
        code: code,
        lastAcceptedAt: _lastAcceptedAt,
      );
      _safeDebug('location update rejected code=${code ?? 'NETWORK'}', error);
    } catch (error) {
      health.value = LocationUploadHealth(
        LocationUploadState.networkUnavailable,
        code: 'LOCATION_UPLOAD_FAILED',
        lastAcceptedAt: _lastAcceptedAt,
      );
      _safeDebug('location update failed', error);
    } finally {
      _sending = false;
    }
  }

  Future<LocationAcknowledgement> _sendWithBoundedRetry(
    Map<String, dynamic> payload,
  ) async {
    DioException? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        if (attempt > 0) {
          health.value = LocationUploadHealth(
            LocationUploadState.retrying,
            lastAcceptedAt: _lastAcceptedAt,
          );
          await _retryDelay(Duration(seconds: attempt * 2));
        }
        final response = await _client.post(
          APIEndpoints.heroLocation,
          data: payload,
          options: Options(extra: const {'disableAuthRetry': false}),
        );
        final data = Map<String, dynamic>.from(response.data['data'] as Map);
        final acknowledgement = LocationAcknowledgement.fromJson(data);
        if (!acknowledgement.accepted) {
          throw StateError('Backend did not acknowledge location');
        }
        return acknowledgement;
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        final retryable = status == null || status >= 500;
        if (!retryable || attempt == 2) rethrow;
      }
    }
    throw lastError!;
  }

  Future<String> _installationId() async {
    if (_installationIdLoader != null) return _installationIdLoader();
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_installationKey);
    if (existing != null && existing.length == 32) return existing;
    final random = Random.secure();
    final generated = List.generate(
      32,
      (_) => random.nextInt(16).toRadixString(16),
    ).join();
    await prefs.setString(_installationKey, generated);
    return generated;
  }

  String? _errorCode(DioException error) {
    final data = error.response?.data;
    if (data is! Map || data['errors'] is! Map) return null;
    final raw = (data['errors'] as Map)['code'];
    return raw is List && raw.isNotEmpty
        ? raw.first?.toString()
        : raw?.toString();
  }

  void _safeDebug(String message, Object error) {
    if (kDebugMode) debugPrint('[hero-location] $message');
  }
}
