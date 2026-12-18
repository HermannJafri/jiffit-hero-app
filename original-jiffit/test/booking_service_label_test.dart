import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';

/// The hero and the office must call one booking by one name.
///
/// The dashboard settled this in features/bookings/components/booking-list.tsx:
/// the line's own name first, the catalogue service it draws on second. These
/// pin the app to the same order, so the two cannot drift apart again.
BookingItemModel item({required String name, String? serviceName}) =>
    BookingItemModel.fromJson({
      'id': 1,
      'name': name,
      'quantity': 1,
      'unitPrice': '100',
      'totalAmount': '100',
      if (serviceName != null) 'service': {'name': serviceName},
    });

void main() {
  test('the line own name wins over the catalogue service name', () {
    // A package purchase records the pack on the line. Reading the service
    // first turned every size of every pack into the same word.
    final line = item(name: '1000 Litre Tank', serviceName: 'Water Tank Cleaning');
    expect(line.displayName, '1000 Litre Tank');
  });

  test('a line with no name of its own falls back to the service', () {
    final line = item(name: '   ', serviceName: 'Complete Kitchen Cleaning');
    expect(line.displayName, 'Complete Kitchen Cleaning');
  });

  test('a line with neither reads empty rather than throwing', () {
    expect(item(name: '').displayName, '');
  });

  test('the line name is trimmed, so padding never reaches the screen', () {
    expect(item(name: '  Chimney Cleaning  ').displayName, 'Chimney Cleaning');
  });
}
