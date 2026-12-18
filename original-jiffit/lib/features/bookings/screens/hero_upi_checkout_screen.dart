import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/app_language.dart';
import '../../../core/theme.dart';
import '../hero_payment_single_flight.dart';
import '../models/hero_payment_collection.dart';
import '../providers/booking_provider.dart';
import '../widgets/payment_done_view.dart';

/// Collect online with Zoho's own UPI QR, on the hero's phone.
///
/// The Secure QR screen shows a QR of the checkout *link*: the customer has to
/// scan it with the camera, open the page and then pay. Here the same Zoho
/// checkout opens inside the app, the hero taps UPI → "Pay using UPI QR Code"
/// → Generate QR, and the customer scans that with GPay, PhonePe or any UPI
/// app — one step for them.
///
/// It is the hero's phone, so the page's own "GPay / PhonePe" buttons must
/// not open the hero's UPI app (the hero would be the one paying). Any link
/// that leaves the web — upi://, intent://, an app scheme — is stopped here and
/// the hero is told to use the QR instead; the page stays as it was.
///
/// Nothing on this screen can lose the payment. A QR that expired, a payment
/// the page cancelled, or a detour into a UPI app: "Generate again" asks the
/// server for the checkout, which hands back the same one while it is still
/// open and a fresh one once it is over. The booking is Cash on Service, so a
/// cancelled online attempt never cancels it — cash stays available.
///
/// Paid means paid by Zoho: the screen polls the server, which reconciles
/// with Zoho, and only then offers Complete job.
class HeroUpiCheckoutScreen extends ConsumerStatefulWidget {
  final int bookingId;

  const HeroUpiCheckoutScreen({super.key, required this.bookingId});

  @override
  ConsumerState<HeroUpiCheckoutScreen> createState() =>
      _HeroUpiCheckoutScreenState();
}

