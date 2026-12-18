import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class ShopProductModel {
  final int id;
  final String name;
  final String? description;
  final String? imageUrl;
  final double price;
  final double? mrp;
  final String? sizes;
  final int stock;
  final String shopCategoryName;
  final String? serviceCategoryName; // null = general
  /// 'SALARY_DEDUCTION' or 'RETURNABLE_ASSET'. A shirt is sold and gone; a
  /// drill is lent, costs the hero nothing, and has to come back.
  final String productType;

  const ShopProductModel({
    required this.id,
    required this.name,
    this.description,
    this.imageUrl,
    required this.price,
    this.mrp,
    this.sizes,
    required this.stock,
    required this.shopCategoryName,
    this.serviceCategoryName,
    this.productType = 'SALARY_DEDUCTION',
  });

  bool get isGeneral => serviceCategoryName == null;

  /// Lent, not sold: nothing comes off the hero's pay, and it stays the
  /// company's until it is handed back.
  bool get isLent => productType == 'RETURNABLE_ASSET';
  List<String> get sizeList =>
      sizes == null || sizes!.trim().isEmpty ? const [] : sizes!.split(',').map((s) => s.trim()).toList();

  factory ShopProductModel.fromJson(Map<String, dynamic> j) {
    return ShopProductModel(
      id: j['id'] as int,
      name: j['name'] as String,
      description: j['description'] as String?,
      imageUrl: j['imageUrl'] as String?,
      price: double.tryParse(j['price']?.toString() ?? '0') ?? 0,
      mrp: j['mrp'] != null ? double.tryParse(j['mrp'].toString()) : null,
      sizes: j['sizes'] as String?,
      stock: (j['stock'] as num?)?.toInt() ?? 0,
      shopCategoryName: (j['shopCategory'] as Map<String, dynamic>?)?['name'] as String? ?? 'Other',
      serviceCategoryName: (j['serviceCategory'] as Map<String, dynamic>?)?['name'] as String?,
      // Anything the server does not classify is a sale, which is what it was
      // before this existed.
      productType: j['productType'] as String? ?? 'SALARY_DEDUCTION',
    );
  }
}

final shopProductsProvider = FutureProvider<List<ShopProductModel>>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.shopProducts);
    final list = (res.data['data'] as List?) ?? [];
    return list.map((e) => ShopProductModel.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return [];
  }
});
