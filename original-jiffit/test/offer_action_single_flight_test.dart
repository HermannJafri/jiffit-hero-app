import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/offer_action_single_flight.dart';

void main() {
  test('rapid duplicate action runs one request and success becomes terminal', () async {
    final guard = OfferActionSingleFlight();
    final gate = Completer<void>();
    var calls = 0;
    Future<void> request() async { calls += 1; await gate.future; }
    final first = guard.run(7, request);
    final second = guard.run(7, request);
    expect(await second, false);
    gate.complete();
    expect(await first, true);
    expect(calls, 1);
    expect(await guard.run(7, request), false);
  });

  test('failed action permits a later retry', () async {
    final guard = OfferActionSingleFlight();
    var calls = 0;
    await expectLater(guard.run(8, () async { calls += 1; throw StateError('offline'); }), throwsStateError);
    expect(await guard.run(8, () async { calls += 1; }), true);
    expect(calls, 2);
  });
}
