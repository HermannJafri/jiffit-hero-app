import 'dart:async';

import 'package:flutter/services.dart';

enum RingerMode { silent, vibrate, normal, unknown }

class SystemAudio {
  static const _channel = MethodChannel('jiffit/system_audio');
  static final _audioAccessChanges = StreamController<void>.broadcast();
  static bool _handlerInstalled = false;

  static Stream<void> get audioAccessChanges {
    _installHandler();
    return _audioAccessChanges.stream;
  }

  static void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'audioAccessChanged') {
        _audioAccessChanges.add(null);
      }
    });
  }

  static Future<RingerMode> getRingerMode() async {
    try {
      final mode = await _channel.invokeMethod<String>('getRingerMode');
      switch (mode) {
        case 'silent':
          return RingerMode.silent;
        case 'vibrate':
          return RingerMode.vibrate;
        case 'normal':
          return RingerMode.normal;
        default:
          return RingerMode.unknown;
      }
    } catch (_) {
      return RingerMode.unknown;
    }
  }

  static Future<void> prepareBookingAlertWindow() async {
    try {
      await _channel.invokeMethod<void>('prepareBookingAlertWindow');
    } catch (_) {}
  }

  static Future<void> clearBookingAlertWindow() async {
    try {
      await _channel.invokeMethod<void>('clearBookingAlertWindow');
    } catch (_) {}
  }

  static Future<bool> canUseFullScreenIntent() async {
    try {
      return await _channel.invokeMethod<bool>('canUseFullScreenIntent') ??
          true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> canSendLoudNotifications() async {
    try {
      return await _channel.invokeMethod<bool>('canSendLoudNotifications') ??
          true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openFullScreenIntentSettings() async {
    try {
      await _channel.invokeMethod<void>('openFullScreenIntentSettings');
    } catch (_) {}
  }
}
