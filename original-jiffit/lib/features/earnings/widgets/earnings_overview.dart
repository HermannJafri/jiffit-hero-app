import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/brutal.dart';
import '../providers/earnings_provider.dart';

/// ₹ with Indian digit grouping — ₹1,20,830 — and a real minus sign.
///
/// Whole rupees unless [paise] is set, for a figure like a day rate where the
/// paise are the honest answer (₹20,000 ÷ 30 is ₹666.67, not ₹667).
String formatRupees(num value, {bool paise = false}) {
  final abs = value.abs();
  final showPaise = paise && abs != abs.roundToDouble();
  final grouped = NumberFormat(showPaise ? '#,##,##0.00' : '#,##,##0', 'en_IN')
      .format(showPaise ? abs : abs.round());
  return value < 0 ? '−₹$grouped' : '₹$grouped';
}

String _days(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(1);

/// "5 Sep, 4:30 PM" in the phone's time zone.
String formatCreditDate(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return '';
  return DateFormat('d MMM, h:mm a').format(parsed.toLocal());
}

/// What kind of credit a wallet entry is, in a word.
String incentiveTypeLabel(String type) {
  switch (type) {
    case 'INCENTIVE_BONUS':
      return 'Incentive';
    case 'REFERRAL_BONUS':
      return 'Referral';
    case 'BOOKING_EARNING':
      return 'Earnings';
    case 'ADJUSTMENT':
      return 'Bonus';
    default:
      return 'Credit';
  }
}

/// The month being looked at, with the way to the ones either side.
class EarningsMonthBar extends StatelessWidget {
  const EarningsMonthBar({
    super.key,
    required this.month,
    required this.onPrev,
    this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrev;

  /// Null on the current month: nothing has been earned in one that has not
  /// started.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return BrutalCard(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      offset: Offset.zero,
      child: Row(
        children: [
          IconButton(
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded),
            color: c.textPrimary,
            tooltip: context.l10n.text('Previous month'),
          ),
          Expanded(
            child: Text(
              DateFormat('MMMM yyyy').format(month),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: c.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
            color: c.textPrimary,
            disabledColor: c.textSecondary.withValues(alpha: 0.35),
            tooltip: context.l10n.text('Next month'),
          ),
        ],
      ),
    );
  }
}

/// The month's money in one block: the net, and every line that makes it.
class NetEarningsCard extends StatelessWidget {
  const NetEarningsCard({
    super.key,
    required this.earnings,
    required this.isCurrentMonth,
  });

  final EarningsData earnings;
  final bool isCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final e = earnings;
    return BrutalCard(
      color: c.brandFill,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.text('Net earnings'),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (isCurrentMonth)
                BrutalChip(label: 'So far', color: c.highlight, dense: true),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRupees(e.totalEarnings),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 36,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            context.l10n.t(
              'orders_completed',
              params: {'count': '${e.ordersCompleted}'},
            ),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Container(height: 2, color: Colors.white24),
          const SizedBox(height: 8),
          _NetLine(
            label: e.isCommissionHero ? 'Commission' : 'Salary',
            amount: e.salary,
          ),
          _NetLine(label: 'Incentives & Bonuses', amount: e.incentives),
          if (e.allowancesTotal > 0)
            _NetLine(label: 'Allowances', amount: e.allowancesTotal),
          _NetLine(label: 'Penalties', amount: -e.penaltiesTotal),
          if (e.deductionsTotal > 0)
            _NetLine(label: 'Deductions', amount: -e.deductionsTotal),
        ],
      ),
    );
  }
}

