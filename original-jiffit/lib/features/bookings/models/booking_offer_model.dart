class BookingOfferModel {
  final int offerId;
  final String eventId;
  final int bookingId;
  final String bookingNo;
  final String service;
  final DateTime scheduledStartAt;
  final DateTime offerExpiresAt;
  final int etaSeconds;
  final int distanceMeters;
  final DateTime? expectedArrivalAt;
  final double payout;
  final String role;
  final int requiredTeamCount;
  final String safeArea;

  const BookingOfferModel({
    required this.offerId, required this.eventId, required this.bookingId,
    required this.bookingNo, required this.service, required this.scheduledStartAt,
    required this.offerExpiresAt, required this.etaSeconds, required this.distanceMeters,
    this.expectedArrivalAt, required this.payout, required this.role,
    required this.requiredTeamCount, required this.safeArea,
  });

  factory BookingOfferModel.fromJson(Map<String, dynamic> json) {
    final dispatch = json['dispatch'] as Map<String, dynamic>?;
    final booking = dispatch?['booking'] as Map<String, dynamic>?;
    final items = booking?['items'] as List<dynamic>? ?? const [];
    return BookingOfferModel(
      offerId: (json['offerId'] ?? json['id'] as num).toInt(),
      eventId: json['eventId']?.toString() ?? '',
      bookingId: (json['bookingId'] as num).toInt(),
      bookingNo: json['bookingNo']?.toString() ?? booking?['bookingNo']?.toString() ?? '',
      service: json['service']?.toString() ?? items.map((item) => (item as Map)['name']).join(', '),
      scheduledStartAt: DateTime.parse((json['scheduledStartAt'] ?? dispatch?['scheduledStartAt']).toString()).toLocal(),
      offerExpiresAt: DateTime.parse(json['offerExpiresAt'].toString()).toLocal(),
      etaSeconds: (json['etaSeconds'] as num?)?.toInt() ?? 0,
      distanceMeters: (json['distanceMeters'] as num?)?.toInt() ?? 0,
      expectedArrivalAt: json['expectedArrivalAt'] == null ? null : DateTime.tryParse(json['expectedArrivalAt'].toString())?.toLocal(),
      payout: double.tryParse((json['payout'] ?? booking?['payableTotal'] ?? 0).toString()) ?? 0,
      role: json['role']?.toString() ?? 'PRIMARY',
      requiredTeamCount: (json['requiredTeamCount'] as num?)?.toInt() ?? (booking?['requiredWorkerCount'] as num?)?.toInt() ?? 1,
      safeArea: json['safeArea']?.toString() ?? ((booking?['city'] as Map?)?['name']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toAlertMap() => {
    'offerId': offerId, 'eventId': eventId, 'bookingId': bookingId,
    'bookingNo': bookingNo, 'service': service,
    'scheduledStartAt': scheduledStartAt.toUtc().toIso8601String(),
    'offerExpiresAt': offerExpiresAt.toUtc().toIso8601String(),
    'etaSeconds': etaSeconds, 'distanceMeters': distanceMeters,
    'expectedArrivalAt': expectedArrivalAt?.toUtc().toIso8601String(),
    'payout': payout, 'role': role, 'requiredTeamCount': requiredTeamCount,
    'safeArea': safeArea, 'type': 'BOOKING_OFFER',
  };
}
