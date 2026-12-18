import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/api_error.dart';

class AttendanceState {
  final int? attendanceId;
  final bool isOnline;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;

  /// The day was closed because the hero never punched out: a half day at
  /// most, and [checkedOutAt] is not a punch-out time to show.
  final bool punchOutMissed;

  /// When today's shift ends. Before it, punching out needs an approved
  /// early punch-out request, and after a punch-out, punching in again needs
  /// an approved punch-in-again request.
  final DateTime? shiftEndsAt;

  /// The latest request of each kind for today: PENDING, APPROVED, REJECTED,
  /// CANCELLED or USED, with the hero's reason and the office's note.
  final String? earlyStatus;
  final String? earlyReason;
  final String? earlyNote;
  final String? againStatus;
  final String? againReason;
  final String? againNote;

  /// Today's request to punch in after the late cut-off: PENDING, APPROVED,
  /// REJECTED or USED. Approved, the hero punches in and the day is a half
  /// day; rejected, the day is absent.
  final String? lateStatus;
  final String? lateNote;

  /// Whether today's single attendance row already exists.
  ///
  /// The server allows one per calendar day, so this is what decides whether
  /// checking in is even possible — not [isOnline], which goes false the
  /// moment the day is closed. A hero whose day was closed early (their own
  /// punch-out, or a missed one) is offline *and* unable to check in
  /// again, and the app has to say so rather than offer a button that fails.
  bool get markedToday {
    final at = checkedInAt;
    if (at == null) return false;
    final now = DateTime.now();
    return at.year == now.year && at.month == now.month && at.day == now.day;
  }
  final bool isLoading;
  final String? error;

  const AttendanceState({
    this.attendanceId,
    this.isOnline = false,
    this.checkedInAt,
    this.checkedOutAt,
    this.punchOutMissed = false,
    this.shiftEndsAt,
    this.earlyStatus,
    this.earlyReason,
    this.earlyNote,
    this.againStatus,
    this.againReason,
    this.againNote,
    this.lateStatus,
    this.lateNote,
    this.isLoading = false,
    this.error,
  });