class _NetLine extends StatelessWidget {
  const _NetLine({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.text(label),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${amount > 0 ? '+' : ''}${formatRupees(amount)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

/// How the salary (or commission) figure was reached, day by day.
class SalaryCard extends StatelessWidget {
  const SalaryCard({super.key, required this.earnings});

  final EarningsData earnings;

  @override
  Widget build(BuildContext context) {
    final e = earnings;
    if (e.isCommissionHero) return _CommissionCard(earnings: e);
    if (!e.salaryAssigned) return _SalaryNotSetCard(earnings: e);

    final c = context.jf;
    final base = e.salaryBaseDays > 0 ? e.salaryBaseDays : 30;
    return BrutalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Salary',
            trailing: formatRupees(e.salary),
            trailingColor: c.brand,
          ),
          const SizedBox(height: 12),
          _InfoRow(label: 'Monthly salary', value: formatRupees(e.monthlySalary)),
          _InfoRow(
            label: 'Day rate',
            value: '${formatRupees(e.perDaySalary, paise: true)} / ${context.l10n.text('day')}',
            note: context.l10n.text(
              'Monthly salary ÷ {days} days',
              params: {'days': '$base'},
            ),
          ),
          _InfoRow(
            label: 'Paid days',
            value: context.l10n.text(
              '{paid} of {base}',
              params: {'paid': _days(e.paidDays), 'base': '$base'},
            ),
          ),
          const SizedBox(height: 6),
          _BrutalProgress(value: e.paidDays / base, color: c.success),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              BrutalChip(
                label: context.l10n.text('Full days: {n}', params: {'n': '${e.fullDays}'}),
                color: c.successSoft,
                dense: true,
              ),
              BrutalChip(
                label: context.l10n.text('Half days: {n}', params: {'n': '${e.halfDays}'}),
                color: c.warningSoft,
                dense: true,
              ),
              BrutalChip(
                label: context.l10n.text('Absent: {n}', params: {'n': '${e.absentDays}'}),
                color: c.dangerSoft,
                dense: true,
              ),
            ],
          ),
          if (e.lopDays > 0) ...[
            const SizedBox(height: 10),
            _InfoRow(
              label: 'Unpaid days so far',
              value: '${_days(e.lopDays)} · ${formatRupees(-e.attendanceAdjustment)}',
              valueColor: c.danger,
            ),
          ],
          if (e.weekOffPay > 0)
            _InfoRow(
              label: 'Week-off work',
              note: context.l10n.text(
                '{days} days × day rate',
                params: {'days': _days(e.weekOffWorkedDays)},
              ),
              value: '+${formatRupees(e.weekOffPay)}',
              valueColor: c.success,
            ),
          for (final item in e.payrollComponents)
            _InfoRow(
              label: item.name,
              note: context.l10n.text(item.isAllowance ? 'Allowance' : 'Deduction'),
              value: item.isAllowance
                  ? '+${formatRupees(item.amount)}'
                  : formatRupees(-item.amount),
              valueColor: item.isAllowance ? c.success : c.danger,
            ),
          Divider(height: 22, thickness: JfBrutal.border, color: c.outline),
          _InfoRow(label: 'Salary earned', value: formatRupees(e.salary), strong: true),
          const SizedBox(height: 8),
          Text(
            context.l10n.text(
              'A full day pays the day rate and a half day half of it. {elapsed} of {base} days of this month are counted so far.',
              params: {'elapsed': '${e.elapsedSalaryDays}', 'base': '$base'},
            ),
            style: TextStyle(fontSize: 11.5, height: 1.35, color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// A salaried hero whose monthly salary nobody has entered. ₹0 on its own
/// reads like a month of unpaid work; this says what is actually missing.
class _SalaryNotSetCard extends StatelessWidget {
  const _SalaryNotSetCard({required this.earnings});

  final EarningsData earnings;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final base = earnings.salaryBaseDays > 0 ? earnings.salaryBaseDays : 30;
    return BrutalCard(
      color: c.warningSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.info_outline_rounded,
            title: 'Salary',
            trailing: formatRupees(0),
            trailingColor: c.textSecondary,
          ),
          const SizedBox(height: 12),
          Text(
            context.l10n.text('Your salary has not been set yet'),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: c.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.text(
              'HR has not entered your monthly salary, so your working days cannot be paid yet. Ask your manager or HR to set it; every day you have worked this month will then count.',
            ),
            style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textPrimary),
          ),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Paid days',
            value: context.l10n.text(
              '{paid} of {base}',
              params: {'paid': _days(earnings.paidDays), 'base': '$base'},
            ),
          ),
        ],
      ),
    );
  }
}

class _CommissionCard extends StatelessWidget {
  const _CommissionCard({required this.earnings});

  final EarningsData earnings;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final e = earnings;
    final rate = e.commissionPercentage;
    return BrutalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.percent_rounded,
            title: 'Commission',
            trailing: formatRupees(e.salary),
            trailingColor: c.brand,
          ),
          const SizedBox(height: 12),
          _InfoRow(
            label: 'Commission rate',
            value: rate == null
                ? '—'
                : '${rate == rate.roundToDouble() ? rate.toInt() : rate.toStringAsFixed(1)}%',
          ),
          _InfoRow(label: 'Completed services', value: '${e.commissionCount}'),
          if (e.subscriptionVisits > 0)
            _InfoRow(label: 'Subscription visits', value: '${e.subscriptionVisits}'),
          if (e.commissionBase > 0)
            _InfoRow(label: 'Value of the work', value: formatRupees(e.commissionBase)),
          Divider(height: 22, thickness: JfBrutal.border, color: c.outline),
          _InfoRow(label: 'Commission earned', value: formatRupees(e.salary), strong: true),
        ],
      ),
    );
  }
}

/// The last few incentive credits, and the way to all of them.
class IncentivesCard extends StatelessWidget {
  const IncentivesCard({super.key, required this.earnings, required this.onOpen});

