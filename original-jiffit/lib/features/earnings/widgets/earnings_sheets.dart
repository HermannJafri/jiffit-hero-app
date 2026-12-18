import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/api_client.dart';
import '../../../core/api_endpoints.dart';
import '../../../core/api_error.dart';
import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../shared/widgets/date_range_pill.dart';
import '../providers/earnings_provider.dart';
import 'earnings_overview.dart';

/// A sheet that opens most of the way up, drags to full height, and scrolls
/// however long its list gets.
Future<void> _showListSheet(
  BuildContext context,
  Widget Function(ScrollController controller) builder,
) {
  final c = context.jf;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: c.outline, width: JfBrutal.border),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, controller) => builder(controller),
    ),
  );
}

class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        margin: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: context.jf.outline.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title, required this.total, required this.tone});

  final String title;
  final String total;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.text(title),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: c.textPrimary),
            ),
          ),
          Text(
            total,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: tone),
          ),
        ],
      ),
    );
  }
}

/// A list's empty, loading or failed state, still inside the sheet's scroll
/// so the sheet can be dragged by it.
class _SheetMessage extends StatelessWidget {
  const _SheetMessage({
    required this.controller,
    required this.icon,
    required this.message,
    this.action,
  });

  final ScrollController controller;
  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
      children: [
        Icon(icon, size: 44, color: c.textSecondary),
        const SizedBox(height: 12),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, color: c.textSecondary),
        ),
        if (action != null) ...[
          const SizedBox(height: 10),
          Center(child: action),
        ],
      ],
    );
  }
}

/// Every incentive credit in a stretch of days — the month on the Earnings
/// screen to start with, or any range the hero picks.
class IncentivesSheet extends StatefulWidget {
  const IncentivesSheet._({required this.month, required this.controller});

  /// The first day of the month the Earnings screen is showing.
  final DateTime month;
  final ScrollController controller;

  static Future<void> show(
    BuildContext context, {
    required int year,
    required int month,
  }) {
    return _showListSheet(
      context,
      (controller) => IncentivesSheet._(
        month: DateTime(year, month),
        controller: controller,
      ),
    );
  }

  @override
  State<IncentivesSheet> createState() => _IncentivesSheetState();
}

class _IncentivesSheetState extends State<IncentivesSheet> {
  /// Days the hero picked, or null for the month the sheet opened on.
  DateTimeRange? _picked;
  List<IncentiveDetail> _items = const [];
  int _total = 0;
  bool _loading = true;
  String? _error;
  int _request = 0;

  DateTimeRange get _monthRange {
    final start = widget.month;
    final today = DateUtils.dateOnly(DateTime.now());
    var end = DateTime(start.year, start.month + 1, 0);
    if (end.isAfter(today)) end = today;
    if (end.isBefore(start)) end = start;
    return DateTimeRange(start: start, end: end);
  }

