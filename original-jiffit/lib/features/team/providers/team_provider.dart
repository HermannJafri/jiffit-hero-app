import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/api_error.dart';

class HeroPublic {
  final int id;
  final String? name;
  final String phone;
  final String? profilePhotoUrl;
  final List<String> jobRoles;
  final String? hubName;
  final String? cityName;

  /// Clocked in, inside their shift and online right now. Only sent with
  /// helper suggestions; false everywhere else.
  final bool onShiftNow;

  /// How far this hero is from the booking's customer, when it could be
  /// worked out. Only sent with helper suggestions.
  final double? distanceMeters;

  /// With team jobs: the partner who comes with this team's lead.
  final String? teamPartnerName;

  const HeroPublic({
    required this.id,
    this.name,
    required this.phone,
    this.profilePhotoUrl,
    this.jobRoles = const [],
    this.hubName,
    this.cityName,
    this.onShiftNow = false,
    this.distanceMeters,
    this.teamPartnerName,
  });

  factory HeroPublic.fromJson(Map<String, dynamic> j) => HeroPublic(
        id: j['id'] as int,
        name: j['name'] as String?,
        phone: j['phone'] as String? ?? '',
        profilePhotoUrl: j['profilePhotoUrl'] as String?,
        jobRoles: (j['jobRoles'] as List<dynamic>? ?? [])
            .map((e) => (e as Map<String, dynamic>)['name'] as String)
            .toList(),
        hubName: (j['hub'] as Map<String, dynamic>?)?['name'] as String?,
        cityName: (j['city'] as Map<String, dynamic>?)?['name'] as String?,
        onShiftNow: j['onShiftNow'] == true,
        distanceMeters: (j['distanceMeters'] as num?)?.toDouble(),
        teamPartnerName: (j['teamPartner'] as Map<String, dynamic>?)?['name'] as String?,
      );
}

class TeamBooking {
  final int id;
  final String bookingNo;
  final String status;
  final String customerName;
  final String serviceAddress;
  final String? scheduledDate;
  final String? scheduledFromTime;
  final String? scheduledToTime;
  final double payableTotal;
  final List<TeamBookingMember> members;

  /// How many heroes the job needs in total, the lead included.
  final int requiredWorkerCount;

  /// The hero leading the booking. [members] lists only those who joined, so
  /// the team's size is members plus this one.
  final int? assignedHeroId;

  const TeamBooking({
    required this.id,
    required this.bookingNo,
    required this.status,
    required this.customerName,
    required this.serviceAddress,
    this.scheduledDate,
    this.scheduledFromTime,
    this.scheduledToTime,
    required this.payableTotal,
    this.members = const [],
    this.requiredWorkerCount = 1,
    this.assignedHeroId,
  });

  factory TeamBooking.fromJson(Map<String, dynamic> j) => TeamBooking(
        id: j['id'] as int,
        bookingNo: j['bookingNo'] as String,
        status: j['status'] as String? ?? '',
        customerName: j['customerName'] as String? ?? '',
        serviceAddress: j['serviceAddress'] as String? ?? '',
        scheduledDate: j['scheduledDate'] as String?,
        scheduledFromTime: j['scheduledFromTime'] as String?,
        scheduledToTime: j['scheduledToTime'] as String?,
        payableTotal: double.tryParse(j['payableTotal'].toString()) ?? 0,
        requiredWorkerCount: (j['requiredWorkerCount'] as num?)?.toInt() ?? 1,
        assignedHeroId: (j['assignedHeroId'] as num?)?.toInt(),
        members: (j['teamMembers'] as List<dynamic>? ?? [])
            .map(
              (e) =>
                  TeamBookingMember.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
      );
}

class TeamBookingMember {
  final int id;
  final String status;
  final String? joinedAt;
  final HeroPublic hero;

  const TeamBookingMember({
    required this.id,
    required this.status,
    this.joinedAt,
    required this.hero,
  });

