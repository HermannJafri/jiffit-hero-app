class JobRoleRef {
  final int id;
  final String name;

  const JobRoleRef({required this.id, required this.name});

  factory JobRoleRef.fromJson(Map<String, dynamic> json) =>
      JobRoleRef(id: json['id'] as int, name: json['name'] as String);
}

class HeroModel {
  final int id;
  final String phone;
  final String? name;
  final String status;
  final String? language;
  final List<JobRoleRef> jobRoles;
  final String? workType;
  final String? vehicleType;

  /// From the server: whether this hero rides, so the (optional) driving
  /// licence fields are offered. Null from a server that predates it.
  final bool? drivingLicenceRequired;
  final String? earningsType;
  final int? cityId;
  final String? city;
  final int? hubId;
  final String? hubName;
  final String? hubAddress;
  final double? hubLat;
  final double? hubLng;
  final int? hubCheckinRadius;

  /// Waives the hub-radius requirement for this hero. Set by operations for
  /// heroes on pre-dawn subscription rounds, who go straight from home to the
  /// customer. The server is the authority; this only keeps the app from
  /// blocking a check-in the server would accept.
  final bool canCheckInAnywhere;
  final String? rejectionReason;
  final String? profilePhotoUrl;
  final String? referralCode;

  const HeroModel({
    required this.id,
    required this.phone,
    this.name,
    required this.status,
    this.language,
    this.jobRoles = const [],
    this.workType,
    this.vehicleType,
    this.drivingLicenceRequired,
    this.earningsType,
    this.cityId,
    this.city,
    this.hubId,
    this.hubName,
    this.hubAddress,
    this.hubLat,
    this.hubLng,
    this.hubCheckinRadius,
    this.canCheckInAnywhere = false,
    this.rejectionReason,
    this.profilePhotoUrl,
    this.referralCode,
  });

  factory HeroModel.fromJson(Map<String, dynamic> json) {
    final hubMap = json['hub'] as Map<String, dynamic>?;
    return HeroModel(
      id: json['id'] as int,
      phone: json['phone'] as String,
      name: json['name'] as String?,
      status: json['status'] as String? ?? 'INCOMPLETE',
      language: json['language'] as String?,
      jobRoles: (json['jobRoles'] as List<dynamic>? ?? [])
          .map((e) => JobRoleRef.fromJson(e as Map<String, dynamic>))
          .toList(),
      workType: json['workType'] as String?,
      vehicleType: json['vehicleType'] as String?,
      drivingLicenceRequired: json['drivingLicenceRequired'] as bool?,
      earningsType: json['earningsType'] as String?,
      cityId: json['cityId'] as int?,
      city: (json['city'] as Map<String, dynamic>?)?['name'] as String?,
      hubId: hubMap?['id'] as int?,
      hubName: hubMap?['name'] as String?,
      hubAddress: hubMap?['address'] as String?,
      hubLat: hubMap?['latitude'] != null ? double.tryParse(hubMap!['latitude'].toString()) : null,
      hubLng: hubMap?['longitude'] != null ? double.tryParse(hubMap!['longitude'].toString()) : null,
      hubCheckinRadius: hubMap?['checkinRadiusMeters'] as int?,
      canCheckInAnywhere: json['canCheckInAnywhere'] as bool? ?? false,
      rejectionReason: json['rejectionReason'] as String?,
      profilePhotoUrl: json['profilePhotoUrl'] as String?,
      referralCode: json['referralCode'] as String?,
    );
  }

  /// Whether this hero's work puts them on the road — a Bike Rider, or a
  /// bike, electric bike or company EV — so a driving licence is relevant.
  /// It is optional either way. The server decides; the same rule is kept
  /// here only for a server that does not send it yet.
  bool get needsDrivingLicence =>
      drivingLicenceRequired ??
      (workType == 'BIKE_RIDER' ||
          const {'BIKE', 'ELECTRIC_BIKE', 'COMPANY_EV'}.contains(vehicleType));

  bool get isVerified => status == 'VERIFIED';
  bool get isPendingApproval => status == 'PENDING_APPROVAL';
  bool get isIncomplete => status == 'INCOMPLETE';
  bool get isRejected => status == 'REJECTED';
}
