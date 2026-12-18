import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

import '../../../core/app_language.dart';
import '../../../core/otp_error_message.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/brutal.dart';
import '../../../shared/widgets/jf_wordmark.dart';
import '../../onboarding/providers/onboarding_provider.dart';
import '../models/hero_auth_outcome.dart';
import '../otp_verification_single_flight.dart';
import '../providers/auth_provider.dart';

enum _Step { phone, otp }

/// Sign in and sign up on one screen.
///
/// A hero used to meet three: a welcome page whose two buttons went to the same
/// place, then the number, then the code. The two buttons were the tell — the
/// app cannot know whether a number belongs to a new applicant or a working
/// hero until the code comes back, so asking the question up front only ever
/// added a tap. Now the number and the code are two states of one sheet, and
/// where a hero lands afterwards is decided by [heroAuthDestination] from the
/// server's answer, exactly as before.
///
/// The auth work underneath is unchanged: the same sendOtp/verifyOtp calls, the
/// same single-flight guard against a double submit, the same resend cooldown
/// that honours a rate limit's retryAfter, the same blocked-account redirect.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _phoneCtrl = TextEditingController();
  final _phoneFocus = FocusNode();
  final _referralCtrl = TextEditingController();
  final _verification = OtpVerificationSingleFlight();

  final _termsRecognizer = TapGestureRecognizer();
  final _privacyRecognizer = TapGestureRecognizer();

  _Step _step = _Step.phone;
  String _otp = '';
  bool _agreed = false;
  bool _showReferral = false;
  bool _sending = false;
  bool _verifying = false;
  bool _resending = false;
  int _seconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _termsRecognizer.onTap = () => context.push('/terms');
    _privacyRecognizer.onTap = () => context.push('/privacy');
    _phoneCtrl.addListener(_refresh);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phoneCtrl.removeListener(_refresh);
    _phoneCtrl.dispose();
    _phoneFocus.dispose();
    _referralCtrl.dispose();
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _startTimer([int seconds = 30]) {
    _timer?.cancel();
    if (mounted) setState(() => _seconds = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _seconds == 0) {
        t.cancel();
      } else {
        setState(() => _seconds--);
      }
    });
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.text(message))),
    );
  }

  bool get _canSend =>
      _phoneCtrl.text.trim().length == 10 && _agreed && !_sending;

  Future<void> _sendOtp() async {
    if (_sending) return;
    final l10n = context.l10n;
    final phone = _phoneCtrl.text.trim();
    if (!isValidIndianMobile(phone)) {
      _snack(l10n.text('Enter a valid 10-digit mobile number'));
      return;
    }
    if (!_agreed) {
      _snack(l10n.text('Please accept the Terms & Conditions'));
      return;
    }

    // The code is entered on a hero's behalf only after they have typed it, so
    // the referral is recorded here rather than on verify — a hero who backs
    // out at the code step has still told us who sent them.
    final referral = _referralCtrl.text.trim();
    final onboarding = ref.read(onboardingProvider.notifier);
    if (referral.isNotEmpty) {
      onboarding.setReferralCode(referral);
    } else {
      onboarding.clearReferralCode();
    }

    setState(() => _sending = true);
    try {
      await ref.read(authProvider.notifier).sendOtp(phone);
      if (!mounted) return;
      setState(() {
        _otp = '';
        _step = _Step.otp;
      });
      // No countdown: a hero can ask for a new code straight away.
    } catch (e) {
      if (mounted) _snack(otpErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verify() async {
    if (_otp.length != 6 ||
        _verification.isInFlight ||
        _verification.hasSucceeded) {
      return;
    }
    setState(() => _verifying = true);
    HeroAuthOutcome? outcome;
    try {
      await _verification.submit(
        verify: () async {
          final referralCode = ref.read(onboardingProvider).referralCode;
          outcome = await ref
              .read(authProvider.notifier)
              .verifyOtp(
                _phoneCtrl.text.trim(),
                _otp,
                referralCode: referralCode,
              );
        },
        onSuccess: () {
          if (mounted) context.go(heroAuthDestination(outcome!));
        },
      );
    } catch (e) {
      if (!mounted) return;
      if (isBlockedHeroAuthError(e)) {
        context.go('/access-blocked', extra: heroAuthErrorCode(e));
        return;
      }
      final retry = otpRetryAfterSeconds(e);
      if (retry != null) _startTimer(retry);
      _snack(otpErrorMessage(e));
      setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    if (_resending) return;
    setState(() => _resending = true);
    try {
      await ref.read(authProvider.notifier).sendOtp(_phoneCtrl.text.trim());
    } catch (e) {
      if (mounted) {
        final retry = otpRetryAfterSeconds(e);
        if (retry != null) _startTimer(retry);
        _snack(otpErrorMessage(e));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _backToPhone() {
    _timer?.cancel();
    setState(() {
      _step = _Step.phone;
      _otp = '';
      _verifying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.jf;

    return Scaffold(
      backgroundColor: c.bg,
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: const _Banner(),
                ),
              ),
            ),
          ),
          _Sheet(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOut,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, 0.05),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: switch (_step) {
                _Step.phone => _phoneStep(),
                _Step.otp => _otpStep(),
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Step 1: the number ─────────────────────────────────────────────────────

  Widget _phoneStep() {
    final c = context.jf;
    final l10n = context.l10n;

    return Column(
      key: const ValueKey(_Step.phone),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.text('Log in or sign up'),
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.1,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.text('We\'ll send a 6-digit OTP to verify your number'),
          style: TextStyle(fontSize: 13.5, color: c.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 18),
        _PhoneField(
          controller: _phoneCtrl,
          focusNode: _phoneFocus,
          enabled: !_sending,
          onSubmitted: _canSend ? _sendOtp : null,
        ),
        const SizedBox(height: 14),
        BrutalButton(
          label: 'Send OTP',
          busy: _sending,
          onPressed: _canSend ? _sendOtp : null,
        ),
        const SizedBox(height: 12),
        _ReferralField(
          controller: _referralCtrl,
          expanded: _showReferral,
          onToggle: () => setState(() => _showReferral = !_showReferral),
        ),
        const SizedBox(height: 12),
        _TermsCheckbox(
          value: _agreed,
          onChanged: (v) => setState(() => _agreed = v),
          terms: _termsRecognizer,
          privacy: _privacyRecognizer,
        ),
      ],
    );
  }

  // ── Step 2: the code ───────────────────────────────────────────────────────

  Widget _otpStep() {
    final c = context.jf;
    final l10n = context.l10n;
    final devOtp = ref.watch(authProvider).devOtp;

    return Column(
      key: const ValueKey(_Step.otp),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _verifying ? null : _backToPhone,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.arrow_back, size: 16, color: c.textSecondary),
                const SizedBox(width: 6),
                Text(
                  l10n.text('Change number'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(
          l10n.text('Verify your number'),
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.1,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.t('enter_otp_phone', params: {'phone': _phoneCtrl.text.trim()}),
          style: TextStyle(fontSize: 13.5, color: c.textSecondary, height: 1.4),
        ),
        if (devOtp != null) ...[
          const SizedBox(height: 14),
          _DevOtpBanner(otp: devOtp),
        ],
        const SizedBox(height: 16),
        PinCodeTextField(
          appContext: context,
          length: 6,
          autoFocus: true,
          keyboardType: TextInputType.number,
          animationType: AnimationType.fade,
          enableActiveFill: true,
          textStyle: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: c.textPrimary,
          ),
          pinTheme: PinTheme(
            shape: PinCodeFieldShape.box,
            borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
            fieldHeight: 52,
            fieldWidth: 44,
            borderWidth: JfBrutal.border,
            // The fill has to be a surface, not white: a white cell on a dark
            // page carries the typed digit in near-white ink onto near-white.
            activeFillColor: c.surface,
            selectedFillColor: c.surface,
            inactiveFillColor: c.surface,
            activeColor: c.outline,
            selectedColor: c.brand,
            inactiveColor: c.outline,
          ),
          onChanged: (value) => setState(() => _otp = value),
          onCompleted: (_) => _verify(),
        ),
        const SizedBox(height: 14),
        // No Verify button: the field submits itself on the sixth digit, and a
        // button beside it only invites a second submit of the same code.
        if (_verifying)
          Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: c.brand),
            ),
          )
        else
          Center(
          child: _seconds > 0
              ? Text(
                  l10n.t(
                    'resend_otp_wait',
                    params: {'wait': formatOtpWait(_seconds)},
                  ),
                  style: TextStyle(fontSize: 13, color: c.textSecondary),
                )
              : TextButton(
                  onPressed: _resending ? null : _resend,
                  child: Text(
                    l10n.text('Resend OTP'),
                    style: TextStyle(
                      fontSize: 13,
                      color: c.brand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

// ── Pieces ───────────────────────────────────────────────────────────────────

/// The half of the screen above the sheet: the mark, and who this app is for.
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const JfWordmark(height: 44),
        const SizedBox(height: 10),
        BrutalChip(
          label: 'HERO APP',
          color: c.highlight,
          foreground: const Color(0xFF141018),
        ),
        const SizedBox(height: 26),
        Text(
          l10n.text('Work near home.\nGet paid on time.'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w900,
            height: 1.15,
            letterSpacing: -0.5,
            color: c.textPrimary,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.text(
            'Join thousands of heroes providing quality home services across India.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.5, color: c.textSecondary),
        ),
      ],
    );
  }
}

/// The panel the whole flow happens inside.
///
/// Outlined along its top edge only, so it reads as a block slid up over the
/// page rather than a card floating on it.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.outline, width: JfBrutal.borderStrong)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            22,
            22,
            22,
            22 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        border: Border.all(color: c.outline, width: JfBrutal.border),
        boxShadow: [BoxShadow(color: c.hardShadow, offset: JfBrutal.shadow)],
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '+91',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
          ),
          Container(width: JfBrutal.border, height: 30, color: c.outline),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              autofocus: true,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmitted?.call(),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
                color: c.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: '98765 43210',
                hintStyle: TextStyle(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 1.5,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Behind a link, because most heroes have no code and the layout should not
/// carry an empty box for the few who do.
class _ReferralField extends StatelessWidget {
  const _ReferralField({
    required this.controller,
    required this.expanded,
    required this.onToggle,
  });

  final TextEditingController controller;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final l10n = context.l10n;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onToggle,
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.card_giftcard, size: 17, color: c.brand),
              const SizedBox(width: 6),
              Text(
                l10n.text(
                  expanded ? 'Remove referral code' : 'Have a referral code?',
                ),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.brand,
                ),
              ),
            ],
          ),
        ),
        if (expanded) ...[
          const SizedBox(height: 10),
          TextField(
            controller: controller,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
              color: c.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: l10n.text('Enter referral code'),
            ),
          ),
        ],
      ],
    );
  }
}

