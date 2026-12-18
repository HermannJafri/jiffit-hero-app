import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme.dart';
import '../../incentives/providers/incentive_provider.dart';
import '../hero_payment_single_flight.dart';
import '../models/hero_payment_collection.dart';
import '../providers/booking_provider.dart';
import '../widgets/payment_done_view.dart';
import '../../../core/app_language.dart';

class HeroPaymentQRCodeScreen extends ConsumerStatefulWidget {
  final int bookingId;

  const HeroPaymentQRCodeScreen({super.key, required this.bookingId});

  @override
  ConsumerState<HeroPaymentQRCodeScreen> createState() =>
      _HeroPaymentQRCodeScreenState();
}

class _HeroPaymentQRCodeScreenState
    extends ConsumerState<HeroPaymentQRCodeScreen> {
  final _session = HeroPaymentQrSession();
  final _action = HeroPaymentSingleFlight();
  HeroPaymentCollection? _payment;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_createOrReuseLink);
  }

  @override
  void dispose() {
    _session.clear();
    super.dispose();
  }

  Future<void> _createOrReuseLink() async {
    try {
      final result = await _action.run(
        () => ref
            .read(bookingProvider.notifier)
            .createHeroPaymentLink(widget.bookingId),
      );
      if (result == null || !mounted) return;
      final accepted = result.isPaid || _session.setFrom(result);
      setState(() {
        _payment = result;
        _loading = false;
        _error = accepted ? null : 'Secure checkout is unavailable. Try again.';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Unable to create secure checkout. Try again.';
        });
      }
    }
  }

  Future<void> _refresh() async {
    if (_action.isInFlight) return;
    setState(() => _loading = true);
    try {
      final result = await _action.run(
        () => ref
            .read(bookingProvider.notifier)
            .refreshHeroPaymentStatus(widget.bookingId),
      );
      if (result == null || !mounted) return;
      if (result.isPaid || result.retryAllowed) {
        _session.clear();
      } else if (result.trustedCheckoutUrl != null) {
        _session.setFrom(result);
      }
      setState(() {
        _payment = result;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not refresh payment status.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _retry() async {
    if (_action.isInFlight) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _createOrReuseLink();
  }

  Future<void> _continueService() async {
    if (_action.isInFlight) return;
    setState(() => _loading = true);
    try {
      final completed = await _action.run(() async {
        await ref
            .read(bookingProvider.notifier)
            .completeService(widget.bookingId);
        return true;
      });
      if (completed == null || !mounted) return;
      unawaited(ref.read(heroIncentiveProvider.notifier).load());
      context.go('/bookings', extra: {'defaultTab': 1, 'showCompletion': true});
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Payment is verified, but service completion failed.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final payment = _payment;
    final checkoutUrl = _session.checkoutUrl;
    final paid = payment?.isPaid ?? false;

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        title: Text(context.l10n.text('Secure QR Payment')),
      ),
      body: SafeArea(
        // Paid: the animated tick, which completes the job and goes home.
        child: paid
            ? PaymentDoneView(bookingId: widget.bookingId, amount: payment?.amount)
            : ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (_loading && payment == null)
              Padding(
                padding: EdgeInsets.only(top: 120),
                child: Center(child: CircularProgressIndicator(color: context.jf.brand)),
              )
            else ...[
              Text(
                'Booking ${payment?.bookingNumber ?? widget.bookingId}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.jf.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(context.l10n.text('${payment?.currency ?? 'INR'} ${payment?.amount.toStringAsFixed(2) ?? '--'}'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.jf.textPrimary,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 24),
              if (paid)
                const _PaymentReceived()
              else if (checkoutUrl != null)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: context.jf.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: context.jf.divider),
                  ),
                  child: Column(
                    children: [
                      Text(context.l10n.text('Ask customer to scan and pay'),
                        style: TextStyle(
                          color: context.jf.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 18),
                      QrImageView(
                        key: const Key('zoho-hosted-checkout-qr'),
                        data: checkoutUrl,
                        semanticsLabel: 'Zoho hosted checkout QR',
                        version: QrVersions.auto,
                        errorCorrectionLevel: QrErrorCorrectLevel.M,
                        size: 250,
                      ),
                      const SizedBox(height: 16),
                      Text(context.l10n.text('Waiting for Payment'),
                        style: TextStyle(
                          color: context.jf.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(context.l10n.text('The customer can choose UPI or Card on Zoho hosted checkout.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.jf.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
              const SizedBox(height: 24),
              if (paid)
                ElevatedButton(
                  key: const Key('continue-service-button'),
                  onPressed: _loading ? null : _continueService,
                  child: Text(context.l10n.text('Complete job')),
                )
              else if (checkoutUrl != null)
                ElevatedButton.icon(
                  key: const Key('refresh-payment-status-button'),
                  onPressed: _loading ? null : _refresh,
                  icon: _loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: Text(context.l10n.text('Refresh Payment Status')),
                )
              else
                ElevatedButton(
                  key: const Key('retry-payment-link-button'),
                  onPressed: _loading ? null : _retry,
                  child: Text(context.l10n.text('Retry Secure QR')),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PaymentReceived extends StatelessWidget {
  const _PaymentReceived();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: context.jf.successSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(Icons.check_circle, color: context.jf.success, size: 64),
          SizedBox(height: 12),
          Text(context.l10n.text('Payment Received'),
            style: TextStyle(
              color: context.jf.success,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}
