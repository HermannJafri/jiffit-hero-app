import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/api_error.dart';

class EarningsData {
  final int year;
  final int month;
  final int totalEarnings;
  final int ordersCompleted;
  final int salary;
  final int monthlySalary;
  final double perDaySalary;
  final double salaryEarned;

  /// Days worked on the weekly off (a half day is 0.5) and the day extra
  /// each one pays. Already inside [salary].
  final double weekOffWorkedDays;
  final int weekOffPay;
  final double attendanceAdjustment;
  final double paidDays;
  final int fullDays;
  final int halfDays;
  final int absentDays;
  final double lopDays;
  final int incentives;
  final List<IncentiveDetail> incentiveDetails;
  final List<Penalty> penalties;
  final bool isCommissionHero;
  final double? commissionPercentage;
  final int commissionCount;
  final int salaryBaseDays;

  /// Days of the month counted so far, today included, out of [salaryBaseDays].
  final int elapsedSalaryDays;

  /// False for a salaried hero with no monthly salary entered by HR.
  final bool salaryAssigned;
  final int penaltiesTotal;

  /// Allowances and deductions HR keeps under Payroll, as a payslip nets them.
  final List<PayrollComponentItem> payrollComponents;
  final int allowancesTotal;
  final int deductionsTotal;

  /// What a commission hero's work was worth before their share.
  final int commissionBase;
  final int subscriptionVisits;

  const EarningsData({
    required this.year,
    required this.month,
    required this.totalEarnings,
    required this.ordersCompleted,
    required this.salary,
    required this.monthlySalary,
    required this.perDaySalary,
    required this.salaryEarned,
    this.weekOffWorkedDays = 0,
    this.weekOffPay = 0,
    required this.attendanceAdjustment,
    required this.paidDays,
    required this.fullDays,
    required this.halfDays,
    required this.absentDays,
    required this.lopDays,
    required this.incentives,
    this.incentiveDetails = const [],
    required this.penalties,
    this.isCommissionHero = false,
    this.commissionPercentage,
    this.commissionCount = 0,
    this.salaryBaseDays = 30,
    this.elapsedSalaryDays = 0,
    this.salaryAssigned = true,
    this.penaltiesTotal = 0,
    this.payrollComponents = const [],
    this.allowancesTotal = 0,
    this.deductionsTotal = 0,
    this.commissionBase = 0,
    this.subscriptionVisits = 0,
  });

  factory EarningsData.fromJson(Map<String, dynamic> j) => EarningsData(
    year: j['year'] as int,
    month: j['month'] as int,
    totalEarnings: j['totalEarnings'] as int,
    ordersCompleted: j['ordersCompleted'] as int,
    salary: j['salary'] as int,
    monthlySalary:
        (j['monthlySalary'] as num?)?.toInt() ??
        (j['salary'] as num?)?.toInt() ??
        0,
    perDaySalary: (j['perDaySalary'] as num?)?.toDouble() ?? 0,
    salaryEarned: (j['salaryEarned'] as num?)?.toDouble() ?? (j['salary'] as num?)?.toDouble() ?? 0,
    weekOffWorkedDays: (j['weekOffWorkedDays'] as num?)?.toDouble() ?? 0,
    weekOffPay: (j['weekOffPay'] as num?)?.round() ?? 0,
    attendanceAdjustment: (j['attendanceAdjustment'] as num?)?.toDouble() ?? 0,
    paidDays: (j['paidDays'] as num?)?.toDouble() ?? 0,
    fullDays: (j['fullDays'] as num?)?.toInt() ?? 0,
    halfDays: (j['halfDays'] as num?)?.toInt() ?? 0,
    absentDays: (j['absentDays'] as num?)?.toInt() ?? 0,
    lopDays: (j['lopDays'] as num?)?.toDouble() ?? 0,
    incentives: j['incentives'] as int,
    incentiveDetails: ((j['incentiveDetails'] as List?) ?? const [])
        .map((e) => IncentiveDetail.fromJson(e as Map<String, dynamic>))
        .toList(),
    penalties: ((j['penalties'] as List?) ?? const [])
        .map((e) => Penalty.fromJson(e as Map<String, dynamic>))
        .toList(),
    isCommissionHero: j['isCommissionHero'] as bool? ?? false,
    commissionPercentage: (j['commissionPercentage'] as num?)?.toDouble(),
    commissionCount: (j['commissionCount'] as num?)?.toInt() ?? 0,
    salaryBaseDays: (j['salaryBaseDays'] as num?)?.toInt() ?? 30,
    elapsedSalaryDays: (j['elapsedSalaryDays'] as num?)?.toInt() ?? 0,
    // A server that does not say: no monthly salary on a salaried hero is
    // exactly the case the flag exists for.
    salaryAssigned: j['salaryAssigned'] as bool? ??
        ((j['isCommissionHero'] as bool? ?? false) ||
            ((j['monthlySalary'] as num?) ?? 0) > 0),
    penaltiesTotal: (j['penaltiesTotal'] as num?)?.round() ??
        ((j['penalties'] as List?) ?? const []).fold<int>(
          0,
          (sum, p) => sum + (((p as Map)['amount'] as num?)?.round() ?? 0),
        ),
    payrollComponents: ((j['payrollComponents'] as List?) ?? const [])
        .map((e) => PayrollComponentItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    allowancesTotal: (j['allowancesTotal'] as num?)?.round() ?? 0,
    deductionsTotal: (j['deductionsTotal'] as num?)?.round() ?? 0,
    commissionBase: (j['commissionBase'] as num?)?.round() ?? 0,
    subscriptionVisits: (j['subscriptionVisits'] as num?)?.toInt() ?? 0,
  );
}

/// An allowance or deduction HR set up for the hero under Payroll.
class PayrollComponentItem {
  final int id;
  final String name;
  final String type; // ALLOWANCE | DEDUCTION
  final int amount;

