import '../../../core/utils/format_time.dart';

class BookingModel {
  final int id;
  final String bookingNo;
  final int? assignedHeroId;
  final String customerName;
  final String customerPhone;
  final String? customerAltPhone;
  final String serviceAddress;
  final double? latitude;
  final double? longitude;
  final String? scheduledDate;
  final String? scheduledFromTime;
  final String? scheduledToTime;
  final double payableTotal;
  final String? paymentMethod;
  final String? customerNotes;
  final String status;
  final String paymentStatus;
  final Map<String, dynamic>? city;
  final Map<String, dynamic>? serviceCategory;
  final Map<String, dynamic>? timeSlot;
  final List<BookingItemModel> items;
  final Map<String, dynamic>? partnerHero;
  final Map<String, dynamic>? assignedHero;
  final List<BookingTeamMemberModel> teamMembers;
  final List<BookingTeamRequestModel> teamRequests;
  final String? beforePhotoUrl;
  final String? afterPhotoUrl;
  final int requiredWorkerCount;
  final int workerPlanVersion;
  final BookingReadiness readiness;
  final BookingCapabilities capabilities;
  final BookingTeamWork? teamWork;
  final bool startOtpRequired;
  final bool startOtpVerified;

  /// Who holds the start code: 'CUSTOMER', who reads it out at the door, or
  /// 'OFFICE' for a booking the office made, where the hero calls in for it.
  final String startOtpFrom;

  /// When the hero entered the customer's start code, straight from the
  /// server. The service countdown is measured from this rather than from a
  /// number ticking down in memory, so killing the app does not hand the hero
  /// a fresh full duration.
  final DateTime? startOtpVerifiedAt;
  final Map<String, dynamic>? dispatch;

  /// Which table this row came from.
  ///
  /// History mixes two things: bookings made in this system, and the
  /// subscription visits carried over from the old one. Only a booking has a
  /// detail screen behind it — a visit's id belongs to a different table, so
  /// opening it would fetch someone else's job or nothing at all.
  final String kind;

  bool get isSubscriptionVisit => kind == 'VISIT';

  /// What this row earned the hero.
  ///
  /// Not payableTotal — that is what the customer paid. For a commission hero
  /// a subscription visit pays their share of what the visit was worth, and
  /// the history list showed ₹0 against every line until the server started
  /// sending this.
  final double heroEarning;

  /// Already paid on this booking before the hero collects anything, from
  /// the server's PAID payments: an advance the customer paid, or money the
  /// office recorded. Zero for an ordinary job, where nothing is paid yet.
  final double paidSoFar;

  /// The part of [paidSoFar] that came from the customer's advance.
  final double advancePaid;

  /// The job's length as the server saved it (every line × quantity); null
  /// from an older server. Read through [serviceDurationMinutes].
  final int? bookedDurationMinutes;

  /// What is left for the hero to collect: the bill less what is already paid.
  double get amountDue {
    final due = payableTotal - paidSoFar;
    return due > 0 ? due : 0;
  }

  const BookingModel({
    required this.id,
    required this.bookingNo,
    this.assignedHeroId,
    required this.customerName,
    required this.customerPhone,
    this.customerAltPhone,
    required this.serviceAddress,
    this.latitude,
    this.longitude,
    this.scheduledDate,
    this.scheduledFromTime,
    this.scheduledToTime,
    required this.payableTotal,
    this.paymentMethod,
    this.customerNotes,
    required this.status,
    required this.paymentStatus,
    this.city,
    this.serviceCategory,
    this.timeSlot,
    this.items = const [],
    this.partnerHero,
    this.assignedHero,
    this.teamMembers = const [],
    this.teamRequests = const [],
    this.beforePhotoUrl,
    this.afterPhotoUrl,
    this.requiredWorkerCount = 1,
    this.workerPlanVersion = 1,
    this.readiness = const BookingReadiness(),
    this.capabilities = const BookingCapabilities(),
    this.teamWork,
    this.startOtpRequired = false,
    this.startOtpVerified = false,
    this.startOtpFrom = 'CUSTOMER',
    this.startOtpVerifiedAt,
    this.dispatch,
    this.kind = 'BOOKING',
    this.heroEarning = 0,
    this.paidSoFar = 0,
    this.advancePaid = 0,
    this.bookedDurationMinutes,
  });

