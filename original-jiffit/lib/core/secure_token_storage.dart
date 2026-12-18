import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'constants.dart';

/// Hardened storage for the Hero session credentials.
///
/// SECURITY (OWASP MASVS-STORAGE / M9 "Insecure Data Storage", CWE-312 —
/// cleartext storage of sensitive information):
///
/// The Hero access and refresh tokens were previously written to
/// `SharedPreferences` — an **unencrypted XML file** at
/// `/data/data/<package>/shared_prefs/` on Android, and an unencrypted plist on
/// iOS. Heroes are field staff whose devices are shared, lost and repaired far
/// more often than office hardware, and a recovered refresh token is a durable
/// impersonation of that Hero: accepting jobs, viewing assigned customers' names,
/// phone numbers and home addresses, and marking work complete.
///
/// Tokens now live in `flutter_secure_storage`, backed by the Android Keystore
/// (`EncryptedSharedPreferences`) and the iOS Keychain. Existing installs are
/// migrated transparently on first read and the plaintext copies deleted.
///
/// Note the non-credential parts of the session (`hero` profile JSON and the
/// auth `outcome`) intentionally stay in SharedPreferences — they are not
/// secrets, and Keystore reads are comparatively slow.
class SecureTokenStorage {
  static const _migrationDoneKey = 'secure_token_migration_done_v1';

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      // Routes through the Android Keystore rather than a plain XML file.
      encryptedSharedPreferences: true,
    ),
    iOptions: IOSOptions(
      // Readable only after first unlock, and never synced to iCloud.
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  const SecureTokenStorage();

  /// Moves any legacy plaintext tokens into secure storage exactly once, then
  /// removes the plaintext originals.
  Future<void> _migrateLegacyTokensIfNeeded(SharedPreferences prefs) async {
    if (prefs.getBool(_migrationDoneKey) == true) return;

    final legacyAccess = prefs.getString(kTokenKey);
    final legacyRefresh = prefs.getString(kRefreshTokenKey);

    if (legacyAccess != null) {
      await _storage.write(key: kTokenKey, value: legacyAccess);
    }
    if (legacyRefresh != null) {
      await _storage.write(key: kRefreshTokenKey, value: legacyRefresh);
    }

    await prefs.remove(kTokenKey);
    await prefs.remove(kRefreshTokenKey);
    await prefs.setBool(_migrationDoneKey, true);
  }

  Future<String?> readAccessToken([SharedPreferences? prefs]) async {
    final resolved = prefs ?? await SharedPreferences.getInstance();
    await _migrateLegacyTokensIfNeeded(resolved);
    return _storage.read(key: kTokenKey);
  }

  Future<String?> readRefreshToken([SharedPreferences? prefs]) async {
    final resolved = prefs ?? await SharedPreferences.getInstance();
    await _migrateLegacyTokensIfNeeded(resolved);
    return _storage.read(key: kRefreshTokenKey);
  }

  Future<void> writeAccessToken(String accessToken) =>
      _storage.write(key: kTokenKey, value: accessToken);

  Future<void> persistTokens(String accessToken, String refreshToken) async {
    await _storage.write(key: kTokenKey, value: accessToken);
    await _storage.write(key: kRefreshTokenKey, value: refreshToken);
  }

  Future<void> clearTokens([SharedPreferences? prefs]) async {
    await _storage.delete(key: kTokenKey);
    await _storage.delete(key: kRefreshTokenKey);
    // Defensive: also clear any legacy plaintext values left by an old build.
    final resolved = prefs ?? await SharedPreferences.getInstance();
    await resolved.remove(kTokenKey);
    await resolved.remove(kRefreshTokenKey);
  }
}

const secureTokenStorage = SecureTokenStorage();
