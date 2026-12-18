import 'dart:io';
import 'dart:math';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_client.dart';
import 'api_endpoints.dart';
import 'constants.dart';

Future<String> getOrCreateInstallationId() async {
  final prefs = await SharedPreferences.getInstance();
  final existing = prefs.getString(kInstallationIdKey);
  if (existing != null && existing.length >= 16) return existing;

  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  final hex = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  final id =
      '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  await prefs.setString(kInstallationIdKey, id);
  return id;
}

Future<void> registerCurrentHeroDevice({String? token}) async {
  final fcmToken = token ?? await FirebaseMessaging.instance.getToken();
  if (fcmToken == null || fcmToken.isEmpty) return;
  await dio.patch(
    APIEndpoints.fcmToken,
    data: {
      'token': fcmToken,
      'installationId': await getOrCreateInstallationId(),
      'platform': Platform.operatingSystem,
    },
  );
}

Future<void> unregisterCurrentHeroDevice() async {
  await dio.delete(
    APIEndpoints.fcmToken,
    data: {'installationId': await getOrCreateInstallationId()},
  );
}
