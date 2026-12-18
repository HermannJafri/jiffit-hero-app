import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../api_endpoints.dart';

/// Caches dashboard-configurable ringtones locally so they survive app
/// restarts without re-downloading. Returns null from any getCached* method
/// when no custom URL is configured — callers fall back to the bundled asset.
class SoundCacheService {
  SoundCacheService._();
  static final SoundCacheService instance = SoundCacheService._();

  // ── Booking alert ────────────────────────────────────────────────────────
  static const _pathPrefsKey = 'booking_alert_sound_path';
  static const _urlPrefsKey = 'booking_alert_sound_url';
  static const _fileName = 'booking_alert.mp3';

  // ── Booking end warning ──────────────────────────────────────────────────
  static const _endPathPrefsKey = 'booking_end_sound_path';
  static const _endUrlPrefsKey = 'booking_end_sound_url';
  static const _endFileName = 'booking_end_custom.mp3';

  // ── Overtime warning ─────────────────────────────────────────────────────
  static const _overtimePathPrefsKey = 'overtime_warning_sound_path';
  static const _overtimeUrlPrefsKey = 'overtime_warning_sound_url';
  static const _overtimeFileName = 'overtime_warning_custom.mp3';

  // ── Booking alert ────────────────────────────────────────────────────────

  Future<String?> getCachedSoundPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_pathPrefsKey);
      if (path == null) return null;
      if (!await File(path).exists()) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> refreshBookingAlertSound() async {
    try {
      final res = await dio.get(APIEndpoints.settingsPublic);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final heroContent =
          (data['heroContent'] as Map?)?.cast<String, dynamic>() ?? {};
      final url = heroContent['bookingAlertSound']?.toString().trim() ?? '';
      final prefs = await SharedPreferences.getInstance();
      await _refreshSound(
        prefs: prefs,
        url: url,
        pathKey: _pathPrefsKey,
        urlKey: _urlPrefsKey,
        fileName: _fileName,
      );
    } catch (_) {}
  }

  // ── Booking end warning ──────────────────────────────────────────────────

  Future<String?> getCachedBookingEndSoundPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_endPathPrefsKey);
      if (path == null) return null;
      if (!await File(path).exists()) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> refreshBookingEndSound() async {
    try {
      final res = await dio.get(APIEndpoints.settingsPublic);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final heroContent =
          (data['heroContent'] as Map?)?.cast<String, dynamic>() ?? {};
      final url = heroContent['bookingEndSound']?.toString().trim() ?? '';
      final prefs = await SharedPreferences.getInstance();
      await _refreshSound(
        prefs: prefs,
        url: url,
        pathKey: _endPathPrefsKey,
        urlKey: _endUrlPrefsKey,
        fileName: _endFileName,
      );
    } catch (_) {}
  }

  // ── Overtime warning ─────────────────────────────────────────────────────

  Future<String?> getCachedOvertimeWarningSoundPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_overtimePathPrefsKey);
      if (path == null) return null;
      if (!await File(path).exists()) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> refreshOvertimeWarningSound() async {
    try {
      final res = await dio.get(APIEndpoints.settingsPublic);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final heroContent =
          (data['heroContent'] as Map?)?.cast<String, dynamic>() ?? {};
      final url = heroContent['overtimeWarningSound']?.toString().trim() ?? '';
      final prefs = await SharedPreferences.getInstance();
      await _refreshSound(
        prefs: prefs,
        url: url,
        pathKey: _overtimePathPrefsKey,
        urlKey: _overtimeUrlPrefsKey,
        fileName: _overtimeFileName,
      );
    } catch (_) {}
  }

  // ── Payment received ─────────────────────────────────────────────────────
  static const _paymentPathPrefsKey = 'payment_received_sound_path';
  static const _paymentUrlPrefsKey = 'payment_received_sound_url';
  static const _paymentFileName = 'payment_received_custom.mp3';

  /// The sound set in the dashboard (Settings → Hero) for the Payment received
  /// tick, or null when none is set — the screen then only vibrates.
  Future<String?> getCachedPaymentReceivedSoundPath() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final path = prefs.getString(_paymentPathPrefsKey);
      if (path == null) return null;
      if (!await File(path).exists()) return null;
      return path;
    } catch (_) {
      return null;
    }
  }

  Future<void> refreshPaymentReceivedSound() async {
    try {
      final res = await dio.get(APIEndpoints.settingsPublic);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      final heroContent =
          (data['heroContent'] as Map?)?.cast<String, dynamic>() ?? {};
      final url = heroContent['paymentReceivedSound']?.toString().trim() ?? '';
      final prefs = await SharedPreferences.getInstance();
      await _refreshSound(
        prefs: prefs,
        url: url,
        pathKey: _paymentPathPrefsKey,
        urlKey: _paymentUrlPrefsKey,
        fileName: _paymentFileName,
      );
    } catch (_) {}
  }

  // ── Shared download/cache helper ─────────────────────────────────────────

  Future<void> _refreshSound({
    required SharedPreferences prefs,
    required String url,
    required String pathKey,
    required String urlKey,
    required String fileName,
  }) async {
    if (url.isEmpty) {
      await _clearCachedFile(prefs, pathKey: pathKey, urlKey: urlKey);
      return;
    }
    final cachedUrl = prefs.getString(urlKey);
    final cachedPath = prefs.getString(pathKey);
    if (cachedUrl == url &&
        cachedPath != null &&
        await File(cachedPath).exists()) {
      return;
    }
    final response = await dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.isEmpty) return;
    final dir = await getApplicationDocumentsDirectory();
    final filePath = '${dir.path}/$fileName';
    await File(filePath).writeAsBytes(bytes, flush: true);
    await prefs.setString(pathKey, filePath);
    await prefs.setString(urlKey, url);
  }

  Future<void> _clearCachedFile(
    SharedPreferences prefs, {
    required String pathKey,
    required String urlKey,
  }) async {
    final existingPath = prefs.getString(pathKey);
    if (existingPath != null) {
      try {
        final file = File(existingPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    await prefs.remove(pathKey);
    await prefs.remove(urlKey);
  }
}
