import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class FaqModel {
  final int id;
  final String? category;
  final String question;
  final String answer;

  const FaqModel({
    required this.id,
    this.category,
    required this.question,
    required this.answer,
  });

  factory FaqModel.fromJson(Map<String, dynamic> j) => FaqModel(
        id: j['id'] as int,
        category: j['category'] as String?,
        question: j['question'] as String,
        answer: j['answer'] as String,
      );
}

final faqsProvider = FutureProvider<List<FaqModel>>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.faqs);
    final list = (res.data['data'] as List?) ?? [];
    return list.map((e) => FaqModel.fromJson(e as Map<String, dynamic>)).toList();
  } catch (_) {
    return [];
  }
});
