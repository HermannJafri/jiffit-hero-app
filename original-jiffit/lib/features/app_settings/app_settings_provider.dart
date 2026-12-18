import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api_client.dart';
import '../../core/api_endpoints.dart';
import '../auth/providers/auth_provider.dart';

// ── Typed sections ─────────────────────────────────────────────────────

class ContentSettings {
  final String termsAndConditions;
  final String privacyPolicy;
  final String aboutUs;
  const ContentSettings({
    this.termsAndConditions = '',
    this.privacyPolicy = '',
    this.aboutUs = '',
  });
  factory ContentSettings.fromJson(Map<String, dynamic> j) => ContentSettings(
    termsAndConditions: j['termsAndConditions']?.toString() ?? '',
    privacyPolicy: j['privacyPolicy']?.toString() ?? '',
    aboutUs: j['aboutUs']?.toString() ?? '',
  );
}

class TrackingNotificationSettings {
  final bool enabled;
  final String title;
  final String body;
  final String channelName;
  final int updateIntervalSeconds;

  const TrackingNotificationSettings({
    this.enabled = true,
    this.title = 'Jiffit Hero is on duty',
    this.body = 'Location sharing is active while you are checked in.',
    this.channelName = 'Duty location tracking',
    this.updateIntervalSeconds = 180,
  });

  factory TrackingNotificationSettings.fromJson(Map<String, dynamic> j) {
    final rawInterval = j['trackingUpdateIntervalSeconds'];
    final interval = rawInterval is num
        ? rawInterval.toInt()
        : int.tryParse(rawInterval?.toString() ?? '') ?? 180;
    return TrackingNotificationSettings(
      enabled: j['trackingNotificationEnabled'] is bool
          ? j['trackingNotificationEnabled'] as bool
          : j['trackingNotificationEnabled']?.toString() != 'false',
      title:
          j['trackingNotificationTitle']?.toString().trim().isNotEmpty == true
          ? j['trackingNotificationTitle'].toString().trim()
          : 'Jiffit Hero is on duty',
      body: j['trackingNotificationBody']?.toString().trim().isNotEmpty == true
          ? j['trackingNotificationBody'].toString().trim()
          : 'Location sharing is active while you are checked in.',
      channelName:
          j['trackingNotificationChannelName']?.toString().trim().isNotEmpty ==
              true
          ? j['trackingNotificationChannelName'].toString().trim()
          : 'Duty location tracking',
      updateIntervalSeconds: interval.clamp(120, 300),
    );
  }
}

class SupportSettings {
  final String sosPhone;
  final String supportPhone;
  final String supportEmail;
  final String supportWhatsapp;
  final String headphoneTitle;
  final String headphoneNumber;
  const SupportSettings({
    this.sosPhone = '',
    this.supportPhone = '',
    this.supportEmail = '',
    this.supportWhatsapp = '',
    this.headphoneTitle = 'Voice Support',
    this.headphoneNumber = '',
  });
  factory SupportSettings.fromJson(Map<String, dynamic> j) => SupportSettings(
    sosPhone: j['sosPhone']?.toString() ?? '',
    supportPhone: j['supportPhone']?.toString() ?? '',
    supportEmail: j['supportEmail']?.toString() ?? '',
    supportWhatsapp: j['supportWhatsapp']?.toString() ?? '',
    headphoneTitle: j['headphoneTitle']?.toString() ?? 'Voice Support',
    headphoneNumber: j['headphoneNumber']?.toString() ?? '',
  );
}

class ScheduleSettings {
  final String shiftStart; // HH:mm
  final String shiftEnd; // HH:mm
  final List<String> weeklyOffs; // ["SAT","SUN"]
  const ScheduleSettings({
    this.shiftStart = '09:30',
    this.shiftEnd = '18:30',
    this.weeklyOffs = const ['THU'],
  });
  factory ScheduleSettings.fromJson(Map<String, dynamic> j) => ScheduleSettings(
    shiftStart: j['shiftStart']?.toString() ?? '09:30',
    shiftEnd: j['shiftEnd']?.toString() ?? '18:30',
    weeklyOffs: ((j['weeklyOffs'] as List?) ?? const ['THU'])
        .map((e) => e.toString())
        .toList(),
  );
}