  int get workerCount {
    return requiredWorkerCount;
  }

  /// How long the whole job takes: every line, every unit.
  ///
  /// The server's own figure first — it is the one the booking was planned
  /// and dispatched on. Without it (an older server), each line's duration ×
  /// its quantity, added up: one team does the lines one after another, so
  /// three tanks at 30 minutes are 90 minutes, not 30. This used to take the
  /// longest single line and ignore quantity, so the timer ran out an hour
  /// into a two-hour job.
  int get serviceDurationMinutes {
    final booked = bookedDurationMinutes;
    if (booked != null && booked > 0) return booked;
    var total = 0;
    for (final item in items) {
      final duration = item.durationMinutes ?? 0;
      final quantity = item.quantity > 0 ? item.quantity : 1;
      total += duration * quantity;
    }
    return total > 0 ? total : 120;
  }

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    return BookingModel(
      id: json['id'] as int,
      bookingNo: json['bookingNo'] as String,
      assignedHeroId: json['assignedHeroId'] as int?,
      customerName: json['customerName'] as String,
      customerPhone: json['customerPhone'] as String,
      customerAltPhone: json['customerAltPhone'] as String?,
      serviceAddress: json['serviceAddress'] as String,
      latitude: json['latitude'] != null
          ? double.tryParse(json['latitude'].toString())
          : null,
      longitude: json['longitude'] != null
          ? double.tryParse(json['longitude'].toString())
          : null,
      scheduledDate: json['scheduledDate'] as String?,
      scheduledFromTime: json['scheduledFromTime'] as String?,
      scheduledToTime: json['scheduledToTime'] as String?,
      payableTotal: double.tryParse(json['payableTotal'].toString()) ?? 0,
      paymentMethod: json['paymentMethod'] as String?,
      customerNotes: json['customerNotes'] as String?,
      status: json['status'] as String,
      paymentStatus: json['paymentStatus'] as String,
      city: json['city'] as Map<String, dynamic>?,
      serviceCategory: json['serviceCategory'] as Map<String, dynamic>?,
      timeSlot: json['timeSlot'] as Map<String, dynamic>?,
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => BookingItemModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      partnerHero: json['partnerHero'] as Map<String, dynamic>?,
      assignedHero: json['assignedHero'] as Map<String, dynamic>?,
      teamMembers: (json['teamMembers'] as List<dynamic>? ?? [])
          .map(
            (e) => BookingTeamMemberModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      teamRequests: (json['teamRequests'] as List<dynamic>? ?? [])
          .map(
            (e) => BookingTeamRequestModel.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      beforePhotoUrl: json['beforePhotoUrl'] as String?,
      afterPhotoUrl: json['afterPhotoUrl'] as String?,
      requiredWorkerCount: (json['requiredWorkerCount'] as num?)?.toInt() ?? 1,
      workerPlanVersion: (json['workerPlanVersion'] as num?)?.toInt() ?? 1,
      readiness: BookingReadiness.fromJson(json['readiness'] as Map<String, dynamic>? ?? const {}),
      capabilities: BookingCapabilities.fromJson(json['capabilities'] as Map<String, dynamic>? ?? const {}),
      teamWork: json['teamWork'] is Map ? BookingTeamWork.fromJson((json['teamWork'] as Map).cast<String, dynamic>()) : null,
      startOtpRequired: json['startOtpRequired'] as bool? ?? false,
      startOtpVerified: json['startOtpVerified'] as bool? ?? false,
      // Older servers send nothing here; the customer flow is the safe default.
      startOtpFrom: json['startOtpFrom'] as String? ?? 'CUSTOMER',
      startOtpVerifiedAt: DateTime.tryParse(
        json['startOtpVerifiedAt']?.toString() ?? '',
      ),
      dispatch: json['dispatch'] as Map<String, dynamic>?,
      kind: json['kind'] as String? ?? 'BOOKING',
      heroEarning: double.tryParse(json['heroEarning']?.toString() ?? '') ?? 0,
      // The server sends only PAID payments here; older servers send none.
      paidSoFar: _sumPayments(json['payments'], (_) => true),
      advancePaid: _sumPayments(json['payments'], (p) => p['provider'] == 'ADVANCE'),
      bookedDurationMinutes: (json['serviceDurationMinutes'] as num?)?.toInt(),
    );
  }

  static double _sumPayments(dynamic raw, bool Function(Map<String, dynamic>) include) {
    if (raw is! List) return 0;
    var total = 0.0;
    for (final entry in raw) {
      if (entry is! Map<String, dynamic> || !include(entry)) continue;
      total += double.tryParse(entry['amount']?.toString() ?? '') ?? 0;
    }
    return (total * 100).roundToDouble() / 100;
  }

  String get cityName => city?['name'] as String? ?? '—';
  String get categoryName => serviceCategory?['name'] as String? ?? '—';

  /// The work this booking is actually for, in the customer's own line items.
  ///
  /// The screens used to show the category instead, which is a shelf and not a
  /// job: "AC Servicing" was put in front of a hero whose booking was a
  /// Window AC Uninstallation, and — where a booking sat under a category that
  /// did not match its service — in front of one going out to clean a water
  /// tank. A hero reading the card could not tell what they were going to do.
  ///
  /// Falls back to the category only when a booking carries no items at all.
  String get serviceLabel {
    final names = <String>{
      for (final item in items)
        if (item.displayName.trim().isNotEmpty) item.displayName.trim(),
    };
    return names.isEmpty ? categoryName : names.join(', ');
  }

  bool get hasValidCoordinates {
    final lat = latitude;
    final lng = longitude;
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) {
      return false;
    }
    return lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180 &&
        !(lat.abs() < 0.000001 && lng.abs() < 0.000001);
  }

