import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'app_language.dart';

/// What the hero should read when something they did could not go through.
///
/// Every error a hero sees goes through here, never through `$e`,
/// `e.toString()` or `DioException.message`. Those print the library's own
/// account of the failure — "DioException [connection error]: The connection
/// errored: Failed host lookup: 'jiffit-backend-…ondigitalocean.app' … errno =
/// 7" — which put our server's address and the HTTP client's internals on a
/// red banner in front of a hero standing at a customer's door, and told them
/// nothing they could act on. (Seen on 4 Oct 2026 when a before photo failed on
/// a weak mobile connection.)
///
/// The server already writes a sentence for people ("Booking requires 2 active
/// workers; 1 accepted"), so that is used when there is one. Otherwise the
/// failure is named by what the hero can do about it: no internet, slow
/// internet, or our side having a problem. The full technical error still goes
/// to the debug log for whoever is fixing it; it just never reaches the screen.
String apiErrorMessage(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  debugPrint('[api-error] $error');
  return AppLanguageController.instance.text(_englishMessage(error, fallback));
}

String _englishMessage(Object error, String fallback) {
  if (error is DioException) {
    final status = error.response?.statusCode ?? 0;
    // A 5xx body is the server's generic "Internal server error"; say what it
    // means for the hero instead.
    if (status >= 500) return _serverProblem;
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) return message.trim();
    }
    switch (error.type) {
      case DioExceptionType.connectionError:
        return _noInternet;
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return _slowInternet;
      case DioExceptionType.unknown:
        if (error.error is SocketException) return _noInternet;
        break;
      default:
        break;
    }
    return fallback;
  }
  if (error is SocketException) return _noInternet;
  // The app's own `throw Exception('Punch in first')` carries a sentence
  // written for the hero; anything else (FormatException, TypeError…) does not.
  final text = error.toString();
  if (error is Exception && text.startsWith('Exception: ')) {
    final message = text.substring('Exception: '.length).trim();
    if (message.isNotEmpty) return message;
  }
  return fallback;
}

/// Whether the call never reached the server: no signal, no data, DNS down.
/// Worth retrying on its own, unlike a refusal the server actually sent.
bool isConnectionProblem(Object error) {
  if (error is SocketException) return true;
  if (error is! DioException) return false;
  return error.type == DioExceptionType.connectionError ||
      error.type == DioExceptionType.connectionTimeout ||
      error.type == DioExceptionType.sendTimeout ||
      (error.type == DioExceptionType.unknown && error.error is SocketException);
}

const _noInternet = 'No internet. Check your mobile data or Wi-Fi and try again.';
const _slowInternet = 'The internet is slow right now. Please try again.';
const _serverProblem = 'Our server had a problem. Please try again in a minute.';

/// The machine-readable code behind a refusal, when the server sent one.
///
/// Refusals carry `errors.code` next to the message. It is what lets the app
/// tell "this job still needs another person" apart from every other 409 and
/// do something about it, rather than only saying it.
String? apiErrorCode(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is! Map) return null;
  final codes = (data['errors'] as Map?)?['code'];
  if (codes is List && codes.isNotEmpty && codes.first is String) {
    return codes.first as String;
  }
  return null;
}