/// Booking rules the hero app has to agree with the backend about.
///
/// The arrival radius used to be a constant in this app and another in the
/// backend. Raising it on the dashboard moved only one of them, so the app
/// went on refusing at 50m and telling the hero so, while the server would
/// happily have accepted.
class BookingSettings {
  final double arrivalRadiusMeters;
  const BookingSettings({this.arrivalRadiusMeters = 50});
  factory BookingSettings.fromJson(Map<String, dynamic> j) {
    final raw = double.tryParse(j['arrivalRadiusMeters']?.toString() ?? '');
    return BookingSettings(
      arrivalRadiusMeters: raw != null && raw > 0 ? raw : 50,
    );
  }
}

class LunchSettings {
  final int durationMinutes;
  final String allowedFromTime;
  final String allowedToTime;
  const LunchSettings({
    this.durationMinutes = 30,
    this.allowedFromTime = '12:30',
    this.allowedToTime = '15:00',
  });
  factory LunchSettings.fromJson(Map<String, dynamic> j) => LunchSettings(
    durationMinutes: (j['durationMinutes'] is num)
        ? (j['durationMinutes'] as num).toInt()
        : 30,
    allowedFromTime: j['allowedFromTime']?.toString() ?? '12:30',
    allowedToTime: j['allowedToTime']?.toString() ?? '15:00',
  );
}

class IncentiveTier {
  final int orders;
  final int bonus;
  final String? label;
  const IncentiveTier({required this.orders, required this.bonus, this.label});
  factory IncentiveTier.fromJson(Map<String, dynamic> j) => IncentiveTier(
    orders: (j['orders'] as num?)?.toInt() ?? 0,
    bonus: (j['bonus'] as num?)?.toInt() ?? 0,
    label: j['label']?.toString(),
  );
}

class IncentivesSettings {
  final int windowHours;
  final List<IncentiveTier> tiers;
  const IncentivesSettings({this.windowHours = 24, this.tiers = const []});
  factory IncentivesSettings.fromJson(Map<String, dynamic> j) {
    final cycle = j['cycle'];
    if (cycle is Map<String, dynamic>) {
      return IncentivesSettings(
        windowHours: (cycle['windowHours'] as num?)?.toInt() ?? 24,
        tiers: ((cycle['tiers'] as List?) ?? const [])
            .map((t) => IncentiveTier.fromJson(t as Map<String, dynamic>))
            .toList(),
      );
    }
    return const IncentivesSettings();
  }
}

/// What a hero is paid on.
///
/// Salary is the floor and is always shown. Commission is the part that varies
/// by operator, so the dashboard decides whether it exists at all — showing a
/// hero a commission figure nobody intends to pay them is the worse of the two
/// failures, which is why this defaults to off rather than on.
class PaySettings {
  final bool commissionEnabled;
  const PaySettings({this.commissionEnabled = false});

  factory PaySettings.fromJson(Map<String, dynamic> j) =>
      PaySettings(commissionEnabled: j['commissionEnabled'] == true);
}

/// The version floor, and where to send a hero who is below it.
///
/// Defaults hold nobody back: a build floor of 0 means every build is allowed,
/// which is what should be true until a release genuinely needs otherwise.
class HeroAppSettings {
  final int minBuildNumber;
  final String storeUrl;
  final String updateMessage;

  const HeroAppSettings({
    this.minBuildNumber = 0,
    this.storeUrl = 'https://play.google.com/store/apps/details?id=com.jiffit.jiffit_hero_app',
    this.updateMessage = 'A newer version of the app is needed to keep taking jobs.',
  });

