import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Hero payment UI has no manual online-paid assertion or card fields',
    () {
      final paymentScreen = File(
        'lib/features/bookings/screens/payment_screen.dart',
      ).readAsStringSync();
      final qrScreen = File(
        'lib/features/bookings/screens/hero_payment_qr_code_screen.dart',
      ).readAsStringSync();
      final combined = '$paymentScreen\n$qrScreen';

      expect(combined, isNot(contains('Confirm UPI & Complete')));
      expect(combined, isNot(contains('Online Paid')));
      expect(combined, isNot(contains('UPI Paid')));
      expect(combined, isNot(contains('Card Number')));
      expect(combined, isNot(contains('CVV')));
      expect(combined, isNot(contains('SharedPreferences')));
      expect(combined, contains('_session.clear();'));
      expect(combined, contains('Online payment is confirmed only by Zoho.'));
      expect(paymentScreen, contains('Yes, cash received'));
      expect(combined, contains('Refresh Payment Status'));
    },
  );
}
