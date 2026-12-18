import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/booking_model.dart';
import 'package:jiffit_hero_app/features/bookings/providers/booking_provider.dart';
import 'package:jiffit_hero_app/features/bookings/screens/payment_screen.dart';

/// A booking the customer already paid for, online or from the wallet, is not
/// a collection. The screen after the work is done must say so, and must not
/// offer a way to take the money a second time.
class _Holding extends BookingNotifier {
  _Holding(BookingModel booking) : super(client: Dio()) {
    state = BookingState(bookings: [booking]);
  }
}

BookingModel _booking({required String paymentStatus, String? paymentMethod}) =>
    BookingModel.fromJson({
      'id': 42,
      'bookingNo': 'JB-TEST',
      'assignedHeroId': 7,
      'customerName': 'Sanjay Kumar',
      'customerPhone': '7004200570',
      'serviceAddress': 'Patna',
      'payableTotal': '5800.00',
      'paymentMethod': paymentMethod,
      'status': 'IN_PROGRESS',
      'paymentStatus': paymentStatus,
    });

Widget _app(BookingModel booking) => ProviderScope(
  overrides: [bookingProvider.overrideWith((ref) => _Holding(booking))],
  child: const MaterialApp(home: PaymentScreen(bookingId: 42)),
);

void main() {
  testWidgets('paid online: says so, and offers nothing to collect', (tester) async {
    await tester.pumpWidget(_app(_booking(paymentStatus: 'PAID', paymentMethod: 'ONLINE')));
    await tester.pump();

    expect(find.text('Payment Received'), findsWidgets);
    expect(find.text('Paid by customer'), findsOneWidget);
    expect(find.byKey(const Key('already-paid-notice')), findsOneWidget);
    expect(find.byKey(const Key('continue-paid-service-button')), findsOneWidget);

    expect(find.text('Collect Payment'), findsNothing);
    expect(find.text('Amount to Collect'), findsNothing);
    expect(find.byKey(const Key('hosted-qr-payment-option')), findsNothing);
    expect(find.byKey(const Key('cash-payment-option')), findsNothing);
  });

  testWidgets('unpaid: the collection screen as before', (tester) async {
    // Tall enough for all three options: UPI QR, Secure QR and Cash.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_booking(paymentStatus: 'UNPAID')));
    await tester.pump();

    expect(find.text('Collect Payment'), findsOneWidget);
    expect(find.text('Amount to Collect'), findsOneWidget);
    expect(find.byKey(const Key('upi-qr-payment-option')), findsOneWidget);
    expect(find.byKey(const Key('hosted-qr-payment-option')), findsOneWidget);
    expect(find.byKey(const Key('cash-payment-option')), findsOneWidget);
    expect(find.byKey(const Key('already-paid-notice')), findsNothing);
  });
}
