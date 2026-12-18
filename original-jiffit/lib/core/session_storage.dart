import 'hero_session_store.dart';

Future<void> clearHeroSession({bool deleteFcmToken = false}) async {
  await (await loadHeroSessionStore()).clear(deleteFcmToken: deleteFcmToken);
}