  factory HeroAppSettings.fromJson(Map<String, dynamic> j) => HeroAppSettings(
    minBuildNumber: int.tryParse('${j['minBuildNumber'] ?? 0}') ?? 0,
    storeUrl: (j['storeUrl'] as String?)?.trim().isNotEmpty == true
        ? j['storeUrl'] as String
        : const HeroAppSettings().storeUrl,
    updateMessage: (j['updateMessage'] as String?)?.trim().isNotEmpty == true
        ? j['updateMessage'] as String
        : const HeroAppSettings().updateMessage,
  );
}

class AppSettings {
  final HeroAppSettings heroApp;
  final ContentSettings content;
  final SupportSettings support;
  final ScheduleSettings schedule;
  final BookingSettings booking;
  final LunchSettings lunch;
  final IncentivesSettings incentives;
  final TrackingNotificationSettings trackingNotification;
  final PaySettings pay;
  final DateTime loadedAt;

  const AppSettings({
    this.heroApp = const HeroAppSettings(),
    this.content = const ContentSettings(),
    this.support = const SupportSettings(),
    this.schedule = const ScheduleSettings(),
    this.booking = const BookingSettings(),
    this.lunch = const LunchSettings(),
    this.incentives = const IncentivesSettings(),
    this.trackingNotification = const TrackingNotificationSettings(),
    this.pay = const PaySettings(),
    required this.loadedAt,
  });

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    final heroContent = (j['heroContent'] as Map?)?.cast<String, dynamic>();
    final legacyContent = (j['content'] as Map?)?.cast<String, dynamic>() ?? {};
    return AppSettings(
      heroApp: HeroAppSettings.fromJson(
        (j['heroApp'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      content: ContentSettings.fromJson(heroContent ?? legacyContent),
      trackingNotification: TrackingNotificationSettings.fromJson(
        heroContent ?? legacyContent,
      ),
      support: SupportSettings.fromJson(
        (j['support'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      schedule: ScheduleSettings.fromJson(
        (j['schedule'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      booking: BookingSettings.fromJson(
        (j['booking'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      lunch: LunchSettings.fromJson(
        (j['lunch'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      incentives: IncentivesSettings.fromJson(
        (j['incentives'] as Map?)?.cast<String, dynamic>() ?? {},
      ),
      pay: PaySettings.fromJson(heroContent ?? legacyContent),
      loadedAt: DateTime.now(),
    );
  }

  factory AppSettings.defaults() => AppSettings(loadedAt: DateTime.now());
}

// ── Notifier ──────────────────────────────────────────────────────────

class AppSettingsNotifier extends StateNotifier<AppSettings> {
  final Ref _ref;

  AppSettingsNotifier(this._ref) : super(AppSettings.defaults());

  static const _prefsKey = 'app_settings_cache_v1';

  /// Load cached settings first (instant UI), then refresh from network in background.
  Future<void> loadAndRefresh() async {
    await _loadFromCache();
    unawaited(refresh());
  }

  Future<void> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      state = AppSettings.fromJson(j);
    } catch (_) {
      /* ignore — fall back to defaults */
    }
  }

  Future<void> refresh() async {
    try {
      final hero = _ref.read(authProvider).hero;
      final query = <String, dynamic>{
        if (hero?.hubId != null) 'hubId': hero!.hubId,
      };
      final res = await dio.get(
        APIEndpoints.settingsPublic,
        queryParameters: query,
      );
      final data = (res.data['data'] as Map?)?.cast<String, dynamic>() ?? {};
      state = AppSettings.fromJson(data);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(data));
    } catch (_) {
      /* keep cached/default values */
    }
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettings>((ref) {
      return AppSettingsNotifier(ref);
    });

// helper to avoid importing dart:async everywhere
void unawaited(Future<void> f) => f.then((_) {}, onError: (_) {});
