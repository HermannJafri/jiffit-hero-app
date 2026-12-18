import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/hero_session_store.dart';

Map<String, dynamic> heroAuthData({
  String accessLevel = 'VERIFIED',
  String applicationStatus = 'VERIFIED',
  String? onboardingStep,
}) => {
  'hero': {
    'id': 7,
    'phone': '9876543210',
    'name': 'Test Hero',
    'status': applicationStatus,
    'language': 'ENGLISH',
  },
  'accessToken': 'access-token',
  'refreshToken': 'refresh-token',
  'applicationStatus': applicationStatus,
  'requiresOnboarding': accessLevel == 'ONBOARDING',
  'onboardingStep': onboardingStep,
  'profileComplete': onboardingStep == null,
  'accessLevel': accessLevel,
  'isVerified': accessLevel == 'VERIFIED',
  'isActive': true,
  'isBlacklisted': false,
};

StoredHeroSession storedHeroSession({
  String accessToken = 'access-token',
  String refreshToken = 'refresh-token',
}) {
  final data = heroAuthData();
  return StoredHeroSession(
    accessToken: accessToken,
    refreshToken: refreshToken,
    hero: Map<String, dynamic>.from(data['hero'] as Map),
    outcome: {
      for (final key in const [
        'applicationStatus',
        'requiresOnboarding',
        'onboardingStep',
        'profileComplete',
        'accessLevel',
        'isVerified',
        'isActive',
        'isBlacklisted',
      ])
        key: data[key],
    },
  );
}

class FakeHeroSessionStore implements HeroSessionStore {
  StoredHeroSession? session;
  int persistCalls = 0;
  int clearCalls = 0;
  bool deletedFcmToken = false;
  bool failPersistence = false;

  FakeHeroSessionStore([this.session]);

  @override
  Future<StoredHeroSession?> load() async => session;

  @override
  Future<void> persist(StoredHeroSession value) async {
    persistCalls++;
    if (failPersistence) {
      session = null;
      clearCalls++;
      throw StateError('Session persistence failed');
    }
    session = value;
  }

  @override
  Future<void> updateAfterRefresh({
    required String accessToken,
    required Map<String, dynamic> hero,
    required Map<String, dynamic> outcome,
  }) async {
    final current = session;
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
    clearCalls++;
    deletedFcmToken = deletedFcmToken || deleteFcmToken;
    session = null;
  }
}

/// Answers the secure-storage platform channel with an in-memory map.
///
/// Tokens live in the Keystore/Keychain on a device, and there is no such thing
/// under the test binding — the plugin's channel has no implementation and every
/// read throws. Mocking the channel rather than the store keeps the code under
/// test on its real path.
void useInMemorySecureStorage() {
  final values = <String, String>{};
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    final args = (call.arguments as Map?)?.cast<String, dynamic>() ?? {};
    final key = args['key'] as String?;
    switch (call.method) {
      case 'read':
        return key == null ? null : values[key];
      case 'write':
        if (key != null) values[key] = args['value'] as String? ?? '';
        return null;
      case 'delete':
        values.remove(key);
        return null;
      case 'deleteAll':
        values.clear();
        return null;
      case 'readAll':
        return Map<String, String>.from(values);
      case 'containsKey':
        return values.containsKey(key);
      default:
        return null;
    }
  });
}
