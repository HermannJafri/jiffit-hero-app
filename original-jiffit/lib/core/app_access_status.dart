import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'system_audio.dart';

class AppAccessStatus {
  final bool? camera;
  final bool? location;
  final bool? locationService;
  final bool? notification;
  final bool? ringerOk;
  final bool? fullScreenAlerts;

  const AppAccessStatus({
    required this.camera,
    required this.location,
    required this.locationService,
    required this.notification,
    required this.ringerOk,
    required this.fullScreenAlerts,
  });

  factory AppAccessStatus.unknown() => const AppAccessStatus(
    camera: null,
    location: null,
    locationService: null,
    notification: null,
    ringerOk: null,
    fullScreenAlerts: null,
  );

  bool get allUnknown =>
      camera == null &&
      location == null &&
      locationService == null &&
      notification == null &&
      ringerOk == null &&
      fullScreenAlerts == null;

  bool get allOk =>
      camera == true &&
      location == true &&
      locationService == true &&
      notification == true &&
      ringerOk == true &&
      fullScreenAlerts == true;

  static Future<AppAccessStatus> fetch() async {
    final cam = await Permission.camera.status;

    final loc = await Permission.locationWhenInUse.status;
    final locSvc = await Geolocator.isLocationServiceEnabled();
    final notif = await Permission.notification.status;
    final loudNotifications = await SystemAudio.canSendLoudNotifications();

    final ringer = await SystemAudio.getRingerMode();
    final ringerOk = ringer == RingerMode.normal;
    final fullScreenAlerts = await SystemAudio.canUseFullScreenIntent();

    return AppAccessStatus(
      camera: cam.isGranted,
      location: loc.isGranted,
      locationService: locSvc,
      notification: notif.isGranted && loudNotifications,
      ringerOk: ringerOk,
      fullScreenAlerts: fullScreenAlerts,
    );
  }
}
