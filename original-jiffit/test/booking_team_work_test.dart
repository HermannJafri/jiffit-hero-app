import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';

void main() {
  test('a lead may start without a late team only once it is due', () {
    final due = DateTime.now().subtract(const Duration(minutes: 1)).toUtc().toIso8601String();
    final later = DateTime.now().add(const Duration(minutes: 20)).toUtc().toIso8601String();
    BookingTeamWork work(String startAnywayAt) => BookingTeamWork.fromJson({
          'requiredTeams': 2,
          'teams': [
            {'leadHeroId': 1, 'leadName': 'Ravi', 'heroNames': ['Ravi', 'Amit'], 'isBookingLead': true, 'arrived': true},
            {'leadHeroId': 3, 'leadName': 'Sunil', 'heroNames': ['Sunil', 'Raju'], 'arrived': false, 'expectedArrivalAt': startAnywayAt},
          ],
          'teamsMissing': 0,
          'waitingForTeams': true,
          'startAnywayAt': startAnywayAt,
          'canMarkTeamArrived': false,
        });
    expect(work(due).mayStartAnyway, isTrue);
    expect(work(later).mayStartAnyway, isFalse);
    expect(work(due).teams.last.heroNames, ['Sunil', 'Raju']);
  });

  test('a job worked the old way has no team picture', () {
    final booking = BookingModel.fromJson({
      'id': 1, 'bookingNo': 'JB-1', 'customerName': 'C', 'customerPhone': '9', 'serviceAddress': 'A',
      'payableTotal': 100, 'status': 'ACCEPTED', 'paymentStatus': 'PENDING',
      'capabilities': {'actingForLead': true},
    });
    expect(booking.teamWork, isNull);
    expect(booking.capabilities.actingForLead, isTrue);
  });
}
