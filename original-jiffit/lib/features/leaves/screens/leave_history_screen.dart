import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../providers/leave_provider.dart';
import '../../../core/app_language.dart';

class LeaveHistoryScreen extends ConsumerStatefulWidget {
  const LeaveHistoryScreen({super.key});

  @override
  ConsumerState<LeaveHistoryScreen> createState() => _LeaveHistoryScreenState();
}

class _LeaveHistoryScreenState extends ConsumerState<LeaveHistoryScreen> {
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(leaveProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(leaveProvider);
    final stats = state.stats;
    final filtered = _filter == 'ALL'
        ? state.leaves
        : state.leaves.where((l) => l.status == _filter).toList();

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.brand,
        elevation: 0,
        title: Text(context.l10n.text('Leave History'), style: TextStyle(fontWeight: FontWeight.bold, color: context.jf.textPrimary)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: state.isLoading && stats == null
          ? Center(child: CircularProgressIndicator(color: context.jf.brand))
          : RefreshIndicator(
              color: context.jf.brand,
              onRefresh: () => ref.read(leaveProvider.notifier).load(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (stats != null) _SummaryCard(stats: stats),
                  const SizedBox(height: 14),
                  _FilterTabs(current: _filter, onChange: (v) => setState(() => _filter = v)),
                  const SizedBox(height: 14),
                  if (filtered.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: Text(context.l10n.text('No leaves found'), style: TextStyle(color: context.jf.textSecondary))),
                    ),
                  ...filtered.map((l) => _LeaveCard(leave: l)),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.jf.brandFill,
        onPressed: () => context.push('/leaves/apply'),
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(context.l10n.text('Apply Leave'), style: TextStyle(color: Colors.white)),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.stats});
  final LeaveStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.jf.brandSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.calendar_month, color: context.jf.brand, size: 28),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l10n.text('Leave Summary'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 10),
            Row(children: [
              _Stat(value: '${stats.total}', label: 'Total Leaves', color: context.jf.brand),
              _Stat(value: '${stats.approved}', label: 'Approved', color: context.jf.success),
              _Stat(value: '${stats.pending}', label: 'Pending', color: const Color(0xFFF59E0B)),
              _Stat(value: '${stats.rejected}', label: 'Rejected', color: context.jf.danger),
            ]),
          ],
        )),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color});
  final String value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Expanded(child: Column(children: [
      Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: color)),
      Text(context.l10n.text(label), style: TextStyle(fontSize: 11, color: context.jf.textSecondary)),
    ]));
  }
}

class _FilterTabs extends StatelessWidget {
  const _FilterTabs({required this.current, required this.onChange});
  final String current;
  final void Function(String) onChange;

  static const _options = [
    ('ALL', 'All'),
    ('APPROVED', 'Approved'),
    ('PENDING', 'Pending'),
    ('REJECTED', 'Rejected'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: context.jf.divider, borderRadius: BorderRadius.circular(999)),
      child: Row(children: _options.map((o) {
        final active = current == o.$1;
        return Expanded(child: GestureDetector(
          onTap: () => onChange(o.$1),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: active ? context.jf.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: Text(o.$2, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: active ? context.jf.brand : context.jf.textSecondary)),
          ),
        ));
      }).toList()),
    );
  }
}

class _LeaveCard extends ConsumerWidget {
  const _LeaveCard({required this.leave});
  final LeaveModel leave;

  Color _statusColor(BuildContext context) {
    switch (leave.status) {
      case 'APPROVED': return context.jf.success;
      case 'PENDING': return const Color(0xFFF59E0B);
      case 'REJECTED': return context.jf.danger;
      default: return context.jf.textSecondary;
    }
  }

  Color _typeBg(BuildContext context) {
    switch (leave.type) {
      case 'SICK': return context.jf.successSoft;
      case 'CASUAL': return const Color(0xFFFFEDD5);
      case 'EMERGENCY': return context.jf.dangerSoft;
      default: return context.jf.divider;
    }
  }

  IconData get _typeIcon {
    switch (leave.type) {
      case 'SICK': return Icons.medical_services;
      case 'CASUAL': return Icons.beach_access;
      case 'EMERGENCY': return Icons.warning_amber;
      default: return Icons.event_note;
    }
  }

  String get _typeLabel {
    switch (leave.type) {
      case 'SICK': return 'Sick Leave';
      case 'CASUAL': return 'Casual Leave';
      case 'EMERGENCY': return 'Emergency';
      default: return 'Other';
    }
  }

  String _formatRange() {
    final from = DateTime.parse(leave.fromDate);
    final to = DateTime.parse(leave.toDate);
    final f = DateFormat('d MMM yyyy');
    if (leave.fromDate == leave.toDate) return f.format(from);
    return '${f.format(from)} - ${f.format(to)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviewedAt = leave.reviewedAt;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.jf.divider)),
      child: Row(children: [
        CircleAvatar(backgroundColor: _typeBg(context), child: Icon(_typeIcon, color: _statusColor(context))),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_typeLabel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 2),
            Text(_formatRange(), style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
            const SizedBox(height: 2),
            Text(context.l10n.text('${leave.totalDays % 1 == 0 ? leave.totalDays.toInt() : leave.totalDays} Day${leave.totalDays == 1 ? '' : 's'}'),
                style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
          ],
        )),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: _statusColor(context).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
            child: Text(leave.status[0] + leave.status.substring(1).toLowerCase(), style: TextStyle(color: _statusColor(context), fontSize: 11, fontWeight: FontWeight.w600)),
          ),
          if (reviewedAt != null) ...[
            const SizedBox(height: 6),
            Text(context.l10n.text(leave.status == 'APPROVED' ? 'Approved on' : leave.status == 'REJECTED' ? 'Rejected on' : 'Reviewed on'),
              style: TextStyle(fontSize: 10, color: context.jf.textSecondary),
            ),
            Text(context.l10n.text(DateFormat('d MMM yyyy').format(DateTime.parse(reviewedAt))),
                style: TextStyle(fontSize: 10, color: context.jf.textSecondary)),
          ] else ...[
            const SizedBox(height: 6),
            Text(context.l10n.text('Applied on'), style: TextStyle(fontSize: 10, color: context.jf.textSecondary)),
            Text(context.l10n.text(DateFormat('d MMM yyyy').format(DateTime.parse(leave.createdAt))),
                style: TextStyle(fontSize: 10, color: context.jf.textSecondary)),
          ],
        ]),
      ]),
    );
  }
}