  AttendanceState copyWith({
    int? attendanceId,
    bool? isOnline,
    DateTime? checkedInAt,
    DateTime? checkedOutAt,
    bool? punchOutMissed,
    bool? isLoading,
    String? error,
  }) {
    return AttendanceState(
      attendanceId: attendanceId ?? this.attendanceId,
      isOnline: isOnline ?? this.isOnline,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      checkedOutAt: checkedOutAt ?? this.checkedOutAt,
      punchOutMissed: punchOutMissed ?? this.punchOutMissed,
      shiftEndsAt: shiftEndsAt,
      earlyStatus: earlyStatus,
      earlyReason: earlyReason,
      earlyNote: earlyNote,
      againStatus: againStatus,
      againReason: againReason,
      againNote: againNote,
      lateStatus: lateStatus,
      lateNote: lateNote,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AttendanceNotifier extends StateNotifier<AttendanceState> {
  AttendanceNotifier() : super(const AttendanceState());

  Future<void> loadToday() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final res = await dio.get(APIEndpoints.attendanceToday);
      final attendance =
          res.data['data']?['attendance'] as Map<String, dynamic>?;
      if (attendance != null) {
        final checkedOutAt = attendance['checkedOutAt'] != null
            ? DateTime.parse(attendance['checkedOutAt'] as String).toLocal()
            : null;
        state = _withRequests(AttendanceState(
          attendanceId: (attendance['id'] as num?)?.toInt(),
          isOnline: checkedOutAt == null,
          checkedInAt: DateTime.parse(
            attendance['checkedInAt'] as String,
          ).toLocal(),
          checkedOutAt: checkedOutAt,
          punchOutMissed: attendance['checkoutReason'] == 'PUNCH_OUT_MISSED',
        ), (res.data['data'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{});
      } else {
        // Not punched in yet; a late punch-in request may still be waiting.
        state = _withRequests(
          const AttendanceState(),
          (res.data['data'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{},
        );
      }
    } catch (_) {
      state = const AttendanceState();
    }
  }

  Future<void> checkIn(
    double latitude,
    double longitude, {
    String? selfiePath,
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final formData = FormData.fromMap({
        'latitude': latitude,
        'longitude': longitude,
        if (selfiePath != null)
          'selfie': await MultipartFile.fromFile(
            selfiePath,
            filename: 'check-in.jpg',
          ),
      });
      final res = await dio.post(
        APIEndpoints.attendanceCheckIn,
        data: formData,
      );
      final data = res.data['data'] as Map<String, dynamic>;
      state = AttendanceState(
        attendanceId: (data['id'] as num?)?.toInt(),
        isOnline: true,
        checkedInAt: DateTime.parse(data['checkedInAt'] as String).toLocal(),
        checkedOutAt: null,
      );
    } on Exception catch (e) {
      final msg = _extractError(e);
      state = state.copyWith(isLoading: false, error: msg);
      // Late past the cut-off: the server has sent the request to the office;
      // show where it stands.
      if (_errorCode(e) == 'LATE_PUNCH_IN_NEEDS_APPROVAL') unawaited(refreshRequests());
      rethrow;
    }
  }

  static String? _errorCode(Exception e) {
    if (e is! DioException) return null;
    final data = e.response?.data;
    if (data is! Map || data['errors'] is! Map) return null;
    final raw = (data['errors'] as Map)['code'];
    if (raw is List && raw.isNotEmpty) return raw.first?.toString();
    return raw?.toString();
  }

  /// Closes the day. [latitude]/[longitude] are where the hero is standing:
  /// punching out happens at the hub, the way punching in does, and the server
  /// refuses a punch-out from outside its radius unless the hero has the
  /// away-from-hub waiver.
  Future<void> checkOut({
    required double latitude,
    required double longitude,
    String? selfiePath,
    String reason = 'HERO_INITIATED',
  }) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final formData = FormData.fromMap({
        'reason': reason,
        'latitude': latitude,
        'longitude': longitude,
        if (selfiePath != null)
          'selfie': await MultipartFile.fromFile(
            selfiePath,
            filename: 'check-out.jpg',
          ),
      });
      final res = await dio.post(
        APIEndpoints.attendanceCheckOut,
        data: formData,
      );
      final data = res.data['data'] as Map<String, dynamic>;
      state = AttendanceState(
        attendanceId: (data['id'] as num?)?.toInt(),
        isOnline: false,
        checkedInAt: DateTime.parse(data['checkedInAt'] as String).toLocal(),
        checkedOutAt: data['checkedOutAt'] != null
            ? DateTime.parse(data['checkedOutAt'] as String).toLocal()
            : null,
      );
    } on Exception catch (e) {
      final msg = _extractError(e);
      state = state.copyWith(isLoading: false, error: msg);
      rethrow;
    }
  }

  /// Updates local state to OFFLINE without a backend call.
  /// Used when the backend already closed the day: a force-logout by the
  /// dashboard, or a missed punch-out.
  void localCheckout({bool punchOutMissed = false}) {
    state = AttendanceState(
      attendanceId: state.attendanceId,
      isOnline: false,
      checkedInAt: state.checkedInAt,
      checkedOutAt: DateTime.now(),
      punchOutMissed: punchOutMissed,
    );
  }

  /// Refreshes when the shift ends and where today's requests stand. A
  /// failed fetch leaves the state as it was.
  Future<void> refreshRequests() async {
    try {
      final res = await dio.get(APIEndpoints.attendanceToday);
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>();
      if (data != null) state = _withRequests(state, data);
    } catch (_) {}
  }

  /// Asks the office: [kind] is EARLY_PUNCH_OUT or PUNCH_IN_AGAIN.
  Future<void> sendRequest(String kind, String reason) async {
    await dio.post(APIEndpoints.attendanceRequests, data: {'kind': kind, 'reason': reason});
    await refreshRequests();
  }

  Future<void> cancelRequest(String kind) async {
    await dio.delete('${APIEndpoints.attendanceRequests}/$kind');
    await refreshRequests();
  }

  /// The server's message for a failed request.
  String messageOf(Object e) =>
      e is Exception ? _extractError(e) : 'Something went wrong. Please try again.';

  static AttendanceState _withRequests(AttendanceState s, Map<String, dynamic> data) {
    final requests = (data['requests'] as Map?)?.cast<String, dynamic>();
    final early = (requests?['earlyPunchOut'] as Map?)?.cast<String, dynamic>();
    final again = (requests?['punchInAgain'] as Map?)?.cast<String, dynamic>();
    final late = (requests?['latePunchIn'] as Map?)?.cast<String, dynamic>();
    final ends = data['shiftEndsAt'];
    return AttendanceState(
      attendanceId: s.attendanceId,
      isOnline: s.isOnline,
      checkedInAt: s.checkedInAt,
      checkedOutAt: s.checkedOutAt,
      punchOutMissed: s.punchOutMissed,
      shiftEndsAt: ends is String ? DateTime.parse(ends).toLocal() : null,
      earlyStatus: early?['status'] as String?,
      earlyReason: early?['reason'] as String?,
      earlyNote: early?['decisionNote'] as String?,
      againStatus: again?['status'] as String?,
      againReason: again?['reason'] as String?,
      againNote: again?['decisionNote'] as String?,
      lateStatus: late?['status'] as String?,
      lateNote: late?['decisionNote'] as String?,
      isLoading: s.isLoading,
      error: s.error,
    );
  }

  String _extractError(Exception e) {
    // Never e.message: for a dropped connection that is the HTTP client's
    // own text, server address and all (core/api_error.dart).
    if (e is DioException) {
      return apiErrorMessage(e, fallback: 'Check-in failed. Please try again.');
    }
    return apiErrorMessage(e);
  }
}

final attendanceProvider =
    StateNotifierProvider<AttendanceNotifier, AttendanceState>((ref) {
      return AttendanceNotifier();
    });
