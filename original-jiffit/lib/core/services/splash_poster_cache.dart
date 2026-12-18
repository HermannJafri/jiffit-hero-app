import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api_client.dart';
import '../api_endpoints.dart';

/// The splash poster the office set in the dashboard (Settings → Splash
/// screens) for the hero app, kept on the phone.
///
/// The splash plays before the app has asked anyone anything, so it can only
/// show what an earlier launch left behind: [refresh] looks for a new poster
/// after the app has started and keeps it, and the next cold start plays it.
/// With nothing kept — nothing set, nothing downloaded yet, a file that will
/// not decode — the app plays the poster built into it, as it always did.
class SplashPoster {
  final Uint8List bytes;

  /// The colour behind a poster whose shape is not the screen's; null keeps
  /// the app's own.
  final Color? background;

  const SplashPoster(this.bytes, this.background);
}

/// What the settings say about this app's splash.
class SplashSetting {
  final String url;
  final String? colorHex;

  const SplashSetting(this.url, this.colorHex);
}

/// The `splash` block of the public settings, for the given keys. Anything
/// missing or malformed reads as "not set".
SplashSetting parseSplashSetting(
  Object? block, {
  required String mediaKey,
  required String colorKey,
}) {
  if (block is! Map) return const SplashSetting('', null);
  final url = block[mediaKey]?.toString().trim() ?? '';
  final color = block[colorKey]?.toString().trim() ?? '';
  return SplashSetting(
    url.startsWith('https://') ? url : '',
    RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color) ? color : null,
  );
}

/// "#RRGGBB" as a colour, or null when it is not one.
Color? parseSplashColor(String? hex) {
  final value = hex?.trim() ?? '';
  if (!RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) return null;
  return Color(int.parse('FF${value.substring(1)}', radix: 16));
}

class SplashPosterCache {
  SplashPosterCache._();

  static const _urlKey = 'splash_poster_url';
  static const _colorKey = 'splash_poster_color';
  static const _fileName = 'splash_poster';

  /// The hero app only runs on a phone; the check keeps tests and any other
/// target from reaching for a folder that is not there.
  static bool get _supported => !kIsWeb;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// The poster kept from an earlier launch, or null to use the built-in one.
  static Future<SplashPoster?> cached() async {
    if (!_supported) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_urlKey) == null) return null;
      final file = await _file();
      if (!await file.exists()) return null;
      return SplashPoster(
        await file.readAsBytes(),
        parseSplashColor(prefs.getString(_colorKey)),
      );
    } catch (_) {
      return null;
    }
  }

  /// Looks at what the dashboard has set and keeps it. Never throws: a phone
  /// with no network, or a poster that will not download, keeps what it had.
  static Future<void> refresh() async {
    if (!_supported) return;
    try {
      final res = await dio.get(APIEndpoints.settingsPublic);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? const {};
      final setting = parseSplashSetting(
        data['splash'],
        mediaKey: 'heroMediaUrl',
        colorKey: 'heroBackground',
      );
      final prefs = await SharedPreferences.getInstance();
      final file = await _file();

      if (setting.url.isEmpty) {
        // Taken down in the dashboard: back to the built-in poster.
        await prefs.remove(_urlKey);
        await prefs.remove(_colorKey);
        if (await file.exists()) await file.delete();
        return;
      }

      if (setting.colorHex == null) {
        await prefs.remove(_colorKey);
      } else {
        await prefs.setString(_colorKey, setting.colorHex!);
      }
      if (prefs.getString(_urlKey) == setting.url && await file.exists()) return;

      final bytes = await _download(setting.url);
      // A file that will not decode (an error page, an unsupported format)
      // never replaces a poster that works.
      if (bytes == null || !await _decodes(bytes)) return;
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
      await prefs.setString(_urlKey, setting.url);
    } catch (error) {
      debugPrint('[splash] poster refresh failed: $error');
    }
  }

  static Future<Uint8List?> _download(String url) async {
    // Not the app's own client: that one attaches the hero's session token
    // to every request, and this goes to a file host.
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 60),
        responseType: ResponseType.bytes,
      ),
    );
    final response = await client.get<List<int>>(url);
    final data = response.data;
    if (data == null || data.isEmpty) return null;
    return Uint8List.fromList(data);
  }

  static Future<bool> _decodes(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      codec.dispose();
      return true;
    } catch (_) {
      return false;
    }
  }
}
