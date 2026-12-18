import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart' show dio;
import '../../../core/api_endpoints.dart';

class Referral {
  final int id;
  final String? name;
  final String phone;
  final String status;
  final bool isSuccessful;
  final DateTime joinedAt;

  const Referral({
    required this.id,
    this.name,
    required this.phone,
    required this.status,
    required this.isSuccessful,
    required this.joinedAt,
  });

  factory Referral.fromJson(Map<String, dynamic> j) => Referral(
        id: j['id'] as int,
        name: j['name'] as String?,
        phone: j['phone'] as String,
        status: j['status'] as String,
        isSuccessful: j['isSuccessful'] as bool? ?? false,
        joinedAt: DateTime.parse(j['joinedAt'] as String),
      );
}

class ReferralStats {
  final String? referralCode;
  final int total;
  final int successful;
  final double earned;
  final double bonusPerReferral;
  final List<Referral> referrals;

  const ReferralStats({
    this.referralCode,
    this.total = 0,
    this.successful = 0,
    this.earned = 0,
    this.bonusPerReferral = 200,
    this.referrals = const [],
  });

  factory ReferralStats.fromJson(Map<String, dynamic> j) => ReferralStats(
        referralCode: j['referralCode'] as String?,
        total: (j['total'] as num?)?.toInt() ?? 0,
        successful: (j['successful'] as num?)?.toInt() ?? 0,
        earned: double.tryParse(j['earned']?.toString() ?? '0') ?? 0,
        bonusPerReferral: double.tryParse(j['bonusPerReferral']?.toString() ?? '200') ?? 200,
        referrals: ((j['referrals'] as List?) ?? [])
            .map((e) => Referral.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

final referralStatsProvider = FutureProvider<ReferralStats>((ref) async {
  try {
    final res = await dio.get(APIEndpoints.referrals);
    return ReferralStats.fromJson(res.data['data'] as Map<String, dynamic>);
  } catch (_) {
    return const ReferralStats();
  }
});