class _HeroUpiCheckoutScreenState extends ConsumerState<HeroUpiCheckoutScreen> {
  final _action = HeroPaymentSingleFlight();
  late final WebViewController _controller;
  HeroPaymentCollection? _payment;
  String? _checkoutUrl;
  String? _error;
  bool _loading = true;
  bool _paid = false;
  int _progress = 0;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (value) {
            if (mounted) setState(() => _progress = value);
          },
          // The checkout opens on UPI alone (the server asks Zoho for that);
          // this taps "Pay using UPI QR Code" and "Generate QR" for the hero,
          // so the QR is on screen without them. Best effort: if Zoho changes
          // its page, nothing is clicked and the hero taps as before.
          onPageFinished: (_) {
            unawaited(
              _controller.runJavaScript(_autoQrScript).catchError((_) {}),
            );
          },
          onNavigationRequest: (request) {
            final scheme = Uri.tryParse(request.url)?.scheme.toLowerCase();
            if (scheme == 'https' || scheme == 'http' || scheme == 'about') {
              return NavigationDecision.navigate;
            }
            // upi://, intent://, tez://, phonepe://… — a UPI app on the
            // hero's own phone. Never opened; the page stays put.
            _warnUseQr();
            return NavigationDecision.prevent;
          },
        ),
      );
    scheduleMicrotask(_open);
    // Zoho confirms to the server; the server is asked every few seconds so
    // the screen turns paid on its own once the customer has paid.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _checkPaid());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _warnUseQr() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 5),
          content: Text(
            context.l10n.text(
              'UPI apps do not open on your phone. Tap "Pay using UPI QR Code", then Generate QR, and let the customer scan it.',
            ),
          ),
        ),
      );
  }

  /// Gets the checkout — the one still open, or a fresh one — and loads it.
  Future<void> _open() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _action.run(() async {
        final notifier = ref.read(bookingProvider.notifier);
        // First ask where the last attempt stands, so an expired or cancelled
        // one is known to be over and a new one is made below.
        try {
          final status = await notifier.refreshHeroPaymentStatus(widget.bookingId);
          if (status.isPaid) return status;
        } catch (_) {
          // No attempt yet, or the check failed: creating one below is right
          // either way.
        }
        return notifier.createHeroPaymentLink(widget.bookingId);
      });
      if (result == null || !mounted) return;
      if (result.isPaid) {
        _markPaid(result);
        return;
      }
      final url = result.trustedCheckoutUrl;
      if (url == null) {
        setState(() {
          _loading = false;
          _error = 'Secure checkout is unavailable. Try again.';
        });
        return;
      }
      setState(() {
        _payment = result;
        _checkoutUrl = url;
        _loading = false;
      });
      await _controller.loadRequest(Uri.parse(url));
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Unable to open secure checkout. Try again.';
        });
      }
    }
  }

  Future<void> _checkPaid({bool manual = false}) async {
    if (_paid || _action.isInFlight) return;
    try {
      final result = await ref
          .read(bookingProvider.notifier)
          .refreshHeroPaymentStatus(widget.bookingId);
      if (!mounted) return;
      if (result.isPaid) {
        _markPaid(result);
      } else if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.text('Payment not received yet.'))),
        );
      }
    } catch (_) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.text('Could not refresh payment status.'))),
        );
      }
    }
  }

  /// Clicks through Zoho's checkout to its UPI QR, by the words on the
  /// buttons. Each step is tried for up to ~25 s as the page renders; the GPay
  /// and PhonePe buttons are never touched (they would open the hero's own app).
  static const _autoQrScript = r'''
(function () {
  if (window.__jiffitAutoQr) return;
  window.__jiffitAutoQr = true;
  var steps = [/^\s*upi\s*$/i, /upi\s*qr/i, /generate\s*qr|generate/i];
  var done = [false, false, false];
  var avoid = /gpay|google\s*pay|phonepe|paytm|bhim|amazon/i;
  function visible(el) {
    var r = el.getBoundingClientRect();
    return r.width > 0 && r.height > 0 && window.getComputedStyle(el).visibility !== 'hidden';
  }
  function find(rx) {
    var nodes = document.querySelectorAll('button, a, [role="button"], [role="tab"], label, li, div, span');
    var best = null;
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var text = (el.innerText || '').trim();
      if (!text || text.length > 60 || !rx.test(text) || avoid.test(text) || !visible(el)) continue;
      if (!best || el.contains(best) === false && best.contains(el)) best = el;
    }
    return best;
  }
  var tries = 0;
  var timer = setInterval(function () {
    tries++;
    for (var s = 0; s < steps.length; s++) {
      if (done[s]) continue;
      var el = find(steps[s]);
      if (el) { el.click(); done[s] = true; }
      break;
    }
    if (done[2] || tries > 50 || document.querySelector('canvas, img[src*="qr" i]') && done[1]) clearInterval(timer);
  }, 500);
})();
''';

  void _markPaid(HeroPaymentCollection result) {
    _poll?.cancel();
    setState(() {
      _payment = result;
      _paid = true;
      _loading = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final amount = _payment?.amount;
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        title: Text(context.l10n.text('Collect via UPI QR')),
        actions: [
          if (!_paid)
            IconButton(
              tooltip: context.l10n.text('Check payment'),
              icon: const Icon(Icons.refresh),
              onPressed: () => _checkPaid(manual: true),
            ),
        ],
      ),
      body: SafeArea(
        child: _paid
            ? PaymentDoneView(bookingId: widget.bookingId, amount: amount)
            : Column(
                children: [
                  _HowToBanner(amount: amount),
                  if (_loading || (_checkoutUrl != null && _progress < 100))
                    LinearProgressIndicator(
                      value: _loading ? null : _progress / 100,
                      minHeight: 3,
                    ),
                  Expanded(
                    child: _error != null && _checkoutUrl == null
                        ? _ErrorView(message: _error!, onRetry: _open)
                        : _checkoutUrl == null
                        ? const SizedBox.shrink()
                        : WebViewWidget(controller: _controller),
                  ),
                  _BottomBar(
                    busy: _loading,
                    onRegenerate: _open,
                    onCheck: () => _checkPaid(manual: true),
                  ),
                ],
              ),
      ),
    );
  }
}

class _HowToBanner extends StatelessWidget {
  final double? amount;
  const _HowToBanner({required this.amount});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      color: context.jf.brandSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (amount != null)
            Text(
              '${context.l10n.text('Collect')} ₹${amount!.toStringAsFixed(0)}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: context.jf.textPrimary,
              ),
            ),
          const SizedBox(height: 2),
          Text(
            context.l10n.text(
              'The QR opens by itself. If it does not: tap "Pay using UPI QR Code" → Generate QR. The customer scans it with any UPI app. Do not tap GPay / PhonePe here.',
            ),
            style: TextStyle(fontSize: 12.5, color: context.jf.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final bool busy;
  final VoidCallback onRegenerate;
  final VoidCallback onCheck;

  const _BottomBar({
    required this.busy,
    required this.onRegenerate,
    required this.onCheck,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: context.jf.surface,
        border: Border(top: BorderSide(color: context.jf.divider)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              key: const Key('upi-regenerate-button'),
              onPressed: busy ? null : onRegenerate,
              icon: const Icon(Icons.qr_code_2),
              label: Text(context.l10n.text('Start again')),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ElevatedButton.icon(
              key: const Key('upi-check-payment-button'),
              onPressed: busy ? null : onCheck,
              icon: const Icon(Icons.verified_outlined),
              label: Text(context.l10n.text('Check payment')),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: context.jf.danger),
            const SizedBox(height: 12),
            Text(
              context.l10n.text(message),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jf.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              child: Text(context.l10n.text('Try again')),
            ),
          ],
        ),
      ),
    );
  }
}
