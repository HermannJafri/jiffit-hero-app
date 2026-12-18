import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class TrainingVideoModel {
  final int id;
  final String title;
  final String? description;
  final String videoUrl;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final int sortOrder;
  final String categoryName;
  final int categoryId;
  final DateTime createdAt;

  const TrainingVideoModel({
    required this.id,
    required this.title,
    this.description,
    required this.videoUrl,
    this.thumbnailUrl,
    this.durationSeconds,
    required this.sortOrder,
    required this.categoryName,
    required this.categoryId,
    required this.createdAt,
  });

  String get formattedDuration {
    if (durationSeconds == null) return '';
    final m = durationSeconds! ~/ 60;
    final s = durationSeconds! % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  factory TrainingVideoModel.fromJson(Map<String, dynamic> j) {
    final cat = j['category'] as Map<String, dynamic>? ?? {};
    return TrainingVideoModel(
      id: j['id'] as int,
      title: j['title'] as String,
      description: j['description'] as String?,
      videoUrl: j['videoUrl'] as String,
      thumbnailUrl: j['thumbnailUrl'] as String?,
      durationSeconds: j['durationSeconds'] as int?,
      sortOrder: j['sortOrder'] as int? ?? 0,
      categoryName: cat['name'] as String? ?? '',
      categoryId: cat['id'] as int? ?? 0,
      createdAt: DateTime.parse(j['createdAt'] as String),
    );
  }
}

class TrainingState {
  final List<TrainingVideoModel> videos;
  final bool isLoading;
  final String? error;

  const TrainingState({this.videos = const [], this.isLoading = false, this.error});

  TrainingState copyWith({List<TrainingVideoModel>? videos, bool? isLoading, String? error}) =>
      TrainingState(
        videos: videos ?? this.videos,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );

  Map<String, List<TrainingVideoModel>> get byCategory {
    final map = <String, List<TrainingVideoModel>>{};
    for (final v in videos) {
      (map[v.categoryName] ??= []).add(v);
    }
    return map;
  }
}

class TrainingNotifier extends StateNotifier<TrainingState> {
  TrainingNotifier() : super(const TrainingState());

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await dio.get(APIEndpoints.trainingVideos);
      final data = (res.data['data'] as List?) ?? [];
      state = TrainingState(
        videos: data.map((e) => TrainingVideoModel.fromJson(e as Map<String, dynamic>)).toList(),
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: 'Failed to load training videos');
    }
  }
}

final trainingProvider = StateNotifierProvider<TrainingNotifier, TrainingState>(
  (_) => TrainingNotifier(),
);
