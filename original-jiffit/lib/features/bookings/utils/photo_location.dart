import 'package:dio/dio.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/api_error.dart';

/// The phone's position at the moment a before/after photo is taken.
///
/// The customer's saved pin is whatever they dropped on a map once, often
/// from somewhere else entirely. This is the only coordinate anyone gets that
/// was recorded while standing at the job, so the backend uses it to correct
/// the address — but only when the phone says the reading is good enough.
///
/// Never throws and never blocks the upload: a photo with no location is
/// still a photo, and a hero in a basement should not be stopped from
/// finishing the job over it.
Future<Map<String, String>> photoLocationFields() async {
  try {
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    ).timeout(const Duration(seconds: 8));
    return {
      'latitude': pos.latitude.toString(),
      'longitude': pos.longitude.toString(),
      'accuracyM': pos.accuracy.round().toString(),
    };
  } catch (_) {
    return const {};
  }
}

/// Sends a before/after photo, with wherever the phone was when it was taken,
/// trying again by itself if the phone briefly lost its connection.
///
/// Heroes take these photos inside flats, basements and lifts, where mobile
/// data drops for a few seconds at a time. A single try turned that into a
/// failed upload and a retake; two quiet retries usually ride it out. Only a
/// connection problem is retried — a refusal the server actually sent (job
/// not started, wrong booking) would only be refused again.
Future<Response<dynamic>> uploadJobPhoto(
  Dio client,
  String endpoint,
  String path,
  String filename,
) async {
  final location = await photoLocationFields();
  const waits = [Duration(seconds: 2), Duration(seconds: 5)];
  for (var attempt = 0; ; attempt++) {
    try {
      // A FormData can be sent only once, so each try builds its own.
      final form = FormData.fromMap({
        'photo': await MultipartFile.fromFile(path, filename: filename),
        ...location,
      });
      return await client.post(endpoint, data: form);
    } catch (error) {
      if (attempt >= waits.length || !isConnectionProblem(error)) rethrow;
      await Future<void>.delayed(waits[attempt]);
    }
  }
}