  DateTimeRange get _range => _picked ?? _monthRange;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  void _reload() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _fetch();
  }

  Future<void> _fetch() async {
    final ticket = ++_request;
    final day = DateFormat('yyyy-MM-dd');
    try {
      final res = await dio.get(
        APIEndpoints.heroEarningsIncentives,
        queryParameters: {'from': day.format(_range.start), 'to': day.format(_range.end)},
      );
      if (!mounted || ticket != _request) return;
      final data = Map<String, dynamic>.from(res.data['data'] as Map);
      final items = ((data['items'] as List?) ?? const [])
          .map((e) => IncentiveDetail.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      setState(() {
        _items = items;
        _total = (data['total'] as num?)?.round() ?? 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || ticket != _request) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(
          e,
          fallback: context.l10n.text('Could not load incentives.'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Column(
      children: [
        const _Grabber(),
        _SheetHeader(
          title: 'Incentives & Bonuses',
          total: _loading || _error != null ? '' : '+${formatRupees(_total)}',
          tone: c.success,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: DateRangePill(
            range: _picked,
            emptyLabel: DateFormat('MMMM yyyy').format(widget.month),
            onChanged: (range) {
              _picked = range;
              _reload();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _loading || _error != null
                  ? ''
                  : context.l10n.text('{count} credits', params: {'count': '${_items.length}'}),
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ),
        ),
        Divider(height: JfBrutal.border, thickness: JfBrutal.border, color: c.outline),
        Expanded(child: _list(c)),
      ],
    );
  }

  Widget _list(JfColors c) {
    if (_loading) {
      return ListView(
        controller: widget.controller,
        children: const [
          SizedBox(height: 96),
          Center(child: CircularProgressIndicator()),
        ],
      );
    }
    if (_error != null) {
      return _SheetMessage(
        controller: widget.controller,
        icon: Icons.wifi_off_rounded,
        message: _error!,
        action: TextButton(onPressed: _reload, child: Text(context.l10n.text('Try again'))),
      );
    }
    if (_items.isEmpty) {
      return _SheetMessage(
        controller: widget.controller,
        icon: Icons.emoji_events_outlined,
        message: context.l10n.text(
          _picked == null ? 'No incentives this month' : 'Nothing in these dates.',
        ),
      );
    }
    return ListView.separated(
      controller: widget.controller,
      padding: EdgeInsets.fromLTRB(20, 6, 20, 24 + MediaQuery.paddingOf(context).bottom),
      itemCount: _items.length,
      separatorBuilder: (context, index) =>
          Divider(height: 1, color: c.outline.withValues(alpha: 0.15)),
      itemBuilder: (context, index) {
        final item = _items[index];
        return EarningLine(
          title: item.reason,
          subtitle:
              '${formatCreditDate(item.date)} · ${context.l10n.text(incentiveTypeLabel(item.type))}',
          amount: item.amount,
          positive: true,
        );
      },
    );
  }
}

/// Every penalty in the month the Earnings screen is showing.
class PenaltiesSheet extends StatelessWidget {
  const PenaltiesSheet._({
    required this.penalties,
    required this.total,
    required this.month,
    required this.controller,
  });

  final List<Penalty> penalties;
  final int total;
  final DateTime month;
  final ScrollController controller;

  static Future<void> show(
    BuildContext context, {
    required List<Penalty> penalties,
    required int total,
    required DateTime month,
  }) {
    final newestFirst = [...penalties]..sort((a, b) => b.date.compareTo(a.date));
    return _showListSheet(
      context,
      (controller) => PenaltiesSheet._(
        penalties: newestFirst,
        total: total,
        month: month,
        controller: controller,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Column(
      children: [
        const _Grabber(),
        _SheetHeader(title: 'Penalties', total: formatRupees(-total), tone: c.danger),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${DateFormat('MMMM yyyy').format(month)} · ${context.l10n.text('{count} penalties', params: {'count': '${penalties.length}'})}',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ),
        ),
        Divider(height: JfBrutal.border, thickness: JfBrutal.border, color: c.outline),
        Expanded(
          child: penalties.isEmpty
              ? _SheetMessage(
                  controller: controller,
                  icon: Icons.verified_outlined,
                  message: context.l10n.text('No penalties this month 🎉'),
                )
              : ListView.separated(
                  controller: controller,
                  padding: EdgeInsets.fromLTRB(20, 6, 20, 24 + MediaQuery.paddingOf(context).bottom),
                  itemCount: penalties.length,
                  separatorBuilder: (context, index) =>
                      Divider(height: 1, color: c.outline.withValues(alpha: 0.15)),
                  itemBuilder: (context, index) {
                    final item = penalties[index];
                    return EarningLine(
                      title: item.reason,
                      subtitle: formatCreditDate(item.date),
                      amount: item.amount,
                      positive: false,
                    );
                  },
                ),
        ),
      ],
    );
  }
}
