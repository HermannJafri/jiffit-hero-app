import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/constants.dart';
import 'package:jiffit_hero_app/core/hero_session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/hero_auth_test_support.dart';

void main() {
  // SharedPreferences reaches the platform over a method channel, which needs
  // a binding to carry it. Without this the store fails on its first write
  // rather than on anything the test is actually asserting.
  TestWidgetsFlutterBinding.ensureInitialized();
  useInMemorySecureStorage();

  test(
    'complete Hero session persists and restores all required fields together',
    () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesHeroSessionStore(preferences);

      await store.persist(storedHeroSession());
      final restored = await store.load();

      expect(restored?.accessToken, 'access-token');
      expect(restored?.refreshToken, 'refresh-token');
      expect(restored?.hero['id'], 7);
      expect(restored?.outcome['accessLevel'], 'VERIFIED');
    },
  );

  test(
    'partial legacy session is removed instead of being treated as logged in',
    () async {
      SharedPreferences.setMockInitialValues({
        kTokenKey: 'orphan-access-token',
        kHeroKey: '{"id":7}',
      });
      final preferences = await SharedPreferences.getInstance();
      final store = SharedPreferencesHeroSessionStore(preferences);

      expect(await store.load(), isNull);
      expect(preferences.getString(kTokenKey), isNull);
      expect(preferences.getString(kHeroKey), isNull);
      expect(preferences.getString(kRefreshTokenKey), isNull);
      expect(preferences.getString(kHeroAuthOutcomeKey), isNull);
    },
  );
}
