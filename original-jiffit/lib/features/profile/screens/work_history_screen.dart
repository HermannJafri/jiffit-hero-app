import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/utils/format_time.dart';
import '../providers/work_history_provider.dart';
import '../providers/hero_stats_provider.dart';
import '../../../core/app_language.dart';

class WorkHistoryScreen extends ConsumerStatefulWidget {
  const WorkHistoryScreen({super.key});

  @override
  ConsumerState<WorkHistoryScreen> createState() => _WorkHistoryScreenState();
}

class _WorkHistoryScreenState extends ConsumerState<WorkHistoryScreen> {
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
  }

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(
        _selectedMonth.year,
        _selectedMonth.month + delta,
      );
    });
  }

  /// Which rows to show. The old system's records are mostly completed with a
  /// tail of cancelled ones, and a month can run to a hundred and fifty rows —
  /// unreadable without a way to narrow it.
  String _statusFilter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final filter = WorkHistoryFilter(
      year: _selectedMonth.year,
      month: _selectedMonth.month,
    );
    final history = ref.watch(workHistoryProvider(filter));
    final stats = ref.watch(heroStatsProvider);
    final monthLabel = DateFormat('MMMM yyyy').format(_selectedMonth);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 20,
            color: context.jf.textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Work History'),
          style: TextStyle(
            color: context.jf.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async {
          ref.invalidate(workHistoryProvider(filter));
          ref.invalidate(heroStatsProvider);
          await ref.read(workHistoryProvider(filter).future);
        },
        child: history.when(
          loading: () =>
              Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (e, _) => ListView(
            children: [
              const SizedBox(height: 200),
              Center(
                child: Text(context.l10n.text('Failed to load history'),
                  style: TextStyle(color: context.jf.textSecondary),
                ),
              ),
            ],
          ),
          data: (allJobs) {
            final jobs = switch (_statusFilter) {
              'COMPLETED' => allJobs.where((j) => j.status == 'COMPLETED').toList(),
              // FAILED is the old system's word for a visit that could not be
              // done; it belongs with cancelled rather than in a category of
              // its own that nobody would think to look in.
              'CANCELLED' => allJobs
                  .where((j) => j.status == 'CANCELLED' || j.status == 'FAILED')
                  .toList(),
              _ => allJobs,
            };
            // Totals stay for the whole month whatever is filtered: what was
            // earned in September does not change because you looked at the
            // cancelled ones.
            final completed = allJobs
                .where((j) => j.status == 'COMPLETED')
                .toList();
            final totalEarned = completed.fold<double>(
              0,
              (s, j) => s + j.heroEarning,
            );
            final completedCount = completed.length;

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: context.jf.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.jf.divider),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => _changeMonth(-1),
                        icon: Icon(
                          Icons.chevron_left,
                          color: context.jf.textPrimary,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(context.l10n.text('Showing work history for'),
                              style: TextStyle(
                                fontSize: 11,
                                color: context.jf.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              monthLabel,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: context.jf.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _changeMonth(1),
                        icon: Icon(
                          Icons.chevron_right,
                          color: context.jf.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  decoration: BoxDecoration(
                    color: context.jf.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.jf.divider),
                  ),
                  child: Row(
                    children: [
                      _StatCell(
                        value: '$completedCount',
                        label: 'Jobs',
                        valueColor: context.jf.brand,
                      ),
                      Container(width: 1, height: 40, color: context.jf.divider),
                      _StatCell(
                        value: '₹${totalEarned.toStringAsFixed(0)}',
                        label: 'Earned',
                        valueColor: context.jf.success,
                      ),
                      Container(width: 1, height: 40, color: context.jf.divider),
                      _StatCell(
                        value: stats.maybeWhen(
                          data: (s) => s.onTimePct == null ? '—' : '${s.onTimePct}%',
                          orElse: () => '—',
                        ),
                        label: 'On-Time',
                        valueColor: const Color(0xFFF59E0B),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      for (final option in const [
                        ('ALL', 'All'),
                        ('COMPLETED', 'Completed'),
                        ('CANCELLED', 'Cancelled'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(
                              '${context.l10n.text(option.$2)}'
                              ' (${switch (option.$1) {
                                'COMPLETED' => allJobs.where((j) => j.status == 'COMPLETED').length,
                                'CANCELLED' => allJobs.where((j) => j.status == 'CANCELLED' || j.status == 'FAILED').length,
                                _ => allJobs.length,
                              }})',
                            ),
                            selected: _statusFilter == option.$1,
                            onSelected: (_) => setState(() => _statusFilter = option.$1),
                          ),
                        ),
                    ],
                  ),
                ),
                if (jobs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Icon(
                          Icons.history,
                          size: 56,
                          color: context.jf.brand.withAlpha(80),
                        ),
                        const SizedBox(height: 12),
                        Text(context.l10n.text('No work history yet'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: context.jf.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(context.l10n.text('Completed jobs will appear here'),
                          style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                        ),
                      ],
                    ),
                  )
                else
                  ...jobs.map((j) => _JobCard(job: j)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String value;
  final String label;
  final Color valueColor;
  const _StatCell({
    required this.value,
    required this.label,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.text(label),
            style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  final WorkHistoryEntry job;
  const _JobCard({required this.job});

  @override
  Widget build(BuildContext context) {
    final dateStr = job.scheduledDate != null
        ? DateFormat('MMM d, yyyy').format(job.scheduledDate!)
        : DateFormat('MMM d, yyyy').format(job.updatedAt);

    final timeSlot =
        (job.scheduledFromTime != null && job.scheduledToTime != null)
        ? '${formatTime12h(job.scheduledFromTime)} - ${formatTime12h(job.scheduledToTime)}'
        : '—';

    final isCompleted = job.status == 'COMPLETED';
    final title =
        job.itemName ?? job.serviceCategoryName ?? 'Booking ${job.bookingNo}';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  context.l10n.text(title),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${job.heroEarning.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isCompleted
                          ? context.jf.success
                          : context.jf.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isCompleted
                          ? context.jf.successSoft
                          : context.jf.dangerSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(context.l10n.text(isCompleted ? 'Completed' : 'Cancelled'),
                      style: TextStyle(
                        fontSize: 11,
                        color: isCompleted
                            ? context.jf.success
                            : context.jf.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 14,
                color: context.jf.textSecondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  job.serviceAddress.isNotEmpty
                      ? job.serviceAddress
                      : (job.cityName ?? '—'),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.access_time, size: 14, color: context.jf.textSecondary),
              const SizedBox(width: 4),
              Text(
                timeSlot,
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: context.jf.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 14,
                color: context.jf.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                dateStr,
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
              ),
              const Spacer(),
              Text(
                '#${job.bookingNo}',
                style: TextStyle(
                  fontSize: 11,
                  color: context.jf.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
