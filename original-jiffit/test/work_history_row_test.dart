import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';

/// The history endpoint returns two shapes in one list: bookings made in this
/// system, and the subscription visits carried over from the old one.
///
/// A visit has no booking item behind it — only the name of the work — and
/// parsing one used to throw on the missing item id. Because the list is
/// mapped eagerly, that single row took the whole response down, and a hero
/// with 6,227 finished rounds was shown "Completed (0)".
void main() {
  /// A subscription visit, exactly as getHeroWorkHistory serialises one.
  Map<String, dynamic> visitRow() => {
        'kind': 'VISIT',
        'id': 731539,
        'bookingNo': 'JB-20240115-000001',
        'status': 'COMPLETED',
        'customerName': 'Shailesh Kumar',
        'customerPhone': '9876543210',
        'serviceAddress': 'A 182, P C Colony, Kankarbagh, Patna',
        'scheduledDate': '2026-09-08T00:00:00.000Z',
        'scheduledFromTime': null,
        'scheduledToTime': null,
        'payableTotal': 0,
        'paymentStatus': 'PAID',
        'city': {'name': 'Patna'},
        'serviceCategory': {'name': 'Car Spa'},
        'timeSlot': null,
        'items': [
          {'name': 'GEN'},
        ],
        'updatedAt': '2026-09-08T06:30:00.000Z',
      };

  test('a subscription visit row parses', () {
    final booking = BookingModel.fromJson(visitRow());

    expect(booking.kind, 'VISIT');
    expect(booking.isSubscriptionVisit, isTrue);
    expect(booking.status, 'COMPLETED');
    expect(booking.items.single.name, 'GEN');
    expect(booking.payableTotal, 0);
  });

  test('an item with only a name does not throw', () {
    // The exact failure: `json['id'] as int` on a row that has no item id.
    expect(
      () => BookingItemModel.fromJson({'name': 'GEN'}),
      returnsNormally,
    );
  });

  test('a booking row is still a booking', () {
    // No `kind` at all — every existing endpoint — must keep behaving as one,
    // because the detail screen is opened by id and a visit has no detail.
    final booking = BookingModel.fromJson({
      ...visitRow(),
      'kind': null,
      'items': <Map<String, dynamic>>[],
    });

    expect(booking.kind, 'BOOKING');
    expect(booking.isSubscriptionVisit, isFalse);
  });

  test('a whole history response survives one odd row', () {
    final rows = [visitRow(), visitRow(), visitRow()];
    final parsed = rows.map(BookingModel.fromJson).toList();
    expect(parsed, hasLength(3));
  });
}
