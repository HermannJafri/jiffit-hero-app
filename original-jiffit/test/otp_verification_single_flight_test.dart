import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/auth/otp_verification_single_flight.dart';

void main() {
  test('rapid verification callbacks coalesce and success runs once', () async {
    final guard = OtpVerificationSingleFlight();
    final pending = Completer<void>();
    var verifyCalls = 0;
    var successCalls = 0;

    final first = guard.submit(
      verify: () {
        verifyCalls++;
        return pending.future;
      },
      onSuccess: () => successCalls++,
    );
    final duplicate = await guard.submit(
      verify: () async => verifyCalls++,
      onSuccess: () => successCalls++,
    );

    expect(duplicate, isFalse);
    pending.complete();
    expect(await first, isTrue);
    expect(verifyCalls, 1);
    expect(successCalls, 1);
    expect(
      await guard.submit(
        verify: () async => verifyCalls++,
        onSuccess: () => successCalls++,
      ),
      isFalse,
    );
  });

  test('failed verification releases the guard for a later retry', () async {
    final guard = OtpVerificationSingleFlight();
    var attempts = 0;

    await expectLater(
      guard.submit(
        verify: () async {
          attempts++;
          throw StateError('invalid OTP');
        },
        onSuccess: () {},
      ),
      throwsStateError,
    );
    expect(
      await guard.submit(verify: () async => attempts++, onSuccess: () {}),
      isTrue,
    );
    expect(attempts, 2);
  });
}
