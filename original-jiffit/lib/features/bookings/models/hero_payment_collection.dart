class HeroPaymentCollection {
  final int bookingId;
  final String bookingNumber;
  final double amount;
  final String currency;
  final String paymentStatus;
  final String? attemptStatus;
  final String? paymentUrl;
  final DateTime? expiresAt;
  final bool retryAllowed;

  const HeroPaymentCollection({
    required this.bookingId,
    required this.bookingNumber,
    required this.amount,
    required this.currency,
    required this.paymentStatus,
    this.attemptStatus,
    this.paymentUrl,
    this.expiresAt,
    this.retryAllowed = false,
  });

  bool get isPaid => paymentStatus.toUpperCase() == 'PAID';

  // Zoho's Payment Links API returns a zohopy.in short URL as paymentUrl in
  // LIVE, not payments.zoho.in directly — confirmed against a real created
  // link, 2026-09-16. It redirects straight through to payments.zoho.in.
  // Without it every LIVE hero QR came back unusable: setFrom() rejected the
  // link and the screen showed "Secure checkout is unavailable" with no QR.
  String? get trustedCheckoutUrl {
    final value = paymentUrl;
    if (value == null) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.pathSegments.isEmpty ||
        !const {
          'paymentssandbox.zoho.in',
          'payments.zoho.in',
          'zohopy.in',
        }.contains(uri.host.toLowerCase())) {
      return null;
    }
    return uri.toString();
  }

  factory HeroPaymentCollection.fromJson(Map<String, dynamic> json) {
    final rawAmount = json['amount'];
    final rawExpiry = json['expiresAt'];
    return HeroPaymentCollection(
      bookingId: (json['bookingId'] as num).toInt(),
      bookingNumber:
          json['bookingNumber']?.toString() ??
          json['bookingNo']?.toString() ??
          '',
      amount: rawAmount is num
          ? rawAmount.toDouble()
          : double.tryParse(rawAmount?.toString() ?? '') ?? 0,
      currency: json['currency']?.toString() ?? 'INR',
      paymentStatus: json['paymentStatus']?.toString() ?? 'UNPAID',
      attemptStatus: json['attemptStatus']?.toString(),
      paymentUrl: json['paymentUrl']?.toString(),
      expiresAt: rawExpiry == null
          ? null
          : DateTime.tryParse(rawExpiry.toString()),
      retryAllowed: json['retryAllowed'] as bool? ?? false,
    );
  }
}

class HeroPaymentQrSession {
  String? _checkoutUrl;

  String? get checkoutUrl => _checkoutUrl;

  bool setFrom(HeroPaymentCollection payment) {
    final trusted = payment.trustedCheckoutUrl;
    if (trusted == null) return false;
    _checkoutUrl = trusted;
    return true;
  }

  void clear() => _checkoutUrl = null;
}
