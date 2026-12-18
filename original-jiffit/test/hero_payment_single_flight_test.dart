import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/hero_payment_single_flight.dart';

void main() {
  test('rapid duplicate payment actions execute once', () async {
    final guard = HeroPaymentSingleFlight();
    final pending = Completer<int>();
    var calls = 0;
    final first = guard.run(() {
      calls++;
      return pending.future;
    });
    final duplicate = await guard.run(() async => ++calls);
    expect(duplicate, isNull);
    expect(calls, 1);
    pending.complete(7);
    expect(await first, 7);
  });

  test('failed payment action releases guard for retry', () async {
    final guard = HeroPaymentSingleFlight();
    await expectLater(
      guard.run<int>(() async => throw StateError('synthetic failure')),
      throwsStateError,
    );
    expect(await guard.run(() async => 9), 9);
  });
}
