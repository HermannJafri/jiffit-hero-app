import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_language.dart';
import '../../core/theme.dart';

/// "Any date", or the days chosen — the control the customer app puts above
/// its bookings, so a hero and a customer filter dates the same way.
///
/// A range rather than a month: "the first ten days of September" is a thing
/// people ask about, and a month picker cannot say it.
class DateRangePill extends StatelessWidget {
  const DateRangePill({
    super.key,
    required this.range,
    required this.onChanged,
    this.firstDate,
    this.emptyLabel = 'Any date',
  });

  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onChanged;
  final DateTime? firstDate;

  /// What the pill says with nothing chosen. Translated through l10n.
  final String emptyLabel;

  /// "5 Sep", or "1 Sep – 10 Sep"; the year is added only when it is not this
  /// year, so the common case stays short.
  static String describe(DateTimeRange range) {
    final now = DateTime.now();
    String day(DateTime d) =>
        DateFormat(d.year == now.year ? 'd MMM' : 'd MMM yyyy').format(d);
    final sameDay = DateUtils.isSameDay(range.start, range.end);
    return sameDay
        ? day(range.start)
        : '${day(range.start)} – ${day(range.end)}';
  }

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate ?? DateTime(2018),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: range,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final active = range != null;
    final tint = active ? c.brand : c.textSecondary;
    return Row(
      children: [
        Flexible(
          child: InkWell(
            onTap: () => _pick(context),
            borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: active ? c.brandSoft : c.surface,
                borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
                border: Border.all(
                  color: active ? c.brand : c.outline,
                  width: active ? JfBrutal.border : 1.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.calendar_today_rounded, size: 15, color: tint),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      active ? describe(range!) : context.l10n.text(emptyLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: tint,
                      ),
                    ),
                  ),
                  if (!active) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.expand_more_rounded, size: 18, color: tint),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (active)
          IconButton(
            onPressed: () => onChanged(null),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: c.textSecondary,
            tooltip: context.l10n.text('Clear date filter'),
          ),
      ],
    );
  }
}