class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({
    required this.value,
    required this.onChanged,
    required this.terms,
    required this.privacy,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final TapGestureRecognizer terms;
  final TapGestureRecognizer privacy;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final l10n = context.l10n;

    return GestureDetector(
      onTap: () => onChanged(!value),
      behavior: HitTestBehavior.opaque,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(top: 1),
            decoration: BoxDecoration(
              color: value ? c.brandFill : c.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.outline, width: JfBrutal.border),
            ),
            child: value
                ? const Icon(Icons.check, size: 15, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: l10n.text('I agree to the '),
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: c.textSecondary,
                ),
                children: [
                  TextSpan(
                    text: l10n.text('Terms of Service'),
                    style: TextStyle(
                      color: c.brand,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: c.brand,
                    ),
                    recognizer: terms,
                  ),
                  TextSpan(text: l10n.text(' and ')),
                  TextSpan(
                    text: l10n.text('Privacy Policy'),
                    style: TextStyle(
                      color: c.brand,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: c.brand,
                    ),
                    recognizer: privacy,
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

/// Only rendered when the backend hands back an OTP, which it does outside
/// production so a build can be driven without a live SMS.
class _DevOtpBanner extends StatelessWidget {
  const _DevOtpBanner({required this.otp});

  final String otp;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return BrutalCard(
      color: c.highlight,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      offset: Offset.zero,
      child: Row(
        children: [
          const Text('🔑', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text('DEV MODE — Your OTP'),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF141018),
                ),
              ),
              Text(
                otp,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  color: Color(0xFF141018),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
