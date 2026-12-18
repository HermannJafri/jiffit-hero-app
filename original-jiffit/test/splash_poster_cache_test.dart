// ignore_for_file: depend_on_referenced_packages
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/services/splash_poster_cache.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePathProvider extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  _FakePathProvider(this.dir);
  final String dir;

  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

void main() {
  group('the splash setting the dashboard sends', () {
    test('reads this app\'s poster link and colour from the splash block', () {
      final setting = parseSplashSetting(
        {
          'heroMediaUrl': ' https://cdn.example.com/poster.webp ',
          'heroBackground': '#470066',
          'customerMediaUrl': 'https://cdn.example.com/customer.webp',
          'customerBackground': '#470066',
        },
        mediaKey: 'heroMediaUrl',
        colorKey: 'heroBackground',
      );
      expect(setting.url, 'https://cdn.example.com/poster.webp');
      expect(setting.colorHex, '#470066');
    });

    test('nothing set, or anything that is not a link and a colour, reads as not set', () {
      for (final block in <Object?>[
        null,
        'splash',
        <String, Object?>{},
        {'heroMediaUrl': '', 'heroBackground': ''},
        {'heroMediaUrl': 'http://cdn.example.com/poster.webp', 'heroBackground': 'purple'},
        {'heroMediaUrl': 'javascript:alert(1)', 'heroBackground': '#47006'},
      ]) {
        final setting = parseSplashSetting(block, mediaKey: 'heroMediaUrl', colorKey: 'heroBackground');
        expect(setting.url, isEmpty, reason: '$block');
        expect(setting.colorHex, isNull, reason: '$block');
      }
    });
  });

  test('a colour is six hex digits after a hash, and nothing else', () {
    expect(parseSplashColor('#470066'), const Color(0xFF470066));
    expect(parseSplashColor(' #f5bc3e '), const Color(0xFFF5BC3E));
    expect(parseSplashColor('470066'), isNull);
    expect(parseSplashColor('#47006'), isNull);
    expect(parseSplashColor(''), isNull);
    expect(parseSplashColor(null), isNull);
  });

  group('the poster kept on the phone', () {
    late Directory dir;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      dir = Directory.systemTemp.createTempSync('splash_poster_test');
      PathProviderPlatform.instance = _FakePathProvider(dir.path);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('is used, with its colour, once a launch has kept it', () async {
      SharedPreferences.setMockInitialValues({
        'splash_poster_url': 'https://cdn.example.com/poster.webp',
        'splash_poster_color': '#470066',
      });
      File('${dir.path}/splash_poster').writeAsBytesSync([1, 2, 3]);

      final poster = await SplashPosterCache.cached();
      expect(poster?.bytes, Uint8List.fromList([1, 2, 3]));
      expect(poster?.background, const Color(0xFF470066));
    });

    test('is not there when nothing was ever kept, or the file has gone', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await SplashPosterCache.cached(), isNull);

      SharedPreferences.setMockInitialValues({'splash_poster_url': 'https://cdn.example.com/poster.webp'});
      expect(await SplashPosterCache.cached(), isNull);
    });
  });
}