  final EarningsData earnings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final items = earnings.incentiveDetails.reversed.toList(); // newest first
    return BrutalCard(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.emoji_events_outlined,
            title: 'Incentives & Bonuses',
            trailing: '+${formatRupees(earnings.incentives)}',
            trailingColor: c.success,
          ),
          const SizedBox(height: 6),
          Text(
            items.isEmpty
                ? context.l10n.text('No incentives this month')
                // A count and its noun cannot be glued together across
                // languages, so the whole sentence is one keyed string.
                : context.l10n.t(
                    items.length == 1 ? 'incentive_credits_one' : 'incentive_credits_many',
                    params: {'count': '${items.length}'},
                  ),
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          if (items.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final item in items.take(3))
              EarningLine(
                title: item.reason,
                subtitle:
                    '${formatCreditDate(item.date)} · ${context.l10n.text(incentiveTypeLabel(item.type))}',
                amount: item.amount,
                positive: true,
              ),
          ],
          const SizedBox(height: 10),
          const _OpenAll(label: 'See all · filter by date'),
        ],
      ),
    );
  }
}

/// The month's penalties: the last few, and the way to all of them.
class PenaltiesCard extends StatelessWidget {
  const PenaltiesCard({super.key, required this.earnings, required this.onOpen});

  final EarningsData earnings;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final items = [...earnings.penalties]..sort((a, b) => b.date.compareTo(a.date));
    return BrutalCard(
      onTap: items.isEmpty ? null : onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardHeader(
            icon: Icons.error_outline_rounded,
            title: 'Penalties',
            trailing: formatRupees(-earnings.penaltiesTotal),
            trailingColor: items.isEmpty ? c.textSecondary : c.danger,
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Text(
              context.l10n.text('No penalties this month 🎉'),
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            )
          else ...[
            for (final item in items.take(3))
              EarningLine(
                title: item.reason,
                subtitle: formatCreditDate(item.date),
                amount: item.amount,
                positive: false,
              ),
            const SizedBox(height: 10),
            const _OpenAll(label: 'See all penalties'),
          ],
        ],
      ),
    );
  }
}

/// One credit or deduction: what it was for, when, and how much.
class EarningLine extends StatelessWidget {
  const EarningLine({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.positive,
  });

  final String title;
  final String subtitle;
  final int amount;
  final bool positive;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final tone = positive ? c.success : c.danger;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(top: 5, right: 10),
            decoration: BoxDecoration(
              color: tone,
              shape: BoxShape.circle,
              border: Border.all(color: c.outline, width: 1.5),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: c.textPrimary,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            positive ? '+${formatRupees(amount)}' : formatRupees(-amount),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: tone),
          ),
        ],
      ),
    );
  }
}

/// Shown instead of the figures when the month could not be loaded, so an
/// error does not pass for a month of ₹0.
class EarningsLoadError extends StatelessWidget {
  const EarningsLoadError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return BrutalCard(
      color: c.dangerSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.text('Could not load your earnings.'),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: c.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            context.l10n.text('Check your internet and try again.'),
            style: TextStyle(fontSize: 12.5, color: c.textPrimary),
          ),
          const SizedBox(height: 12),
          BrutalButton(
            label: 'Try again',
            icon: Icons.refresh_rounded,
            expand: false,
            height: 44,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.trailingColor,
  });

  final IconData icon;
  final String title;
  final String trailing;
  final Color trailingColor;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: c.brandSoft,
            borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
            border: Border.all(color: c.outline, width: 2),
          ),
          child: Icon(icon, size: 18, color: c.brand),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            context.l10n.text(title),
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w900,
              color: c.textPrimary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          trailing,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: trailingColor,
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
    this.strong = false,
  });

  final String label;
  final String value;
  final String? note;
  final Color? valueColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text(label),
                  style: TextStyle(
                    fontSize: strong ? 14.5 : 13,
                    fontWeight: strong ? FontWeight.w900 : FontWeight.w600,
                    color: strong ? c.textPrimary : c.textSecondary,
                  ),
                ),
                if (note != null)
                  Text(note!, style: TextStyle(fontSize: 11, color: c.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: strong ? 16 : 14,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w800,
              color: valueColor ?? c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrutalProgress extends StatelessWidget {
  const _BrutalProgress({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Container(
      height: 12,
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.outline, width: 2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value.clamp(0.0, 1.0).toDouble(),
            heightFactor: 1,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    );
  }
}

class _OpenAll extends StatelessWidget {
  const _OpenAll({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Row(
      children: [
        Flexible(
          child: Text(
            context.l10n.text(label),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: c.brand),
          ),
        ),
        const SizedBox(width: 4),
        Icon(Icons.arrow_forward_rounded, size: 16, color: c.brand),
      ],
    );
  }
}
