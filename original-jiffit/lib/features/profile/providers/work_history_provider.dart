import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class WorkHistoryEntry {
  final int id;
  final String bookingNo;
  final String status;
  final String serviceAddress;
  final String? scheduledFromTime;
  final String? scheduledToTime;
  final DateTime? scheduledDate;
  final double payableTotal;
  final String? cityName;
  final String? serviceCategoryName;
  final String? itemName;
  final DateTime updatedAt;

  /// What the hero was paid for this row.
  ///
  /// payableTotal is the customer's price and is zero on every subscription
  /// visit, which is why this screen showed ₹0 against a month of work. For a
  /// commission hero this is their share of what the visit was worth.
  final double heroEarning;

  /// Whether this row is a subscription visit rather than a booking.
  final String kind;

  bool get isSubscriptionVisit => kind == 'VISIT';

  const WorkHistoryEntry({
    required this.id,
    required this.bookingNo,
    required this.status,
    required this.serviceAddress,
    this.scheduledFromTime,
    this.scheduledToTime,
    this.scheduledDate,
    required this.payableTotal,
    this.cityName,
    this.serviceCategoryName,
    this.itemName,
    required this.updatedAt,
    this.heroEarning = 0,
    this.kind = 'BOOKING',
  });

  factory WorkHistoryEntry.fromJson(Map<String, dynamic> j) {
    final items = (j['items'] as List?) ?? [];
    String? itemName;
    if (items.isNotEmpty) {
      itemName = (items.first as Map<String, dynamic>)['name'] as String?;
    }
    return WorkHistoryEntry(
      id: j['id'] as int,
      bookingNo: j['bookingNo'] as String,
      status: j['status'] as String,
      serviceAddress: j['serviceAddress'] as String? ?? '',
      scheduledFromTime: j['scheduledFromTime'] as String?,
      scheduledToTime: j['scheduledToTime'] as String?,
      scheduledDate: j['scheduledDate'] != null ? DateTime.parse(j['scheduledDate'] as String) : null,
      payableTotal: double.tryParse(j['payableTotal']?.toString() ?? '0') ?? 0,
      cityName: (j['city'] as Map<String, dynamic>?)?['name'] as String?,
      serviceCategoryName: (j['serviceCategory'] as Map<String, dynamic>?)?['name'] as String?,
      itemName: itemName,
      updatedAt: DateTime.parse(j['updatedAt'] as String),
      heroEarning: double.tryParse(j['heroEarning']?.toString() ?? '') ?? 0,
      kind: j['kind'] as String? ?? 'BOOKING',
    );
  }
}

class WorkHistoryFilter {
  final int year;
  final int month;

  const WorkHistoryFilter({required this.year, required this.month});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is WorkHistoryFilter &&
            runtimeType == other.runtimeType &&
            year == other.year &&
            month == other.month;
  }

  @override
  int get hashCode => Object.hash(year, month);
}

final workHistoryProvider =
    FutureProvider.family<List<WorkHistoryEntry>, WorkHistoryFilter>((ref, filter) async {
  try {
    final res = await dio.get(
      APIEndpoints.myHistory,
      queryParameters: {
        'year': filter.year,
        'month': filter.month,
      },
    );
    final list = (res.data['data'] as List?) ?? [];
    return list.map((e) => WorkHistoryEntry.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return [];
  }
});
