import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

/// One piece of company equipment currently in this hero's hands.
///
/// Not a purchase. The hero paid nothing for it and owes nothing for it — but
/// it is the company's, and it has to go back. The screen built on this exists
/// so a hero can see what is on them without asking the office.
class MyAssetModel {
  final int id;
  final String assetCode;
  final String? serialNumber;
  final String productName;
  final String? imageUrl;
  final String hubName;
  final String condition;
  final DateTime? issuedAt;

  const MyAssetModel({
    required this.id,
    required this.assetCode,
    this.serialNumber,
    required this.productName,
    this.imageUrl,
    required this.hubName,
    required this.condition,
    this.issuedAt,
  });

  factory MyAssetModel.fromJson(Map<String, dynamic> j) {
    final product = j['product'] as Map<String, dynamic>?;
    final hub = j['hub'] as Map<String, dynamic>?;
    return MyAssetModel(
      id: j['id'] as int,
      assetCode: j['assetCode'] as String? ?? '',
      serialNumber: j['serialNumber'] as String?,
      productName: product?['name'] as String? ?? 'Equipment',
      imageUrl: product?['imageUrl'] as String?,
      hubName: hub?['name'] as String? ?? '',
      condition: j['condition'] as String? ?? 'GOOD',
      issuedAt: j['issuedAt'] != null ? DateTime.tryParse(j['issuedAt'].toString()) : null,
    );
  }
}

final myAssetsProvider = FutureProvider<List<MyAssetModel>>((ref) async {
  final res = await dio.get(APIEndpoints.shopMyAssets);
  final list = (res.data['data'] as List?) ?? [];
  return list.map((e) => MyAssetModel.fromJson(e as Map<String, dynamic>)).toList();
});
