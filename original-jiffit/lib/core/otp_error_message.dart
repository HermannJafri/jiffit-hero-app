import 'package:dio/dio.dart';
import 'auth_exceptions.dart';

bool isValidIndianMobile(String value) =>
    RegExp(r'^[6-9]\d{9}$').hasMatch(value.trim());

String? heroAuthErrorCode(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is! Map) return null;
  final errors = data['errors'];
  if (errors is! Map) return null;
  final values = errors['code'];
  return values is List && values.isNotEmpty ? values.first?.toString() : null;
}

int? otpRetryAfterSeconds(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is! Map || data['errors'] is! Map) return null;
  final values = (data['errors'] as Map)['retryAfterSeconds'];
  final raw = values is List && values.isNotEmpty ? values.first : values;
  return int.tryParse(raw?.toString() ?? '');
}

String formatOtpWait(int totalSeconds) {
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  if (minutes == 0) return '$seconds second${seconds == 1 ? '' : 's'}';
  if (seconds == 0) return '$minutes minute${minutes == 1 ? '' : 's'}';
  return '$minutes minute${minutes == 1 ? '' : 's'} $seconds seconds';
}

bool isBlockedHeroAuthError(Object error) => const {
  'HERO_INACTIVE',
  'HERO_BLACKLISTED',
  'HERO_SUSPENDED',
  'HERO_DELETED',
  'HERO_UNAVAILABLE',
}.contains(heroAuthErrorCode(error));

String otpErrorMessage(Object error) {
  if (error is HeroSessionSetupException) {
    return 'Your OTP was verified, but the session could not be set up. Please try again.';
  }
  if (error is! DioException) {
    return 'Something went wrong. Please try again.';
  }

  if (error.type == DioExceptionType.connectionTimeout ||
      error.type == DioExceptionType.sendTimeout ||
      error.type == DioExceptionType.receiveTimeout) {
    return 'The request timed out. Please try again.';
  }
  if (error.type == DioExceptionType.connectionError) {
    return 'No internet connection. Check your network and try again.';
  }

  final code = heroAuthErrorCode(error);
  final retry = otpRetryAfterSeconds(error);
  final retryText = retry == null
      ? ''
      : ' Try again in ${formatOtpWait(retry)}.';

  return switch (code) {
    'OTP_DELIVERY_FAILED' =>
      'OTP could not be sent right now. Please try again.',
    'OTP_INVALID' => 'The OTP is incorrect. Please try again.',
    'OTP_EXPIRED' => 'This OTP has expired. Request a new OTP.',
    'OTP_ALREADY_USED' => 'This OTP has already been used. Request a new OTP.',
    'OTP_COOLDOWN_ACTIVE' =>
      retry == null
          ? 'Please wait before requesting another OTP.'
          : 'Please wait before requesting another OTP.$retryText',
    'OTP_TOO_MANY_REQUESTS' => 'Too many OTP requests.$retryText',
    'OTP_TOO_MANY_ATTEMPTS' =>
      retry == null
          ? 'Too many incorrect attempts. Please wait before trying again.'
          : 'Too many incorrect attempts.$retryText',
    'OTP_TEMPORARILY_LOCKED' =>
      'OTP verification is temporarily locked.$retryText',
    'HERO_INACTIVE' => 'This Hero account is inactive.',
    'HERO_BLACKLISTED' => 'This Hero account is blocked.',
    'HERO_SUSPENDED' => 'This Hero account is suspended.',
    'HERO_DELETED' || 'HERO_UNAVAILABLE' => 'This Hero account is unavailable.',
    _ when error.response?.statusCode == 422 =>
      'Enter a valid 10-digit Indian mobile number.',
    _ when error.response?.statusCode == 429 =>
      'Too many attempts. Please wait and try again.',
    _ => 'Something went wrong. Please try again.',
  };
}
