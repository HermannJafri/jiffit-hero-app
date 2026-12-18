import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/api_error.dart';

class LeaveModel {
  final int id;
  final String type;
  final String fromDate;
  final String toDate;
  final bool isHalfDay;
  final double totalDays;
  final String reason;
  final String? proofUrl;
  final String status;
  final String? reviewedAt;
  final String? reviewNote;
  final String createdAt;

  const LeaveModel({
    required this.id,
    required this.type,
    required this.fromDate,
    required this.toDate,
    required this.isHalfDay,
    required this.totalDays,
    required this.reason,
    required this.proofUrl,
    required this.status,
    required this.reviewedAt,
    required this.reviewNote,
    required this.createdAt,
  });

  factory LeaveModel.fromJson(Map<String, dynamic> j) => LeaveModel(
        id: j['id'] as int,
        type: j['type'] as String,
        fromDate: j['fromDate'] as String,
        toDate: j['toDate'] as String,
        isHalfDay: j['isHalfDay'] as bool,
        totalDays: (j['totalDays'] is num) ? (j['totalDays'] as num).toDouble() : double.parse(j['totalDays'].toString()),
        reason: j['reason'] as String,
        proofUrl: j['proofUrl'] as String?,
        status: j['status'] as String,
        reviewedAt: j['reviewedAt'] as String?,
        reviewNote: j['reviewNote'] as String?,
        createdAt: j['createdAt'] as String,
      );
}

class LeaveStats {
  final int total, pending, approved, rejected, cancelled;
  const LeaveStats({required this.total, required this.pending, required this.approved, required this.rejected, required this.cancelled});
  factory LeaveStats.fromJson(Map<String, dynamic> j) => LeaveStats(
        total: j['total'] as int,
        pending: j['pending'] as int,
        approved: j['approved'] as int,
        rejected: j['rejected'] as int,
        cancelled: j['cancelled'] as int,
      );
}

class LeaveState {
  final List<LeaveModel> leaves;
  final LeaveStats? stats;
  final bool isLoading;
  final String? error;
  /// The leave types this hero may ask for today; null until the server has
  /// said (an older server never does: everything is offered). Before six
  /// months with Jiffit it is just OTHER, unpaid leave.
  final List<String>? allowedTypes;
  /// Why some types are not offered, from the server.
  final String? leaveNotice;
  const LeaveState({this.leaves = const [], this.stats, this.isLoading = false, this.error, this.allowedTypes, this.leaveNotice});

  LeaveState copyWith({List<LeaveModel>? leaves, LeaveStats? stats, bool? isLoading, String? error, List<String>? allowedTypes, String? leaveNotice}) =>
      LeaveState(
        leaves: leaves ?? this.leaves,
        stats: stats ?? this.stats,
        isLoading: isLoading ?? this.isLoading,
        error: error,
        allowedTypes: allowedTypes ?? this.allowedTypes,
        leaveNotice: leaveNotice ?? this.leaveNotice,
      );
}

class LeaveNotifier extends StateNotifier<LeaveState> {
  LeaveNotifier() : super(const LeaveState());

  Future<void> load({String? status}) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await dio.get(APIEndpoints.heroLeaves, queryParameters: status != null ? {'status': status} : null);
      final data = res.data['data'] as Map<String, dynamic>;
      final list = (data['leaves'] as List).map((e) => LeaveModel.fromJson(e as Map<String, dynamic>)).toList();
      state = state.copyWith(
        leaves: list,
        stats: LeaveStats.fromJson(data['stats'] as Map<String, dynamic>),
        isLoading: false,
        allowedTypes: (data['allowedTypes'] as List?)?.map((e) => e.toString()).toList(),
        leaveNotice: data['leaveNotice'] as String?,
      );
    } on DioException catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<void> apply({
    required String type,
    required String fromDate,
    required String toDate,
    required bool isHalfDay,
    required String reason,
    String? proofUrl,
  }) async {
    await dio.post(APIEndpoints.heroLeaves, data: {
      'type': type,
      'fromDate': fromDate,
      'toDate': toDate,
      'isHalfDay': isHalfDay,
      'reason': reason,
      if (proofUrl != null && proofUrl.trim().isNotEmpty)
        'proofUrl': proofUrl,
    });
    await load();
  }

  Future<void> cancel(int id) async {
    await dio.patch(APIEndpoints.cancelLeave(id));
    await load();
  }

  Future<void> applyWeekend({required String date, required String reason}) async {
    await dio.post(APIEndpoints.weekendLeaveRequest, data: {
      'date': date,
      'reason': reason,
    });
    await load();
  }

  // Never e.message: for a dropped connection that is the HTTP client's own
  // text, server address and all (core/api_error.dart).
  String _msg(DioException e) => apiErrorMessage(e);
}

final leaveProvider = StateNotifierProvider<LeaveNotifier, LeaveState>((ref) => LeaveNotifier());
