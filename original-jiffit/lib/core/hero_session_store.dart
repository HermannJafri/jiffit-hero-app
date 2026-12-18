import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';
import 'secure_token_storage.dart';

class StoredHeroSession {
  final String accessToken;
  final String refreshToken;
  final Map<String, dynamic> hero;
  final Map<String, dynamic> outcome;

  const StoredHeroSession({
    required this.accessToken,
    required this.refreshToken,
    required this.hero,
    required this.outcome,
  });
}

abstract interface class HeroSessionStore {
  Future<StoredHeroSession?> load();
  Future<void> persist(StoredHeroSession session);
  Future<void> updateAfterRefresh({
    required String accessToken,
    required Map<String, dynamic> hero,
    required Map<String, dynamic> outcome,
  });
  Future<void> clear({bool deleteFcmToken = false});
}

/// SECURITY (OWASP MASVS-STORAGE / CWE-312):
/// The access and refresh tokens now live in [SecureTokenStorage] (Android
/// Keystore / iOS Keychain) rather than the unencrypted SharedPreferences XML
/// file. The non-secret parts of the session — the hero profile JSON and the
/// auth outcome — remain in SharedPreferences, which keeps startup fast without
/// exposing credentials.
class SharedPreferencesHeroSessionStore implements HeroSessionStore {
  final SharedPreferences preferences;
  final SecureTokenStorage tokens;

  SharedPreferencesHeroSessionStore(
    this.preferences, {
    this.tokens = secureTokenStorage,
  });

  @override
  Future<StoredHeroSession?> load() async {
    // Reads transparently migrate any plaintext tokens left by an older build
    // into secure storage, then delete the plaintext copies.
    final access = await tokens.readAccessToken(preferences);
    final refresh = await tokens.readRefreshToken(preferences);
    final heroJson = preferences.getString(kHeroKey);
    final outcomeJson = preferences.getString(kHeroAuthOutcomeKey);
    final present = [
      access,
      refresh,
      heroJson,
      outcomeJson,
    ].whereType<String>().length;
    if (present == 0) return null;
    if (present != 4) {
      await clear();
      return null;
    }
    try {
      return StoredHeroSession(
        accessToken: access!,
        refreshToken: refresh!,
        hero: jsonDecode(heroJson!) as Map<String, dynamic>,
        outcome: jsonDecode(outcomeJson!) as Map<String, dynamic>,
      );
    } catch (_) {
      await clear();
      return null;
    }
  }

  @override
  Future<void> persist(StoredHeroSession session) async {
    try {
      await tokens.persistTokens(session.accessToken, session.refreshToken);
      final results = await Future.wait([
        preferences.setString(kHeroKey, jsonEncode(session.hero)),
        preferences.setString(kHeroAuthOutcomeKey, jsonEncode(session.outcome)),
      ]);
      if (results.any((saved) => !saved)) {
        throw StateError('Session persistence failed');
      }
    } catch (_) {
      // Never leave a partial session on disk — a token with no profile (or
      // vice versa) puts the app in an unrecoverable half-authenticated state.
      await clear();
      rethrow;
    }
  }

  @override
  Future<void> updateAfterRefresh({
    required String accessToken,
    required Map<String, dynamic> hero,
    required Map<String, dynamic> outcome,
  }) async {
    final current = await load();
    if (current == null) throw StateError('No session to refresh');
    await persist(
      StoredHeroSession(
        accessToken: accessToken,
        refreshToken: current.refreshToken,
        hero: hero,
        outcome: outcome,
      ),
    );
  }

  @override
  Future<void> clear({bool deleteFcmToken = false}) async {
    // Clears the Keystore/Keychain entries and any legacy plaintext leftovers.
    await tokens.clearTokens(preferences);
    await preferences.remove(kHeroKey);
    await preferences.remove(kHeroAuthOutcomeKey);
    if (deleteFcmToken) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
    }
  }
}

Future<HeroSessionStore> loadHeroSessionStore() async {
  return SharedPreferencesHeroSessionStore(
    await SharedPreferences.getInstance(),
  );
}
