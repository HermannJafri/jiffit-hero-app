import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';
import 'cart_provider.dart';

/// A line of an order, as it was charged.
class ShopOrderLine {
  final String name;
  final String? size;
  final double unitPrice;
  final int quantity;
  final double totalAmount;

  const ShopOrderLine({
    required this.name,
    this.size,
    required this.unitPrice,
    required this.quantity,
    required this.totalAmount,
  });

  factory ShopOrderLine.fromJson(Map<String, dynamic> j) => ShopOrderLine(
        name: j['name'] as String? ?? '',
        size: j['size'] as String?,
        unitPrice: double.tryParse(j['unitPrice']?.toString() ?? '') ?? 0,
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        totalAmount: double.tryParse(j['totalAmount']?.toString() ?? '') ?? 0,
      );
}

/// An order a hero placed from the shop.
class ShopOrder {
  final int id;
  final String orderNo;
  final String status;
  final String paymentMethod;
  final double itemsTotal;
  final DateTime placedAt;
  final DateTime? deliveredAt;
  final String? cancelReason;
  final List<ShopOrderLine> items;

  const ShopOrder({
    required this.id,
    required this.orderNo,
    required this.status,
    required this.paymentMethod,
    required this.itemsTotal,
    required this.placedAt,
    this.deliveredAt,
    this.cancelReason,
    this.items = const [],
  });

  /// Whether the hero can still call it off themselves.
  bool get isCancellable => status == 'PLACED' || status == 'CONFIRMED';

  factory ShopOrder.fromJson(Map<String, dynamic> j) => ShopOrder(
        id: j['id'] as int,
        orderNo: j['orderNo'] as String? ?? '',
        status: j['status'] as String? ?? 'PLACED',
        paymentMethod: j['paymentMethod'] as String? ?? 'SALARY_DEDUCTION',
        itemsTotal: double.tryParse(j['itemsTotal']?.toString() ?? '') ?? 0,
        placedAt: DateTime.tryParse(j['placedAt']?.toString() ?? '') ?? DateTime.now(),
        deliveredAt: DateTime.tryParse(j['deliveredAt']?.toString() ?? ''),
        cancelReason: j['cancelReason'] as String?,
        items: (j['items'] as List<dynamic>? ?? const [])
            .map((e) => ShopOrderLine.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// The hero's own orders, newest first.
///
/// This screen used to render three hardcoded examples, so a hero was shown
/// deliveries that had never happened.
final shopOrdersProvider = FutureProvider<List<ShopOrder>>((ref) async {
  final res = await dio.get(APIEndpoints.shopOrders);
  final list = (res.data['data'] as List<dynamic>? ?? const []);
  return list
      .map((e) => ShopOrder.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
});

/// Places the basket as an order.
///
/// Nothing is charged here: the order is a request the office confirms, and
/// the cost reaches the hero as a deduction on the payslip once it is
/// delivered. Throws the server's own message so a refusal — the last pair of
/// gloves went to someone else — is shown as written rather than as
/// "something went wrong".
Future<ShopOrder> placeShopOrder(List<CartItem> cart, {String? note}) async {
  try {
    final res = await dio.post(APIEndpoints.shopOrders, data: {
      'items': [
        for (final item in cart)
          {
            'productId': int.tryParse(item.id) ?? item.id,
            'quantity': item.quantity,
            'size': item.size,
          },
      ],
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return ShopOrder.fromJson(Map<String, dynamic>.from(res.data['data'] as Map));
  } on DioException catch (e) {
    final message = (e.response?.data as Map?)?['message'] as String?;
    throw ShopOrderFailure(message ?? 'Could not place your order. Please try again.');
  }
}

Future<void> cancelShopOrder(int orderId) async {
  try {
    await dio.patch(APIEndpoints.cancelShopOrder(orderId));
  } on DioException catch (e) {
    final message = (e.response?.data as Map?)?['message'] as String?;
    throw ShopOrderFailure(message ?? 'Could not cancel this order.');
  }
}

/// A refusal the hero should read, not a crash.
class ShopOrderFailure implements Exception {
  final String message;
  const ShopOrderFailure(this.message);

  @override
  String toString() => message;
}
