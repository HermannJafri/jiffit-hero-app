import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class CertificateModel {
  final int id;
  final String title;
  final String? description;
  final String fileUrl;
  final String fileType; // IMAGE | PDF
  final String? thumbnailUrl;
  final DateTime? issuedDate;
  final DateTime? validUntil;
  final DateTime createdAt;

  const CertificateModel({
    required this.id,
    required this.title,
    this.description,
    required this.fileUrl,
    required this.fileType,
    this.thumbnailUrl,
    this.issuedDate,
    this.validUntil,
    required this.createdAt,
  });

  bool get isPdf => fileType == 'PDF';

  factory CertificateModel.fromJson(Map<String, dynamic> j) => CertificateModel(
        id: j['id'] as int,
        title: j['title'] as String,
        description: j['description'] as String?,
        fileUrl: j['fileUrl'] as String,
        fileType: j['fileType'] as String? ?? 'IMAGE',
        thumbnailUrl: j['thumbnailUrl'] as String?,
        issuedDate: j['issuedDate'] != null ? DateTime.parse(j['issuedDate'] as String) : null,
        validUntil: j['validUntil'] != null ? DateTime.parse(j['validUntil'] as String) : null,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

final certificatesProvider = FutureProvider<List<CertificateModel>>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.certificates);
    final list = (res.data['data'] as List?) ?? [];
    return list.map((e) => CertificateModel.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return [];
  }
});
