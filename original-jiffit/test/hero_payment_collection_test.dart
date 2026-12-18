import 'package:flutter_test/flutter_test.dart';
import 'package:jiffit_hero_app/features/bookings/models/hero_payment_collection.dart';

void main() {
  HeroPaymentCollection paymentWithUrl(String? url) => HeroPaymentCollection(
    bookingId: 42,
    bookingNumber: 'JB-TEST',
    amount: 118,
    currency: 'INR',
    paymentStatus: 'PENDING',
    paymentUrl: url,
  );

  test('only official HTTPS Zoho hosted-checkout URLs are QR eligible', () {
    final sandbox = [
      'https://paymentssandbox.zoho.in',
      'paymentlink',
      'synthetic',
    ].join('/');
    final live = [
      'https://payments.zoho.in',
      'paymentlink',
      'synthetic',
    ].join('/');
    expect(paymentWithUrl(sandbox).trustedCheckoutUrl, sandbox);
    expect(paymentWithUrl(live).trustedCheckoutUrl, live);
    final directMerchantUri = ['upi:', '', 'pay?pa=synthetic'].join('/');
    expect(paymentWithUrl(directMerchantUri).trustedCheckoutUrl, isNull);
    expect(
      paymentWithUrl('https://example.invalid/payment').trustedCheckoutUrl,
      isNull,
    );
    expect(
      paymentWithUrl(
        'http://paymentssandbox.zoho.in/payment',
      ).trustedCheckoutUrl,
      isNull,
    );
  });

  // A real LIVE payment link created 2026-09-16: Zoho's Payment Links API
  // returned this zohopy.in short URL as paymentUrl, not a payments.zoho.in
  // one directly. Every LIVE hero QR was unusable until zohopy.in was trusted.
  test('zohopy.in short links from the live Payment Links API are accepted', () {
    final url = 'https://zohopy.in/Ew6cp';
    expect(paymentWithUrl(url).trustedCheckoutUrl, url);
  });
  test('QR session is memory-only and clears on screen disposal/back', () {
    final session = HeroPaymentQrSession();
    final url = [
      'https://paymentssandbox.zoho.in',
      'paymentlink',
      'volatile',
    ].join('/');
    expect(session.setFrom(paymentWithUrl(url)), isTrue);
    expect(session.checkoutUrl, url);
    session.clear();
    expect(session.checkoutUrl, isNull);
  });

  test('response parser accepts backend booking number and paid status', () {
    final parsed = HeroPaymentCollection.fromJson({
      'bookingId': 42,
      'bookingNumber': 'JB-TEST',
      'amount': '118.00',
      'currency': 'INR',
      'paymentStatus': 'PAID',
      'attemptStatus': 'PAID',
    });
    expect(parsed.bookingNumber, 'JB-TEST');
    expect(parsed.amount, 118);
    expect(parsed.isPaid, isTrue);
  });
}
