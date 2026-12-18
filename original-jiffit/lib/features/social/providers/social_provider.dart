import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class SocialPostModel {
  final int id;
  final String category;
  final String mediaType; // 'IMAGE' | 'VIDEO'
  final String title;
  final String? body;
  final String? imageUrl;
  final String? videoUrl;
  final String? heroName;
  final DateTime createdAt;

  const SocialPostModel({
    required this.id,
    required this.category,
    required this.mediaType,
    required this.title,
    this.body,
    this.imageUrl,
    this.videoUrl,
    this.heroName,
    required this.createdAt,
  });

  bool get isVideo => mediaType == 'VIDEO';

  factory SocialPostModel.fromJson(Map<String, dynamic> j) => SocialPostModel(
        id: j['id'] as int,
        category: j['category'] as String,
        mediaType: j['mediaType'] as String? ?? 'IMAGE',
        title: j['title'] as String,
        body: j['body'] as String?,
        imageUrl: j['imageUrl'] as String?,
        videoUrl: j['videoUrl'] as String?,
        heroName: j['heroName'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

class SocialState {
  final List<SocialPostModel> posts;
  final bool isLoading;
  final String? error;

  const SocialState({this.posts = const [], this.isLoading = false, this.error});

  SocialState copyWith({List<SocialPostModel>? posts, bool? isLoading, String? error}) =>
      SocialState(
        posts: posts ?? this.posts,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

class SocialNotifier extends StateNotifier<SocialState> {
  SocialNotifier() : super(const SocialState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await dio.get(APIEndpoints.socialPosts);
      final data = (res.data['data'] as List?) ?? [];
      state = SocialState(
        posts: data.map((e) => SocialPostModel.fromJson(e as Map<String, dynamic>)).toList(),
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to load posts');
    }
  }
}

final socialProvider = StateNotifierProvider<SocialNotifier, SocialState>(
  (_) => SocialNotifier(),
);