  factory TeamBookingMember.fromJson(Map<String, dynamic> j) =>
      TeamBookingMember(
        id: j['id'] as int,
        status: j['status'] as String? ?? 'ACTIVE',
        joinedAt: j['joinedAt'] as String?,
        hero: HeroPublic.fromJson(j['hero'] as Map<String, dynamic>),
      );
}

class TeamRequest {
  final int id;
  final String status;
  final String? message;
  final String? respondedAt;
  final String expiresAt;
  final String createdAt;
  final TeamRequestPreview preview;
  final HeroPublic? inviter;
  final HeroPublic? invitee;

  const TeamRequest({
    required this.id,
    required this.status,
    this.message,
    this.respondedAt,
    required this.expiresAt,
    required this.createdAt,
    required this.preview,
    this.inviter,
    this.invitee,
  });

  factory TeamRequest.fromJson(Map<String, dynamic> j) => TeamRequest(
        id: j['id'] as int,
        status: j['status'] as String? ?? 'PENDING',
        message: j['message'] as String?,
        respondedAt: j['respondedAt'] as String?,
        expiresAt: j['expiresAt'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        preview: TeamRequestPreview.fromJson(j['preview'] as Map<String, dynamic>? ?? const {}),
        inviter: j['inviterHero'] != null
            ? HeroPublic.fromJson(j['inviterHero'] as Map<String, dynamic>)
            : null,
        invitee: j['inviteeHero'] != null
            ? HeroPublic.fromJson(j['inviteeHero'] as Map<String, dynamic>)
            : null,
      );
}

class TeamRequestPreview {
  final int bookingId;
  final String bookingNo;
  final String serviceName;
  final String? scheduledDate;
  final String? scheduledFromTime;
  final String? scheduledToTime;
  final int? estimatedDurationMinutes;
  final String mainHeroName;
  final String requiredRole;
  final List<String> requiredSkills;
  final int currentParticipantCount;
  final int requiredWorkerCount;
  final String approximateArea;

  const TeamRequestPreview({
    required this.bookingId, required this.bookingNo, required this.serviceName,
    this.scheduledDate, this.scheduledFromTime, this.scheduledToTime,
    this.estimatedDurationMinutes, required this.mainHeroName,
    required this.requiredRole, this.requiredSkills = const [],
    required this.currentParticipantCount, required this.requiredWorkerCount,
    required this.approximateArea,
  });

