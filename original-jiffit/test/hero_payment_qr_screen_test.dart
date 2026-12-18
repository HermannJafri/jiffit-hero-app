import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/core/api_endpoints.dart';
import 'package:jiffit_hero_app/features/bookings/providers/booking_provider.dart';
import 'package:jiffit_hero_app/features/bookings/screens/hero_payment_qr_code_screen.dart';
import 'package:qr_flutter/qr_flutter.dart';

Map<String, dynamic> paymentData({required String status, String? url}) => {
  'bookingId': 42,
  'bookingNumber': 'JB-TEST',
  'amount': 118,
  'currency': 'INR',
  'paymentStatus': status,
  'attemptStatus': status == 'PAID' ? 'PAID' : 'AWAITING_CUSTOMER',
  'paymentUrl': url,
  'retryAllowed': status == 'FAILED',
};

BookingNotifier notifierFor(
  Future<Response<dynamic>> Function(RequestOptions options) respond,
) {
  final client = Dio();
  client.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        try {
          handler.resolve(await respond(options));
        } on DioException catch (error) {
          handler.reject(error);
        }
      },
    ),
  );
  return BookingNotifier(client: client);
}

Widget appWith(BookingNotifier notifier) => ProviderScope(
  overrides: [bookingProvider.overrideWith((ref) => notifier)],
  child: const MaterialApp(home: HeroPaymentQRCodeScreen(bookingId: 42)),
);

void main() {
  testWidgets('QR encodes only the validated Zoho hosted checkout URL', (
    tester,
  ) async {
    final checkoutUrl = [
      'https://paymentssandbox.zoho.in',
      'paymentlink',
      'widget-test',
    ].join('/');
    var createCalls = 0;
    final notifier = notifierFor((options) async {
      expect(options.path, APIEndpoints.heroOnlinePaymentLink(42));
      createCalls++;
      return Response(
        requestOptions: options,
        statusCode: 200,
        data: {'data': paymentData(status: 'PENDING', url: checkoutUrl)},
      );
    });

    await tester.pumpWidget(appWith(notifier));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(
      tester
          .widget<QrImageView>(find.byKey(const Key('zoho-hosted-checkout-qr')))
          .semanticsLabel,
      'Zoho hosted checkout QR',
    );
    expect(find.text('Waiting for Payment'), findsOneWidget);
    expect(createCalls, 1);
  });

  testWidgets('provider-verified refresh replaces QR with Payment Received', (
    tester,
  ) async {
    final checkoutUrl = [
      'https://paymentssandbox.zoho.in',
      'paymentlink',
      'refresh-test',
    ].join('/');
    var refreshCalls = 0;
    final notifier = notifierFor((options) async {
      if (options.path == APIEndpoints.refreshHeroPaymentStatus(42)) {
        refreshCalls++;
        return Response(
          requestOptions: options,
          statusCode: 200,
          data: {'data': paymentData(status: 'PAID')},
        );
      }
      return Response(
        requestOptions: options,
        statusCode: 200,
        data: {'data': paymentData(status: 'PENDING', url: checkoutUrl)},
      );
    });

    await tester.pumpWidget(appWith(notifier));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zoho-hosted-checkout-qr')), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('refresh-payment-status-button')));
    await tester.pumpAndSettle();
    expect(refreshCalls, 1);
    expect(find.text('Payment Received'), findsOneWidget);
    expect(find.byKey(const Key('zoho-hosted-checkout-qr')), findsNothing);
    expect(find.byKey(const Key('continue-service-button')), findsOneWidget);
  });

  testWidgets('failed link creation exposes a retry action', (tester) async {
    var calls = 0;
    final notifier = notifierFor((options) async {
      calls++;
      if (calls == 1) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      final checkoutUrl = [
        'https://paymentssandbox.zoho.in',
        'paymentlink',
        'retry-test',
      ].join('/');
      return Response(
        requestOptions: options,
        statusCode: 200,
        data: {'data': paymentData(status: 'PENDING', url: checkoutUrl)},
      );
    });

    await tester.pumpWidget(appWith(notifier));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('retry-payment-link-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('retry-payment-link-button')));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.byKey(const Key('zoho-hosted-checkout-qr')), findsOneWidget);
  });

  testWidgets('failed provider status clears stale QR and permits retry', (
    tester,
  ) async {
    final checkoutUrl = [
      'https://paymentssandbox.zoho.in',
      'paymentlink',
      'failed-status-test',
    ].join('/');
    final notifier = notifierFor((options) async {
      final failed = options.path == APIEndpoints.refreshHeroPaymentStatus(42);
      return Response(
        requestOptions: options,
        statusCode: 200,
        data: {
          'data': paymentData(
            status: failed ? 'FAILED' : 'PENDING',
            url: failed ? null : checkoutUrl,
          ),
        },
      );
    });

    await tester.pumpWidget(appWith(notifier));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('refresh-payment-status-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('zoho-hosted-checkout-qr')), findsNothing);
    expect(find.byKey(const Key('retry-payment-link-button')), findsOneWidget);
  });
}