  String get timeSlotLabel {
    if (timeSlot != null) {
      return '${formatTime12h(timeSlot!['fromTime']?.toString())}–${formatTime12h(timeSlot!['toTime']?.toString())}';
    }
    if (scheduledFromTime != null && scheduledToTime != null) {
      return '${formatTime12h(scheduledFromTime)}–${formatTime12h(scheduledToTime)}';
    }
    return '—';
  }
}

class BookingReadiness {
  /// What the job was priced and planned for. The number the screens show.
  final int requiredWorkers;

  /// The fewest who may begin: one on a solo job, two on any other, however
  /// many the job asks for. The server decides it, not the app.
  final int minimumWorkers;

  final int activeParticipantCount;
  final int pendingInviteCount;
  final int openSlots;

  /// The full crew is here.
  final bool teamReady;

  /// Enough are here to set off. What actually gates the buttons.
  final bool canStartWork;

  const BookingReadiness({
    this.requiredWorkers = 1,
    this.minimumWorkers = 1,
    this.activeParticipantCount = 0,
    this.pendingInviteCount = 0,
    this.openSlots = 0,
    this.teamReady = true,
    this.canStartWork = true,
  });

  /// How many more are needed before the job can begin. Zero once it can.
  int get stillNeeded =>
      (minimumWorkers - activeParticipantCount) < 0 ? 0 : minimumWorkers - activeParticipantCount;

  factory BookingReadiness.fromJson(Map<String, dynamic> json) {
    final required = (json['requiredWorkers'] as num?)?.toInt() ?? 1;
    return BookingReadiness(
      requiredWorkers: required,
      // A server that has not shipped the field yet: two on a team job, one on
      // a solo one — the same rule, worked out here rather than assumed ready.
      minimumWorkers: (json['minimumWorkers'] as num?)?.toInt() ?? (required > 1 ? 2 : 1),
      activeParticipantCount: (json['activeParticipantCount'] as num?)?.toInt() ?? 0,
      pendingInviteCount: (json['pendingInviteCount'] as num?)?.toInt() ?? 0,
      openSlots: (json['openSlots'] as num?)?.toInt() ?? 0,
      teamReady: json['teamReady'] as bool? ?? true,
      canStartWork: json['canStartWork'] as bool? ?? json['teamReady'] as bool? ?? true,
    );
  }
}

class BookingCapabilities {
  final String participantRole;
  final bool isPrimaryHero;
  final bool canInviteTeam;
  final bool canChangeGlobalStatus;
  final bool canNavigate;
  final bool canUploadBeforePhoto;
  final bool canUploadAfterPhoto;
  final bool canCollectPayment;
  final bool canCompleteBooking;
  final bool canViewCustomerContact;
  final bool canMarkOnTheWay;
  final String? onTheWayAvailableAt;
  final int? currentETASeconds;
  final String? expectedArrivalAt;
  final bool lateRisk;