  const PayrollComponentItem({
    required this.id,
    required this.name,
    required this.type,
    required this.amount,
  });

  bool get isAllowance => type == 'ALLOWANCE';

  factory PayrollComponentItem.fromJson(Map<String, dynamic> j) => PayrollComponentItem(
    id: (j['id'] as num).toInt(),
    name: j['name'] as String? ?? '',
    type: j['type'] as String? ?? 'ALLOWANCE',
    amount: (j['amount'] as num?)?.round() ?? 0,
  );
}

class Penalty {
  final int id;
  final String reason;
  final int amount;
  final String date;
  const Penalty({
    required this.id,
    required this.reason,
    required this.amount,
    required this.date,
  });
  factory Penalty.fromJson(Map<String, dynamic> j) => Penalty(
    id: j['id'] as int,
    reason: j['reason'] as String,
    amount: j['amount'] as int,
    date: j['date'] as String,
  );
}

class IncentiveDetail {
  final int id;
  final String reason; // human-readable from description field
  final int amount;
  final String type; // INCENTIVE_BONUS | REFERRAL_BONUS | BOOKING_EARNING | ADJUSTMENT
  final String date;
  const IncentiveDetail({
    required this.id,
    required this.reason,
    required this.amount,
    required this.type,
    required this.date,
  });
  factory IncentiveDetail.fromJson(Map<String, dynamic> j) => IncentiveDetail(
    id: j['id'] as int,
    reason: j['reason'] as String,
    amount: j['amount'] as int,
    type: j['type'] as String? ?? 'INCENTIVE_BONUS',
    date: j['date'] as String,
  );
}

class AttendanceDay {
  final int day;
  final String date;
  final String status; // PRESENT | ABSENT | UPCOMING
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final int workedMinutes;
  final int scheduledMinutes;
  final double payableDay;

