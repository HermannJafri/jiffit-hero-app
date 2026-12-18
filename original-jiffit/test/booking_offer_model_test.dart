import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_offer_model.dart';

void main() {
  test('server-authoritative offer parses scheduled time ETA distance role and expiry', () {
    final offer = BookingOfferModel.fromJson({
      'offerId': 9, 'eventId': 'event-9', 'bookingId': 4, 'bookingNo': 'JFT-4',
      'service': 'Cleaning', 'scheduledStartAt': '2026-07-14T12:30:00.000Z',
      'offerExpiresAt': '2026-07-14T11:50:00.000Z', 'etaSeconds': 1500,
      'distanceMeters': 12000, 'expectedArrivalAt': '2026-07-14T12:20:00.000Z',
      'payout': 500, 'role': 'HELPER', 'requiredTeamCount': 2, 'safeArea': 'Bengaluru',
    });
    expect(offer.offerId, 9);
    expect(offer.etaSeconds, 1500);
    expect(offer.distanceMeters, 12000);
    expect(offer.role, 'HELPER');
    expect(offer.requiredTeamCount, 2);
    expect(offer.toAlertMap()['offerExpiresAt'], isNotNull);
  });
}