  factory TeamRequestPreview.fromJson(Map<String, dynamic> j) => TeamRequestPreview(
        bookingId: (j['bookingId'] as num?)?.toInt() ?? 0,
        bookingNo: j['bookingNo'] as String? ?? '',
        serviceName: j['serviceName'] as String? ?? 'Service',
        scheduledDate: j['scheduledDate'] as String?,
        scheduledFromTime: j['scheduledFromTime'] as String?,
        scheduledToTime: j['scheduledToTime'] as String?,
        estimatedDurationMinutes: (j['estimatedDurationMinutes'] as num?)?.toInt(),
        mainHeroName: j['mainHeroName'] as String? ?? 'Primary Hero',
        requiredRole: j['requiredRole'] as String? ?? 'HELPER',
        requiredSkills: (j['requiredSkills'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        currentParticipantCount: (j['currentParticipantCount'] as num?)?.toInt() ?? 0,
        requiredWorkerCount: (j['requiredWorkerCount'] as num?)?.toInt() ?? 1,
        approximateArea: j['approximateArea'] as String? ?? '',
      );
}

class TeamState {
  final List<TeamBooking> activeBookings;
  final List<TeamBooking> pastBookings;
  final List<TeamRequest> sent;
  final List<TeamRequest> received;
  final List<HeroPublic> searchResults;

  /// Why the last search came back empty, in the server's own words.
  ///
  /// An empty list on its own told the Hero nothing: everybody out on a job
  /// looks exactly like nobody trained on the service, and only one of those
  /// is worth waiting on. Null whenever there are results to show.
  final String? searchNotice;
  final Map<String, dynamic>? incomingRequestAlert;
  final bool isLoading;
  final String? error;

  const TeamState({
    this.activeBookings = const [],
    this.pastBookings = const [],
    this.sent = const [],
    this.received = const [],
    this.searchResults = const [],
    this.searchNotice,
    this.incomingRequestAlert,
    this.isLoading = false,
    this.error,
  });

  TeamState copyWith({
    List<TeamBooking>? activeBookings,
    List<TeamBooking>? pastBookings,
    List<TeamRequest>? sent,
    List<TeamRequest>? received,
    List<HeroPublic>? searchResults,
    String? searchNotice,
    Map<String, dynamic>? incomingRequestAlert,
    bool clearIncomingAlert = false,
    bool? isLoading,
    String? error,
  }) {
    return TeamState(
      activeBookings: activeBookings ?? this.activeBookings,
      pastBookings: pastBookings ?? this.pastBookings,
      sent: sent ?? this.sent,
      received: received ?? this.received,
      searchResults: searchResults ?? this.searchResults,
      // Deliberately not `?? this.searchNotice`: a notice belongs to the
      // search that produced it, so the next search clears the last one.
      searchNotice: searchNotice,
      incomingRequestAlert: clearIncomingAlert
          ? null
          : (incomingRequestAlert ?? this.incomingRequestAlert),
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class TeamNotifier extends StateNotifier<TeamState> {
  TeamNotifier() : super(const TeamState());

  Future<void> loadAll() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final results = await Future.wait([
        dio.get(APIEndpoints.heroTeam),
        dio.get(APIEndpoints.teamInvitesSent),
        dio.get(APIEndpoints.teamInvitesReceived),
      ]);
      final teamData = results[0].data['data'] as Map<String, dynamic>;
      state = state.copyWith(
        activeBookings: (teamData['active'] as List<dynamic>? ?? [])
            .map((e) => TeamBooking.fromJson(e as Map<String, dynamic>))
            .toList(),
        pastBookings: (teamData['past'] as List<dynamic>? ?? [])
            .map((e) => TeamBooking.fromJson(e as Map<String, dynamic>))
            .toList(),
        sent: (results[1].data['data'] as List<dynamic>? ?? [])
            .map((e) => TeamRequest.fromJson(e as Map<String, dynamic>))
            .toList(),
        received: (results[2].data['data'] as List<dynamic>? ?? [])
            .map((e) => TeamRequest.fromJson(e as Map<String, dynamic>))
            .toList(),
        isLoading: false,
      );
    } on DioException catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
    }
  }

  Future<List<HeroPublic>> search(int bookingId, String query) async {
    final res = await dio.get(
      APIEndpoints.teamLookup,
      queryParameters: {'bookingId': bookingId, 'q': query},
    );
    final items = (res.data['data'] as List<dynamic>? ?? [])
        .map((e) => HeroPublic.fromJson(e as Map<String, dynamic>))
        .toList();
    // The envelope's message carries the reason when the list came back empty;
    // when it did not, it is the plain 'Success' and there is nothing to say.
    final notice = res.data['message'] as String?;
    state = state.copyWith(
      searchResults: items,
      searchNotice:
          items.isEmpty && notice != null && notice.isNotEmpty && notice != 'Success' ? notice : null,
    );
    return items;
  }

  void clearSearch() {
    state = state.copyWith(searchResults: const []);
  }

  Future<void> sendRequest(int bookingId, int inviteeId, {String? message}) async {
    await dio.post(
      APIEndpoints.teamInvite,
      data: {
        'bookingId': bookingId,
        'inviteeId': inviteeId,
        if (message != null && message.trim().isNotEmpty) 'message': message,
      },
    );
    await loadAll();
  }

  Future<void> approve(int invitationId) async {
    await dio.patch(APIEndpoints.approveInvite(invitationId));
    clearIncomingAlert();
    await loadAll();
  }

  Future<void> reject(int invitationId) async {
    await dio.patch(APIEndpoints.rejectInvite(invitationId));
    clearIncomingAlert();
    await loadAll();
  }

  void setIncomingAlert(Map<String, dynamic> alert) {
    state = state.copyWith(incomingRequestAlert: alert);
  }

  void clearIncomingAlert() {
    state = state.copyWith(clearIncomingAlert: true);
  }

  // Never e.message: for a dropped connection that is the HTTP client's own
  // text, server address and all (core/api_error.dart).
  String _msg(DioException e) => apiErrorMessage(e);
}

final teamProvider = StateNotifierProvider<TeamNotifier, TeamState>(
  (ref) => TeamNotifier(),
);