  /// This hero is their day-team lead's partner and the lead's phone has
  /// gone silent: they may move the job on for the lead (never accept or
  /// decline it).
  final bool actingForLead;

  const BookingCapabilities({
    this.participantRole = 'HELPER',
    this.isPrimaryHero = false,
    this.canInviteTeam = false,
    this.canChangeGlobalStatus = false,
    this.canNavigate = false,
    this.canUploadBeforePhoto = false,
    this.canUploadAfterPhoto = false,
    this.canCollectPayment = false,
    this.canCompleteBooking = false,
    this.canViewCustomerContact = false,
    this.canMarkOnTheWay = false,
    this.onTheWayAvailableAt,
    this.currentETASeconds,
    this.expectedArrivalAt,
    this.lateRisk = false,
    this.actingForLead = false,
  });

  factory BookingCapabilities.fromJson(Map<String, dynamic> json) => BookingCapabilities(
        participantRole: json['participantRole'] as String? ?? 'HELPER',
        isPrimaryHero: json['isPrimaryHero'] as bool? ?? false,
        canInviteTeam: json['canInviteTeam'] as bool? ?? false,
        canChangeGlobalStatus: json['canChangeGlobalStatus'] as bool? ?? false,
        canNavigate: json['canNavigate'] as bool? ?? false,
        canUploadBeforePhoto: json['canUploadBeforePhoto'] as bool? ?? false,
        canUploadAfterPhoto: json['canUploadAfterPhoto'] as bool? ?? false,
        canCollectPayment: json['canCollectPayment'] as bool? ?? false,
        canCompleteBooking: json['canCompleteBooking'] as bool? ?? false,
        canViewCustomerContact: json['canViewCustomerContact'] as bool? ?? false,
        canMarkOnTheWay: json['canMarkOnTheWay'] as bool? ?? false,
        onTheWayAvailableAt: json['onTheWayAvailableAt']?.toString(),
        currentETASeconds: (json['currentETASeconds'] as num?)?.toInt(),
        expectedArrivalAt: json['expectedArrivalAt']?.toString(),
        lateRisk: json['lateRisk'] as bool? ?? false,
        actingForLead: json['actingForLead'] as bool? ?? false,
      );
}

/// One day team on a job: the booking's own, or one invited onto it.
class BookingTeamUnit {
  final int leadHeroId;
  final String? leadName;
  final List<String?> heroNames;
  final bool isBookingLead;
  final bool arrived;
  final DateTime? expectedArrivalAt;

  const BookingTeamUnit({
    required this.leadHeroId,
    this.leadName,
    this.heroNames = const [],
    this.isBookingLead = false,
    this.arrived = false,
    this.expectedArrivalAt,
  });

  factory BookingTeamUnit.fromJson(Map<String, dynamic> json) => BookingTeamUnit(
        leadHeroId: (json['leadHeroId'] as num).toInt(),
        leadName: json['leadName'] as String?,
        heroNames: (json['heroNames'] as List? ?? const []).map((name) => name as String?).toList(),
        isBookingLead: json['isBookingLead'] as bool? ?? false,
        arrived: json['arrived'] as bool? ?? false,
        expectedArrivalAt: DateTime.tryParse(json['expectedArrivalAt']?.toString() ?? '')?.toLocal(),
      );
}

/// The teams on a day-team job (null for a job worked the old way): how many
/// it takes, who has arrived, and when the lead may start without a team
/// still on its way.
class BookingTeamWork {
  final int requiredTeams;
  final List<BookingTeamUnit> teams;
  final int teamsMissing;
  final bool waitingForTeams;

  /// Only sent to the booking's lead.
  final DateTime? startAnywayAt;
  final bool canMarkTeamArrived;

  const BookingTeamWork({
    this.requiredTeams = 1,
    this.teams = const [],
    this.teamsMissing = 0,
    this.waitingForTeams = false,
    this.startAnywayAt,
    this.canMarkTeamArrived = false,
  });