  /// Never punched out: a half day at most, and no punch-out time.
  final bool punchOutMissed;
  const AttendanceDay({
    required this.day,
    required this.date,
    required this.status,
    this.checkedInAt,
    this.checkedOutAt,
    this.workedMinutes = 0,
    this.scheduledMinutes = 0,
    this.payableDay = 0,
    this.punchOutMissed = false,
  });
  factory AttendanceDay.fromJson(Map<String, dynamic> j) => AttendanceDay(
    day: j['day'] as int,
    date: j['date'] as String,
    status: j['status'] as String,
    checkedInAt: j['checkedInAt'] != null
        ? DateTime.parse(j['checkedInAt'] as String).toLocal()
        : null,
    checkedOutAt: j['checkedOutAt'] != null
        ? DateTime.parse(j['checkedOutAt'] as String).toLocal()
        : null,
    workedMinutes: (j['workedMinutes'] as num?)?.toInt() ?? 0,
    scheduledMinutes: (j['scheduledMinutes'] as num?)?.toInt() ?? 0,
    payableDay: (j['payableDay'] as num?)?.toDouble() ?? 0,
    punchOutMissed: j['punchOutMissed'] == true,
  );
}

class AttendanceMonth {
  final int year;
  final int month;
  final int daysInMonth;
  final int presentCount;
  final int halfDayCount;
  final double paidDays;
  final int workingDaysSoFar;
  final List<AttendanceDay> days;
  const AttendanceMonth({
    required this.year,
    required this.month,
    required this.daysInMonth,
    required this.presentCount,
    required this.halfDayCount,
    required this.paidDays,
    required this.workingDaysSoFar,
    required this.days,
  });
  factory AttendanceMonth.fromJson(Map<String, dynamic> j) => AttendanceMonth(
    year: j['year'] as int,
    month: j['month'] as int,
    daysInMonth: j['daysInMonth'] as int,
    presentCount: j['presentCount'] as int,
    halfDayCount: (j['halfDayCount'] as num?)?.toInt() ?? 0,
    paidDays: (j['paidDays'] as num?)?.toDouble() ?? (j['presentCount'] as num?)?.toDouble() ?? 0,
    workingDaysSoFar: j['workingDaysSoFar'] as int,
    days: (j['days'] as List)
        .map((e) => AttendanceDay.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class CalendarHoliday {
  final String date; // ISO date string
  final String name;
  final String type;
  const CalendarHoliday({
    required this.date,
    required this.name,
    required this.type,
  });
  factory CalendarHoliday.fromJson(Map<String, dynamic> j) => CalendarHoliday(
    date: j['date'] as String,
    name: j['name'] as String,
    type: j['type'] as String,
  );
}

class PerformanceCategory {
  final String key;
  final String label;
  final int score;
  final String valueText;
  final int good;
  final int bad;
  final String description;

  const PerformanceCategory({
    required this.key,
    required this.label,
    required this.score,
    required this.valueText,
    required this.good,
    required this.bad,
    required this.description,
  });

  factory PerformanceCategory.fromJson(Map<String, dynamic> j) =>
      PerformanceCategory(
        key: j['key'] as String? ?? '',
        label: j['label'] as String? ?? '',
        score: (j['score'] as num?)?.toInt() ?? 0,
        valueText: j['valueText'] as String? ?? '',
        good: (j['good'] as num?)?.toInt() ?? 0,
        bad: (j['bad'] as num?)?.toInt() ?? 0,
        description: j['description'] as String? ?? '',
      );
}

class PerformanceIssue {
  final String type;
  final String label;
  final int? bookingId;
  final String? bookingNo;
  final int? minutes;
  final int? amount;
  final String occurredAt;
  final String description;

  const PerformanceIssue({
    required this.type,
    required this.label,
    this.bookingId,
    this.bookingNo,
    this.minutes,
    this.amount,
    required this.occurredAt,
    required this.description,
  });

  factory PerformanceIssue.fromJson(Map<String, dynamic> j) =>
      PerformanceIssue(
        type: j['type'] as String? ?? '',
        label: j['label'] as String? ?? '',
        bookingId: (j['bookingId'] as num?)?.toInt(),
        bookingNo: j['bookingNo'] as String?,
        minutes: (j['minutes'] as num?)?.toInt(),
        amount: (j['amount'] as num?)?.toInt(),
        occurredAt: j['occurredAt'] as String? ?? '',
        description: j['description'] as String? ?? '',
      );
}

class HeroPerformanceData {
  final int overallScore;
  final String grade;
  final int assignedCount;
  final int acceptedCount;
  final int rejectedCount;
  final int noResponseCount;
  final int completedCount;
  final double acceptanceRate;
  final int lateArrivalCount;
  final int avgArrivalDelayMinutes;
  final int overtimeCount;
  final int avgOvertimeMinutes;
  final double paidDays;
  final int elapsedDays;
  final int fullDays;
  final int halfDays;
  final int absentDays;
  final double lopDays;
  final int penaltiesTotal;
  final int incentivesTotal;
  final List<PerformanceCategory> categories;
  final List<PerformanceIssue> recentIssues;

  const HeroPerformanceData({
    required this.overallScore,
    required this.grade,
    required this.assignedCount,
    required this.acceptedCount,
    required this.rejectedCount,
    required this.noResponseCount,
    required this.completedCount,
    required this.acceptanceRate,
    required this.lateArrivalCount,
    required this.avgArrivalDelayMinutes,
    required this.overtimeCount,
    required this.avgOvertimeMinutes,
    required this.paidDays,
    required this.elapsedDays,
    required this.fullDays,
    required this.halfDays,
    required this.absentDays,
    required this.lopDays,
    required this.penaltiesTotal,
    required this.incentivesTotal,
    this.categories = const [],
    this.recentIssues = const [],
  });

  factory HeroPerformanceData.fromJson(Map<String, dynamic> j) {
    final booking = (j['booking'] as Map?)?.cast<String, dynamic>() ?? {};
    final timing = (j['timing'] as Map?)?.cast<String, dynamic>() ?? {};
    final attendance = (j['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final money = (j['money'] as Map?)?.cast<String, dynamic>() ?? {};
    return HeroPerformanceData(
      overallScore: (j['overallScore'] as num?)?.toInt() ?? 0,
      grade: j['grade'] as String? ?? '',
      assignedCount: (booking['assignedCount'] as num?)?.toInt() ?? 0,
      acceptedCount: (booking['acceptedCount'] as num?)?.toInt() ?? 0,
      rejectedCount: (booking['rejectedCount'] as num?)?.toInt() ?? 0,
      noResponseCount: (booking['noResponseCount'] as num?)?.toInt() ?? 0,
      completedCount: (booking['completedCount'] as num?)?.toInt() ?? 0,
      acceptanceRate: (booking['acceptanceRate'] as num?)?.toDouble() ?? 0,
      lateArrivalCount: (timing['lateArrivalCount'] as num?)?.toInt() ?? 0,
      avgArrivalDelayMinutes:
          (timing['avgArrivalDelayMinutes'] as num?)?.toInt() ?? 0,
      overtimeCount: (timing['overtimeCount'] as num?)?.toInt() ?? 0,
      avgOvertimeMinutes: (timing['avgOvertimeMinutes'] as num?)?.toInt() ?? 0,
      paidDays: (attendance['paidDays'] as num?)?.toDouble() ?? 0,
      elapsedDays: (attendance['elapsedDays'] as num?)?.toInt() ?? 0,
      fullDays: (attendance['fullDays'] as num?)?.toInt() ?? 0,
      halfDays: (attendance['halfDays'] as num?)?.toInt() ?? 0,
      absentDays: (attendance['absentDays'] as num?)?.toInt() ?? 0,
      lopDays: (attendance['lopDays'] as num?)?.toDouble() ?? 0,
      penaltiesTotal: (money['penaltiesTotal'] as num?)?.round() ?? 0,
      incentivesTotal: (money['incentivesTotal'] as num?)?.round() ?? 0,
      categories: ((j['categories'] as List?) ?? const [])
          .map((e) => PerformanceCategory.fromJson(e as Map<String, dynamic>))
          .toList(),
      recentIssues: ((j['recentIssues'] as List?) ?? const [])
          .map((e) => PerformanceIssue.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class EarningsState {
  final int year;
  final int month;
  final EarningsData? earnings;
  final AttendanceMonth? attendance;
  final List<CalendarHoliday> holidays;
  final HeroPerformanceData? performance;
  final bool isLoading;
  final String? error;
  const EarningsState({
    required this.year,
    required this.month,
    this.earnings,
    this.attendance,
    this.holidays = const [],
    this.performance,
    this.isLoading = false,
    this.error,
  });

  EarningsState copyWith({
    int? year,
    int? month,
    EarningsData? earnings,
    AttendanceMonth? attendance,
    List<CalendarHoliday>? holidays,
    HeroPerformanceData? performance,
    bool? isLoading,
    String? error,
  }) => EarningsState(
    year: year ?? this.year,
    month: month ?? this.month,
    earnings: earnings ?? this.earnings,
    attendance: attendance ?? this.attendance,
    holidays: holidays ?? this.holidays,
    performance: performance ?? this.performance,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );
}

class EarningsNotifier extends StateNotifier<EarningsState> {
  EarningsNotifier()
    : super(
        EarningsState(year: DateTime.now().year, month: DateTime.now().month),
      );

  Future<void> load() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final params = {'year': state.year, 'month': state.month};
      final results = await Future.wait([
        dio.get(APIEndpoints.heroEarnings, queryParameters: params),
        dio.get(APIEndpoints.attendanceMonth, queryParameters: params),
        dio.get(
          APIEndpoints.holidaysHero,
          queryParameters: {'year': state.year},
        ),
        dio.get(APIEndpoints.heroPerformanceMe, queryParameters: params),
      ]);
      final holidays = ((results[2].data['data'] as List?) ?? const [])
          .map((e) => CalendarHoliday.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(
        earnings: EarningsData.fromJson(
          results[0].data['data'] as Map<String, dynamic>,
        ),
        attendance: AttendanceMonth.fromJson(
          results[1].data['data'] as Map<String, dynamic>,
        ),
        holidays: holidays,
        performance: results[3].data['data'] == null
            ? null
            : HeroPerformanceData.fromJson(
                results[3].data['data'] as Map<String, dynamic>,
              ),
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: apiErrorMessage(e));
    }
  }

  void shiftMonth(int delta) {
    var m = state.month + delta;
    var y = state.year;
    if (m < 1) {
      m = 12;
      y -= 1;
    }
    if (m > 12) {
      m = 1;
      y += 1;
    }
    state = state.copyWith(year: y, month: m, earnings: null, attendance: null);
    load();
  }
}

final earningsProvider = StateNotifierProvider<EarningsNotifier, EarningsState>(
  (ref) {
    return EarningsNotifier();
  },
);
