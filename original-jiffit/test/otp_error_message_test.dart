import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/otp_error_message.dart';

void main() {
  test('Indian mobile validation requires ten digits starting from 6 to 9', () {
    expect(isValidIndianMobile('9876543210'), isTrue);
    expect(isValidIndianMobile('1234567890'), isFalse);
    expect(isValidIndianMobile('+919876543210'), isFalse);
  });

  test('OTP backend codes map to safe readable messages', () {
    final options = RequestOptions(path: '/auth/hero/verify-otp');
    final error = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 429,
        data: {
          'errors': {
            'code': ['OTP_TOO_MANY_ATTEMPTS'],
          },
        },
      ),
    );
    expect(
      otpErrorMessage(error),
      'Too many incorrect attempts. Please wait before trying again.',
    );
    expect(otpErrorMessage(error).contains('/auth/'), isFalse);
  });

  test('delivery and network failures are readable', () {
    final options = RequestOptions(path: '/private');
    final delivery = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 400,
        data: {
          'errors': {
            'code': ['OTP_DELIVERY_FAILED'],
          },
        },
      ),
    );
    expect(
      otpErrorMessage(delivery),
      'OTP could not be sent right now. Please try again.',
    );
    expect(
      otpErrorMessage(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
      'No internet connection. Check your network and try again.',
    );
  });

  test('retry metadata supports readable multi-minute countdowns', () {
    final options = RequestOptions(path: '/auth/hero/send-otp');
    final error = DioException(
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: 429,
        data: {
          'errors': {
            'code': ['OTP_TEMPORARILY_LOCKED'],
            'retryAfterSeconds': ['125'],
          },
        },
      ),
    );
    expect(otpRetryAfterSeconds(error), 125);
    expect(formatOtpWait(125), '2 minutes 5 seconds');
    expect(otpErrorMessage(error), contains('2 minutes 5 seconds'));
  });
}