  factory BookingTeamWork.fromJson(Map<String, dynamic> json) => BookingTeamWork(
        requiredTeams: (json['requiredTeams'] as num?)?.toInt() ?? 1,
        teams: (json['teams'] as List? ?? const [])
            .whereType<Map>()
            .map((row) => BookingTeamUnit.fromJson(row.cast<String, dynamic>()))
            .toList(),
        teamsMissing: (json['teamsMissing'] as num?)?.toInt() ?? 0,
        waitingForTeams: json['waitingForTeams'] as bool? ?? false,
        startAnywayAt: DateTime.tryParse(json['startAnywayAt']?.toString() ?? '')?.toLocal(),
        canMarkTeamArrived: json['canMarkTeamArrived'] as bool? ?? false,
      );

  /// The lead may start now without the team(s) still on the way.
  bool get mayStartAnyway {
    final at = startAnywayAt;
    return waitingForTeams && at != null && !DateTime.now().isBefore(at);
  }
}

class BookingTeamMemberModel {
  final int id;
  final String status;
  final String joinedAt;
  final Map<String, dynamic> hero;

  const BookingTeamMemberModel({
    required this.id,
    required this.status,
    required this.joinedAt,
    required this.hero,
  });

  factory BookingTeamMemberModel.fromJson(Map<String, dynamic> json) {
    return BookingTeamMemberModel(
      id: json['id'] as int,
      status: json['status'] as String? ?? 'ACTIVE',
      joinedAt: json['joinedAt'] as String? ?? '',
      hero: json['hero'] as Map<String, dynamic>? ?? const {},
    );
  }
}

class BookingTeamRequestModel {
  final int id;
  final String status;
  final String createdAt;
  final String expiresAt;
  final int? inviteeHeroId;
  final Map<String, dynamic>? inviteeHero;

  const BookingTeamRequestModel({
    required this.id,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.inviteeHeroId,
    this.inviteeHero,
  });

  factory BookingTeamRequestModel.fromJson(Map<String, dynamic> json) {
    return BookingTeamRequestModel(
      id: json['id'] as int,
      status: json['status'] as String? ?? 'PENDING',
      createdAt: json['createdAt'] as String? ?? '',
      expiresAt: json['expiresAt'] as String? ?? '',
      inviteeHeroId: json['inviteeHeroId'] as int?,
      inviteeHero: json['inviteeHero'] as Map<String, dynamic>?,
    );
  }
}

class BookingItemModel {
  final int id;
  final String name;
  final int quantity;
  final double unitPrice;
  final double totalAmount;
  final int? workerCount;
  final int? durationMinutes;

  /// The catalogue service this line draws on, where it still points at one.
  /// Read only when the line carries no name of its own — see [displayName].
  final String? serviceName;

  const BookingItemModel({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unitPrice,
    required this.totalAmount,
    this.workerCount,
    this.durationMinutes,
    this.serviceName,
  });

  /// What was ordered, in the same words the office sees.
  ///
  /// The line's own name first, the service it draws on second — the order
  /// the dashboard settled on (features/bookings/components/booking-list.tsx)
  /// and for its reason: a package purchase records the pack's name on the
  /// line, so reading the service first turned every size of every pack into
  /// the same word. This read them the other way round, so a hero and the
  /// office looking at one booking could see two different names for it.
  String get displayName {
    final own = name.trim();
    if (own.isNotEmpty) return own;
    return serviceName?.trim() ?? '';
  }

  factory BookingItemModel.fromJson(Map<String, dynamic> json) {
    final service = json['service'] as Map<String, dynamic>?;
    return BookingItemModel(
      // A history row carries the name of the work and nothing else — a
      // subscription visit has no booking item behind it to have an id. This
      // was `json['id'] as int`, which threw on the first such row and took
      // the whole history list down with it, leaving Completed and Cancelled
      // showing zero for a hero with thousands of finished rounds.
      id: json['id'] as int? ?? 0,
      name: json['name'] as String,
      quantity: json['quantity'] as int? ?? 1,
      unitPrice: double.tryParse(json['unitPrice'].toString()) ?? 0,
      totalAmount: double.tryParse(json['totalAmount'].toString()) ?? 0,
      workerCount: service?['workerCount'] as int?,
      durationMinutes: service?['duration'] as int?,
      serviceName: service?['name'] as String?,
    );
  }
}
