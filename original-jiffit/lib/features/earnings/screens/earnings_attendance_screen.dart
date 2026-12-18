import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../providers/earnings_provider.dart';
import '../widgets/earnings_overview.dart';
import '../widgets/earnings_sheets.dart';
import '../../../core/app_language.dart';

const _kHolidayYellow = Color(0xFFFFC107);

class EarningsAttendanceScreen extends ConsumerStatefulWidget {
  const EarningsAttendanceScreen({super.key});

  @override
  ConsumerState<EarningsAttendanceScreen> createState() =>
      _EarningsAttendanceScreenState();
}

class _EarningsAttendanceScreenState
    extends ConsumerState<EarningsAttendanceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(earningsProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(earningsProvider);
    final now = DateTime.now();
    final isCurrentMonth = state.year == now.year && state.month == now.month;
    final earnings = state.earnings;

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        title: Text(context.l10n.text('Earnings & Attendance'),
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: false,
      ),
      body: state.isLoading && state.earnings == null
          ? Center(child: CircularProgressIndicator(color: context.jf.brand))
          : RefreshIndicator(
              color: context.jf.brand,
              onRefresh: () => ref.read(earningsProvider.notifier).load(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  EarningsMonthBar(
                    month: DateTime(state.year, state.month),
                    onPrev: () =>
                        ref.read(earningsProvider.notifier).shiftMonth(-1),
                    onNext: isCurrentMonth
                        ? null
                        : () => ref.read(earningsProvider.notifier).shiftMonth(1),
                  ),
                  const SizedBox(height: 16),
                  if (earnings == null)
                    EarningsLoadError(
                      onRetry: () => ref.read(earningsProvider.notifier).load(),
                    )
                  else ...[
                    NetEarningsCard(
                      earnings: earnings,
                      isCurrentMonth: isCurrentMonth,
                    ),
                    const SizedBox(height: 16),
                    SalaryCard(earnings: earnings),
                    const SizedBox(height: 16),
                    IncentivesCard(
                      earnings: earnings,
                      onOpen: () => IncentivesSheet.show(
                        context,
                        year: state.year,
                        month: state.month,
                      ),
                    ),
                    const SizedBox(height: 16),
                    PenaltiesCard(
                      earnings: earnings,
                      onOpen: () => PenaltiesSheet.show(
                        context,
                        penalties: earnings.penalties,
                        total: earnings.penaltiesTotal,
                        month: DateTime(state.year, state.month),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _PerformanceCard(performance: state.performance),
                  const SizedBox(height: 16),
                  _AttendanceCard(
                    attendance: state.attendance,
                    holidays: state.holidays,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
      bottomNavigationBar: const AppBottomNav(current: AppTab.earnings),
    );
  }
}

// ─── Performance Matrix ─────────────────────────────────────────────────────
class _PerformanceCard extends StatelessWidget {
  const _PerformanceCard({this.performance});
  final HeroPerformanceData? performance;

  @override
  Widget build(BuildContext context) {
    final p = performance;
    final score = p?.overallScore ?? 0;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: p == null ? null : () => _showPerformanceSheet(context, p),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.jf.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.jf.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: _scoreColor(context, score).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.insights_outlined,
                    color: _scoreColor(context, score),
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.l10n.text('Performance Matrix'),
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
                Text(
                  p == null ? '--' : '${p.overallScore}',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: _scoreColor(context, score),
                  ),
                ),
                Text(
                  '/100',
                  style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, color: context.jf.textSecondary),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: (score / 100).clamp(0.0, 1.0),
                minHeight: 8,
                color: _scoreColor(context, score),
                backgroundColor: context.jf.divider,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _PerfStat(
                  label: 'Accept',
                  value: p == null
                      ? '--'
                      : '${(p.acceptanceRate * 100).round()}%',
                ),
                _PerfStat(
                  label: 'Late',
                  value: p == null ? '--' : '${p.lateArrivalCount}',
                  danger: (p?.lateArrivalCount ?? 0) > 0,
                ),
                _PerfStat(
                  label: 'Overtime',
                  value: p == null ? '--' : '${p.overtimeCount}',
                  danger: (p?.overtimeCount ?? 0) > 0,
                ),
                _PerfStat(
                  label: 'Paid',
                  value: p == null
                      ? '--'
                      : '${_fmtPaidDays(p.paidDays)}/${p.elapsedDays}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PerfStat extends StatelessWidget {
  const _PerfStat({
    required this.label,
    required this.value,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: danger ? context.jf.danger : context.jf.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.text(label),
            style: TextStyle(fontSize: 10, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

void _showPerformanceSheet(BuildContext context, HeroPerformanceData p) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PerformanceSheet(performance: p),
  );
}

class _PerformanceSheet extends StatelessWidget {
  const _PerformanceSheet({required this.performance});
  final HeroPerformanceData performance;

  @override
  Widget build(BuildContext context) {
    final p = performance;
    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, controller) {
        return SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: context.jf.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 22),
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: context.jf.divider,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _scoreColor(context, p.overallScore)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${p.overallScore}',
                        style: TextStyle(
                          color: _scoreColor(context, p.overallScore),
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.l10n.text('Performance Matrix'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: context.jf.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            p.grade,
                            style: TextStyle(
                              color: _scoreColor(context, p.overallScore),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _SheetSummary(
                      label: 'Accepted',
                      value: '${p.acceptedCount}/${p.assignedCount}',
                    ),
                    const SizedBox(width: 8),
                    _SheetSummary(
                      label: 'Completed',
                      value: '${p.completedCount}',
                    ),
                    const SizedBox(width: 8),
                    _SheetSummary(
                      label: 'Penalty',
                      value: '₹${_fmt(p.penaltiesTotal)}',
                      danger: p.penaltiesTotal > 0,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...p.categories.map((c) => _CategoryRow(category: c)),
                const SizedBox(height: 10),
                Text(context.l10n.text('Recent Issues'),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (p.recentIssues.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.jf.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.jf.divider),
                    ),
                    child: Text(context.l10n.text('No issues in this period'),
                      style: TextStyle(color: context.jf.textSecondary, fontSize: 13),
                    ),
                  )
                else
                  ...p.recentIssues.map((issue) => _IssueTile(issue: issue)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SheetSummary extends StatelessWidget {
  const _SheetSummary({
    required this.label,
    required this.value,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: danger
              ? context.jf.dangerSoft
              : context.jf.brand.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: danger
                ? const Color(0xFFFCA5A5)
                : context.jf.brand.withValues(alpha: 0.18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                color: danger ? context.jf.danger : context.jf.brand,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              context.l10n.text(label),
              style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category});
  final PerformanceCategory category;

  @override
  Widget build(BuildContext context) {
    final color = _scoreColor(context, category.score);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.jf.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.jf.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category.label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                '${category.score}',
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: (category.score / 100).clamp(0.0, 1.0),
              minHeight: 6,
              color: color,
              backgroundColor: context.jf.divider,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            category.valueText,
            style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _IssueTile extends StatelessWidget {
  const _IssueTile({required this.issue});
  final PerformanceIssue issue;

  @override
  Widget build(BuildContext context) {
    final color = _issueColor(context, issue.type);
    final when = _formatIssueDate(issue.occurredAt);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_issueIcon(issue.type), color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  issue.description,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (when.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    when,
                    style: TextStyle(
                      fontSize: 11,
                      color: context.jf.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (issue.amount != null)
            Text(
              '₹${_fmt(issue.amount!)}',
              style: TextStyle(color: color, fontWeight: FontWeight.w900),
            ),
        ],
      ),
    );
  }
}

// ─── Attendance Calendar ────────────────────────────────────────────────────
class _AttendanceCard extends StatelessWidget {
  const _AttendanceCard({this.attendance, this.holidays = const []});
  final AttendanceMonth? attendance;
  final List<CalendarHoliday> holidays;

  @override
  Widget build(BuildContext context) {
    final present = attendance?.presentCount ?? 0;
    final totalDays = attendance?.daysInMonth ?? 0;
    final progress = totalDays == 0
        ? 0.0
        : (present / totalDays).clamp(0.0, 1.0);
    final firstDayWeekday = attendance == null
        ? 0
        : DateTime(attendance!.year, attendance!.month, 1).weekday; // 1=Mon

    // Build day -> holiday-name map for the current visible month
    final holidayByDay = <int, String>{};
    if (attendance != null) {
      for (final h in holidays) {
        try {
          final d = DateTime.parse(h.date).toLocal();
          if (d.year == attendance!.year && d.month == attendance!.month) {
            holidayByDay[d.day] = h.name;
          }
        } catch (_) {}
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.jf.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(context.l10n.text('Attendance'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Text(
                '$present /$totalDays Days',
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
              const Spacer(),
              Text(
                '$totalDays',
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: context.jf.success,
              backgroundColor: context.jf.divider,
            ),
          ),
          const SizedBox(height: 16),
          // Weekday labels (Mo Tu We Th Fr Sa Su)
          Row(
            children: const [
              _Dow('Mo'),
              _Dow('Tu'),
              _Dow('We'),
              _Dow('Th'),
              _Dow('Fr'),
              _Dow('Sa'),
              _Dow('Su'),
            ],
          ),
          const SizedBox(height: 8),
          if (attendance != null)
            _calendarGrid(context, attendance!, firstDayWeekday, holidayByDay),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Legend(color: context.jf.success, label: 'Present'),
              _Legend(color: Color(0xFFF59E0B), label: 'Half-day'),
              _Legend(color: context.jf.danger, label: 'Absent'),
              _Legend(color: context.jf.brand, label: 'No show'),
              _Legend(color: _kHolidayYellow, label: 'Holiday'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _calendarGrid(
    BuildContext context,
    AttendanceMonth a,
    int firstDayWeekday,
    Map<int, String> holidayByDay,
  ) {
    // firstDayWeekday: 1=Mon..7=Sun
    final leading = firstDayWeekday - 1;
    final cells = <Widget>[];
    for (int i = 0; i < leading; i++) {
      cells.add(const _Cell.empty());
    }
    for (final d in a.days) {
      final dt = DateTime(a.year, a.month, d.day);
      final isThursday = dt.weekday == DateTime.thursday;
      final holidayName =
          holidayByDay[d.day] ?? (isThursday ? 'Weekly off (Thursday)' : null);
      cells.add(
        _Cell(
          day: d.day,
          date: dt,
          status: d.status,
          checkedInAt: d.checkedInAt,
          checkedOutAt: d.checkedOutAt,
          punchOutMissed: d.punchOutMissed,
          holidayName: holidayName,
        ),
      );
    }
    while (cells.length % 7 != 0) {
      cells.add(const _Cell.empty());
    }

    return Column(
      children: List.generate((cells.length / 7).ceil(), (row) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: List.generate(7, (col) {
              final idx = row * 7 + col;
              return Expanded(
                child: idx < cells.length ? cells[idx] : const _Cell.empty(),
              );
            }),
          ),
        );
      }),
    );
  }
}

class _Dow extends StatelessWidget {
  const _Dow(this.label);
  final String label;
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(
          context.l10n.text(label),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: context.jf.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.day,
    required this.date,
    required this.status,
    this.checkedInAt,
    this.checkedOutAt,
    this.punchOutMissed = false,
    this.holidayName,
  });
  const _Cell.empty()
    : day = 0,
      date = null,
      status = '',
      checkedInAt = null,
      checkedOutAt = null,
      punchOutMissed = false,
      holidayName = null;
  final int day;
  final DateTime? date;
  final String status;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final bool punchOutMissed;
  final String? holidayName;

  @override
  Widget build(BuildContext context) {
    if (day == 0) return const SizedBox(height: 36);

    // PRESENT (actually checked in) takes priority over holiday.
    // Otherwise holiday wins over ABSENT / UPCOMING.
    Color? bg;
    Color fg = context.jf.textPrimary;
    final isHoliday =
        holidayName != null && status != 'PRESENT' && status != 'HALF_DAY';

    if (isHoliday) {
      bg = _kHolidayYellow;
      fg = Colors.black87;
    } else {
      switch (status) {
        case 'PRESENT':
          bg = context.jf.success;
          fg = Colors.white;
          break;
        case 'HALF_DAY':
          bg = const Color(0xFFF59E0B);
          fg = Colors.white;
          break;
        case 'ABSENT':
          bg = context.jf.danger;
          fg = Colors.white;
          break;
        case 'UPCOMING':
          bg = context.jf.divider;
          fg = context.jf.textSecondary;
          break;
      }
    }

    final cell = Center(
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(
          '$day',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: date == null
          ? null
          : () => _showAttendanceDaySheet(
              context,
              day: day,
              date: date!,
              status: status,
              checkedInAt: checkedInAt,
              checkedOutAt: checkedOutAt,
              punchOutMissed: punchOutMissed,
              holidayName: holidayName,
            ),
      child: cell,
    );
  }
}

void _showAttendanceDaySheet(
  BuildContext context, {
  required int day,
  required DateTime date,
  required String status,
  required DateTime? checkedInAt,
  required DateTime? checkedOutAt,
  required String? holidayName,
  bool punchOutMissed = false,
}) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _AttendanceDaySheet(
      day: day,
      date: date,
      status: status,
      checkedInAt: checkedInAt,
      checkedOutAt: checkedOutAt,
      punchOutMissed: punchOutMissed,
      holidayName: holidayName,
    ),
  );
}

class _AttendanceDaySheet extends StatefulWidget {
  const _AttendanceDaySheet({
    required this.day,
    required this.date,
    required this.status,
    required this.checkedInAt,
    required this.checkedOutAt,
    required this.holidayName,
    this.punchOutMissed = false,
  });

  final int day;
  final DateTime date;
  final String status;
  final DateTime? checkedInAt;
  final DateTime? checkedOutAt;
  final String? holidayName;
  final bool punchOutMissed;

  @override
  State<_AttendanceDaySheet> createState() => _AttendanceDaySheetState();
}

class _AttendanceDaySheetState extends State<_AttendanceDaySheet> {
  late final Stream<DateTime> _ticker;
  DateTime? _checkedInAt;
  DateTime? _checkedOutAt;
  bool _punchOutMissed = false;

  @override
  void initState() {
    super.initState();
    _checkedInAt = widget.checkedInAt;
    _checkedOutAt = widget.checkedOutAt;
    _punchOutMissed = widget.punchOutMissed;
    _ticker = Stream.periodic(
      const Duration(seconds: 30),
      (_) => DateTime.now(),
    ).asBroadcastStream();
    _loadTodayFallback();
  }

  Future<void> _loadTodayFallback() async {
    if (!_isSameDay(widget.date, DateTime.now())) {
      return;
    }

    try {
      final res = await dio.get(APIEndpoints.attendanceToday);
      final attendance =
          (res.data['data']?['attendance'] as Map?)?.cast<String, dynamic>();
      if (attendance == null) return;

      final checkedInAt = attendance['checkedInAt'] == null
          ? null
          : DateTime.parse(attendance['checkedInAt'] as String).toLocal();
      if (checkedInAt == null || !_isSameDay(checkedInAt, widget.date)) {
        return;
      }

      // A missed punch-out has no punch-out time; the row closes when the
      // work ended.
      final missed = attendance['checkoutReason'] == 'PUNCH_OUT_MISSED';
      final checkedOutAt = missed || attendance['checkedOutAt'] == null
          ? null
          : DateTime.parse(attendance['checkedOutAt'] as String).toLocal();
      if (!mounted) return;
      setState(() {
        _checkedInAt = checkedInAt;
        _checkedOutAt = checkedOutAt;
        _punchOutMissed = missed;
      });
    } catch (_) {
      // Keep the monthly attendance data if the quick today refresh fails.
    }
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DateTime>(
      stream: _ticker,
      initialData: DateTime.now(),
      builder: (context, snapshot) {
        final now = snapshot.data ?? DateTime.now();
        final isToday = _isSameDay(widget.date, now);
        final activeToday =
            _checkedInAt != null &&
            _checkedOutAt == null &&
            !_punchOutMissed &&
            (isToday || _isSameDay(_checkedInAt!, now));
        final durationEnd = _checkedOutAt ?? (activeToday ? now : null);
        final duration = _checkedInAt != null && durationEnd != null
            ? durationEnd.difference(_checkedInAt!)
            : null;
        final statusColor = _statusColor(context, widget.status);

        return SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            decoration: BoxDecoration(
              color: context.jf.surface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: context.jf.divider,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${widget.day}',
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _formatDate(widget.date),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: context.jf.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _statusLabel(widget.status),
                            style: TextStyle(
                              color: statusColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (widget.holidayName != null) ...[
                  const SizedBox(height: 14),
                  _DetailRow(
                    icon: Icons.event_available_outlined,
                    label: 'Holiday',
                    value: widget.holidayName!,
                  ),
                ],
                const SizedBox(height: 14),
                _DetailRow(
                  icon: Icons.login_outlined,
                  label: 'Check In',
                  value: _checkedInAt == null
                      ? 'Not marked'
                      : DateFormat('hh:mm a').format(_checkedInAt!),
                ),
                const SizedBox(height: 10),
                _DetailRow(
                  icon: Icons.logout_outlined,
                  label: 'Check Out',
                  value: _checkedOutAt == null
                      ? (_punchOutMissed
                          ? 'Missed — half day'
                          : activeToday
                              ? 'Till now'
                              : 'Not marked')
                      : DateFormat('hh:mm a').format(_checkedOutAt!),
                ),
                const SizedBox(height: 10),
                _DetailRow(
                  icon: Icons.timer_outlined,
                  label: activeToday ? 'Hours till now' : 'Total Hours',
                  value: duration == null ? '—' : _formatDuration(duration),
                  highlight: true,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: highlight ? context.jf.brand.withValues(alpha: 0.08) : context.jf.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight ? context.jf.brand.withValues(alpha: 0.28) : context.jf.divider,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: highlight ? context.jf.brand : context.jf.textSecondary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l10n.text(label),
              style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: highlight ? context.jf.brand : context.jf.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          context.l10n.text(label),
          style: TextStyle(fontSize: 11, color: context.jf.textSecondary),
        ),
      ],
    );
  }
}

Color _statusColor(BuildContext context, String status) {
  switch (status) {
    case 'PRESENT':
      return context.jf.success;
    case 'HALF_DAY':
      return const Color(0xFFF59E0B);
    case 'ABSENT':
      return context.jf.danger;
    case 'UPCOMING':
      return context.jf.textSecondary;
    default:
      return context.jf.brand;
  }
}

String _statusLabel(String status) {
  switch (status) {
    case 'PRESENT':
      return 'Present';
    case 'HALF_DAY':
      return 'Half-day';
    case 'ABSENT':
      return 'Absent';
    case 'UPCOMING':
      return 'Upcoming';
    default:
      return status;
  }
}

String _formatDate(DateTime value) {
  return DateFormat('EEE, dd MMM yyyy').format(value);
}

String _formatDuration(Duration duration) {
  if (duration.isNegative) return '—';
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
}

// Takes a context: two of the three bands are theme colours that invert.
Color _scoreColor(BuildContext context, int score) {
  if (score >= 80) return context.jf.success;
  if (score >= 60) return const Color(0xFFF59E0B);
  return context.jf.danger;
}

Color _issueColor(BuildContext context, String type) {
  switch (type) {
    case 'LATE_ARRIVAL':
    case 'NO_RESPONSE':
      return const Color(0xFFF59E0B);
    case 'OVERTIME':
    case 'PENALTY':
    case 'REJECTED':
      return context.jf.danger;
    default:
      return context.jf.brand;
  }
}

IconData _issueIcon(String type) {
  switch (type) {
    case 'LATE_ARRIVAL':
    case 'OVERTIME':
      return Icons.timer_outlined;
    case 'REJECTED':
      return Icons.close_outlined;
    case 'NO_RESPONSE':
      return Icons.notifications_paused_outlined;
    case 'PENALTY':
      return Icons.error_outline;
    default:
      return Icons.info_outline;
  }
}

String _formatIssueDate(String value) {
  try {
    return DateFormat('dd MMM, hh:mm a').format(DateTime.parse(value).toLocal());
  } catch (_) {
    return '';
  }
}

String _fmt(int n) {
  // Indian comma format e.g., 20,830
  final s = n.toString();
  if (s.length <= 3) return s;
  final last3 = s.substring(s.length - 3);
  var rest = s.substring(0, s.length - 3);
  final buf = StringBuffer();
  while (rest.length > 2) {
    buf.write(rest.substring(rest.length - 2));
    buf.write(',');
    rest = rest.substring(0, rest.length - 2);
  }
  buf.write(rest);
  final reversed = buf.toString().split(',').reversed.join(',');
  return '$reversed,$last3';
}

String _fmtPaidDays(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(1);
}
