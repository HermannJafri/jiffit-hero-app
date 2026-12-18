import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme.dart';
import '../../incentives/providers/incentive_provider.dart';
import '../hero_payment_single_flight.dart';
import '../models/booking_model.dart';
import '../providers/booking_provider.dart';
import '../../../core/app_language.dart';

class PaymentScreen extends ConsumerStatefulWidget {
  final int bookingId;

  const PaymentScreen({super.key, required this.bookingId});

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  final _action = HeroPaymentSingleFlight();
  bool _submitting = false;

  // The hero only reaches this screen once the after photo is up, so the
  // moment it opens is when the work finished. The booking carries no
  // completion timestamp of its own until payment closes it.
  final DateTime _completedAt = DateTime.now();

  Future<void> _confirmCash(BookingModel booking) async {
    if (_action.isInFlight) return;
    final amount = '₹${booking.amountDue.toStringAsFixed(2)}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.text('Cash received?')),
        content: Text(
          dialogContext.l10n.text(
            'Confirm only after {amount} is in your hand.',
            params: {'amount': amount},
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(dialogContext.l10n.text('Cancel')),
          ),
          ElevatedButton(
            key: const Key('confirm-cash-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(dialogContext.l10n.text('Yes, cash received')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _collectCash(booking);
  }

  Future<void> _collectCash(BookingModel booking) async {
    if (_action.isInFlight) return;
    setState(() => _submitting = true);
    try {
      final result = await _action.run(() async {
        await ref
            .read(bookingProvider.notifier)
            .completeBooking(booking.id, paymentMethod: 'CASH');
        return true;
      });
      if (result == null || !mounted) return;
      unawaited(ref.read(heroIncentiveProvider.notifier).load());
      context.go('/bookings', extra: {'defaultTab': 1, 'showCompletion': true});
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showError('Cash collection could not be confirmed.');
    }
  }

  Future<void> _continuePaidService(BookingModel booking) async {
    if (_action.isInFlight) return;
    setState(() => _submitting = true);
    try {
      final result = await _action.run(() async {
        await ref.read(bookingProvider.notifier).completeService(booking.id);
        return true;
      });
      if (result == null || !mounted) return;
      unawaited(ref.read(heroIncentiveProvider.notifier).load());
      context.go('/bookings', extra: {'defaultTab': 1, 'showCompletion': true});
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      _showError('Service completion failed.');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.text(message)), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bookings = ref.watch(bookingProvider).bookings;
    BookingModel? booking;
    for (final item in bookings) {
      if (item.id == widget.bookingId) booking = item;
    }
    if (booking == null) {
      return Scaffold(
        backgroundColor: context.jf.bg,
        body: Center(child: CircularProgressIndicator(color: context.jf.brand)),
      );
    }
    final current = booking;
    final paid = current.paymentStatus.toUpperCase() == 'PAID';

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        // A booking the customer already paid for (online or from the
        // wallet) is not a collection, and the screen must not read like one:
        // "Collect Payment" over "Amount to Collect" invited a hero to ask
        // for the money a second time.
        title: Text(context.l10n.text(paid ? 'Payment Received' : 'Collect Payment')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _AmountCard(booking: current, completedAt: _completedAt, paid: paid),
            const SizedBox(height: 24),
            if (paid) ...[
              Icon(
                Icons.check_circle,
                color: context.jf.success,
                size: 64,
              ),
              const SizedBox(height: 10),
              Text(context.l10n.text('Payment Received'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.jf.success,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.l10n.text('The customer has already paid. Do not collect any money.'),
                key: const Key('already-paid-notice'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.jf.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                key: const Key('continue-paid-service-button'),
                onPressed: _submitting
                    ? null
                    : () => _continuePaidService(current),
                child: Text(context.l10n.text('Complete job')),
              ),
            ] else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  context.l10n.text('Customer Mode of Payment'),
                  style: TextStyle(
                    color: context.jf.brand,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              // Zoho's own UPI QR, generated on the hero's phone: the customer
              // scans it straight from GPay / PhonePe. See HeroUpiCheckoutScreen.
              _QrOptionCard(
                key: const Key('upi-qr-payment-option'),
                title: 'Collect via UPI QR',
                subtitle: 'Generate a UPI QR here; the customer scans it with any UPI app.',
                icon: Icons.qr_code_scanner,
                tag: 'RECOMMENDED',
                onTap: _submitting
                    ? null
                    : () => context.push('/payment/${current.id}/upi'),
              ),
              const SizedBox(height: 16),
              // The checkout link as a QR, kept alongside until it is no
              // longer needed.
              _QrOptionCard(
                key: const Key('hosted-qr-payment-option'),
                title: 'Collect with Secure QR',
                subtitle: 'Customer scans the QR and pays instantly.',
                onTap: _submitting
                    ? null
                    : () => context.push('/payment/${current.id}/qr'),
              ),
              const SizedBox(height: 16),
              _CashOptionCard(
                key: const Key('cash-payment-option'),
                onTap: _submitting ? null : () => _confirmCash(current),
              ),
              const SizedBox(height: 16),
              const _ZohoOnlyNotice(),
            ],
          ],
        ),
      ),
    );
  }
}

/// The indigo block at the top: what to collect, and for which job.
class _AmountCard extends StatelessWidget {
  final BookingModel booking;
  final DateTime completedAt;

  /// The customer has already paid, so the figure is what they paid, not
  /// what the hero is to collect.
  final bool paid;

  const _AmountCard({
    required this.booking,
    required this.completedAt,
    required this.paid,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        color: context.jf.brandFill,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -44,
              top: -48,
              child: CustomPaint(
                size: const Size(120, 116),
                painter: _SparklePainter(
                  Colors.white.withValues(alpha: 0.14),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: kSqueakyBlue.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check, size: 13, color: Color(0xFFB6DAFF)),
                      const SizedBox(width: 5),
                      Text(
                        l10n.text('Service completed'),
                        style: const TextStyle(
                          color: Color(0xFFB6DAFF),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.text(paid ? 'Paid by customer' : 'Amount to Collect'),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 14,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    // Unpaid: only what is left after an advance, never the
                    // whole bill — the customer must not be asked twice.
                    '₹${(paid ? booking.payableTotal : booking.amountDue).toStringAsFixed(2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 46,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.9,
                      height: 1.05,
                    ),
                  ),
                ),
                if (booking.advancePaid > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      l10n.text(
                        '{amount} paid in advance · bill {bill}',
                        params: {
                          'amount': '₹${booking.advancePaid.toStringAsFixed(2)}',
                          'bill': '₹${booking.payableTotal.toStringAsFixed(2)}',
                        },
                      ),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                const _DashedRule(),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Detail(
                        label: l10n.text('Booking ID'),
                        value: booking.bookingNo,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Detail(
                        label: l10n.text('Service'),
                        value: booking.serviceLabel,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Detail(
                        label: l10n.text('Customer'),
                        value: booking.customerName.trim().isEmpty
                            ? '—'
                            : booking.customerName,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Detail(
                        label: l10n.text('Completed at'),
                        value: DateFormat('d MMM, h:mm a').format(completedAt),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  final String label;
  final String value;

  const _Detail({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.65),
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const dash = 5.0;
        const gap = 4.0;
        final count = (constraints.maxWidth / (dash + gap)).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: dash,
              height: 1,
              color: Colors.white.withValues(alpha: 0.28),
            ),
          ),
        );
      },
    );
  }
}

/// The four-pointed Jiffit sparkle from the brand mark.
class _SparklePainter extends CustomPainter {
  final Color color;

  const _SparklePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // Traced from the 291.2 × 281 brand path, scaled to [size].
    final sx = size.width / 291.2;
    final sy = size.height / 281;
    final path = Path()
      ..moveTo(22.6 * sx, 152.8 * sy)
      ..cubicTo(69.8 * sx, 177.9 * sy, 108.5 * sx, 215.4 * sy, 134.4 * sx, 261.4 * sy)
      ..lineTo(145.5 * sx, 281 * sy)
      ..lineTo(157.5 * sx, 261.4 * sy)
      ..cubicTo(183.1 * sx, 215.4 * sy, 221.6 * sx, 177.6 * sy, 268.7 * sx, 152.3 * sy)
      ..lineTo(291.2 * sx, 140.2 * sy)
      ..lineTo(268.6 * sx, 128.2 * sy)
      ..cubicTo(221.4 * sx, 103.1 * sy, 182.7 * sx, 65.6 * sy, 156.8 * sx, 19.6 * sy)
      ..lineTo(145.7 * sx, 0)
      ..lineTo(133.8 * sx, 19.6 * sy)
      ..cubicTo(108.1 * sx, 65.7 * sy, 69.6 * sx, 103.4 * sy, 22.5 * sx, 128.7 * sy)
      ..lineTo(0, 140.8 * sy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) => oldDelegate.color != color;
}

/// The recommended option: Sunny Day outline, a solid shadow, and a tag.
class _QrOptionCard extends StatelessWidget {
  final VoidCallback? onTap;
  final String title;
  final String subtitle;
  final IconData icon;

  /// The tag above the card; null for none.
  final String? tag;

  const _QrOptionCard({
    super.key,
    required this.onTap,
    required this.title,
    required this.subtitle,
    this.icon = Icons.qr_code_2,
    this.tag,
  });

  @override
  Widget build(BuildContext context) {
    final jf = context.jf;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          decoration: BoxDecoration(
            color: jf.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: jf.highlight, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: jf.highlight.withValues(alpha: 0.35),
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(18),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    _OptionIcon(
                      background: jf.brandFill,
                      icon: icon,
                      iconColor: jf.highlight,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _OptionText(
                        title: context.l10n.text(title),
                        subtitle: context.l10n.text(subtitle),
                        titleColor: jf.brand,
                        titleWeight: FontWeight.w900,
                      ),
                    ),
                    Icon(Icons.chevron_right, color: jf.brand, size: 26),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (tag != null)
        Positioned(
          top: -11,
          left: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: jf.highlight,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              context.l10n.text(tag!),
              style: const TextStyle(
                color: kCleanDigo,
                fontSize: 11.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CashOptionCard extends StatelessWidget {
  final VoidCallback? onTap;

  const _CashOptionCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final jf = context.jf;
    return Material(
      color: jf.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: jf.textSecondary.withValues(alpha: 0.25),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _OptionIcon(
                background: jf.surfaceAlt,
                icon: Icons.payments_outlined,
                iconColor: jf.brand,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _OptionText(
                  title: context.l10n.text('Cash on Service'),
                  subtitle:
                      context.l10n.text('Confirm only after collecting the cash.'),
                  titleColor: jf.textPrimary,
                  titleWeight: FontWeight.w700,
                ),
              ),
              Icon(Icons.chevron_right, color: jf.textSecondary, size: 26),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionIcon extends StatelessWidget {
  final Color background;
  final IconData icon;
  final Color iconColor;

  const _OptionIcon({
    required this.background,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: iconColor, size: 28),
    );
  }
}

class _OptionText extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color titleColor;
  final FontWeight titleWeight;

  const _OptionText({
    required this.title,
    required this.subtitle,
    required this.titleColor,
    required this.titleWeight,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: titleColor,
            fontSize: 17,
            fontWeight: titleWeight,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(color: context.jf.textSecondary, fontSize: 13.5),
        ),
      ],
    );
  }
}

class _ZohoOnlyNotice extends StatelessWidget {
  const _ZohoOnlyNotice();

  @override
  Widget build(BuildContext context) {
    final jf = context.jf;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: jf.warningSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: jf.warning.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.verified_user_outlined, color: jf.warning, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  color: jf.textPrimary,
                  fontSize: 13,
                  height: 1.45,
                ),
                children: [
                  TextSpan(
                    text: context.l10n
                        .text('Online payment is confirmed only by Zoho.'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' '),
                  TextSpan(
                    text: context.l10n.text(
                      "Never accept a customer's screenshot as proof.",
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
