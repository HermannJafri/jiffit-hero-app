import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../profile/screens/personal_financial_screen.dart';
import '../../../core/app_language.dart';

class PendingScreen extends ConsumerStatefulWidget {
  const PendingScreen({super.key});

  @override
  ConsumerState<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends ConsumerState<PendingScreen> {
  Timer? _poll;
  bool _detailsDone = false;

  @override
  void initState() {
    super.initState();
    _loadDetailsFlag();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) async {
      await ref.read(authProvider.notifier).refreshHero();
      final hero = ref.read(authProvider).hero;
      if (!mounted) return;
      if (hero != null && hero.isVerified) {
        context.go('/success');
      } else if (hero != null && hero.isRejected) {
        setState(() {});
      }
    });
  }

  Future<void> _loadDetailsFlag() async {
    final hero = ref.read(authProvider).hero;
    if (hero == null) return;
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool(personalFinancialDoneKey(hero.id)) ?? false;
    if (mounted) setState(() => _detailsDone = done);
  }

  // Opens the personal & financial form; refreshes the completion flag on return.
  Future<void> _openDetails() async {
    await context.push('/onboarding/details');
    await _loadDetailsFlag();
  }

  Future<void> _checkStatus() async {
    await ref.read(authProvider.notifier).refreshHero();
    final hero = ref.read(authProvider).hero;
    if (!mounted) return;
    if (hero != null && hero.isVerified) {
      context.go('/success');
    } else if (hero != null && hero.isRejected) {
      setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text("Still pending — we'll notify you when approved."))),
      );
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hero = ref.watch(authProvider).hero;
    final isRejected = hero?.isRejected ?? false;
    // The server is the authority on whether anything is still missing; the
    // stored flag only remembers that this phone opened the form once.
    final detailsComplete =
        ref.watch(authProvider).outcome?.detailsComplete ?? _detailsDone;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: isRejected
              ? _RejectedContent(hero: hero, onRefresh: _checkStatus)
              : _PendingContent(
                  hero: hero,
                  onCheckStatus: _checkStatus,
                  detailsDone: detailsComplete,
                  onOpenDetails: _openDetails,
                ),
        ),
      ),
    );
  }
}

// ─── Pending Content ──────────────────────────────────────────────────────────

class _PendingContent extends StatelessWidget {
  final dynamic hero;
  final VoidCallback onCheckStatus;
  final bool detailsDone;
  final VoidCallback onOpenDetails;
  const _PendingContent({
    required this.hero,
    required this.onCheckStatus,
    required this.detailsDone,
    required this.onOpenDetails,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Text(context.l10n.text('Almost There!'),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1A1A2E)),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(context.l10n.text('Complete these steps to get started'),
            style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
          ),
        ),
        const SizedBox(height: 20),

        // ── Onboarding step tracker ─────────────────────────────────────
        _OnboardingSteps(
          detailsDone: detailsDone,
          onOpenDetails: onOpenDetails,
        ),

        const SizedBox(height: 16),

        // Hub / Visit details card
        if (hero?.hubName != null) ...[
          _SectionTitle('Scheduled Visit'),
          _Card(
            child: Column(children: [
              _InfoRow(
                icon: Icons.calendar_today_outlined,
                iconColor: const Color(0xFF8B5CF6),
                label: 'Hub',
                value: hero!.hubName!,
              ),
              if (hero.hubAddress != null) ...[
                const Divider(height: 20),
                _InfoRow(
                  icon: Icons.location_on_outlined,
                  iconColor: const Color(0xFF3B82F6),
                  label: 'Address',
                  value: hero.hubAddress!,
                ),
              ],
              if (hero.city != null) ...[
                const Divider(height: 20),
                _InfoRow(
                  icon: Icons.location_city_outlined,
                  iconColor: const Color(0xFF06B6D4),
                  label: 'City',
                  value: hero.city!,
                ),
              ],
              if (hero.hubLat != null && hero.hubLng != null) ...[
                const Divider(height: 20),
                _MapActions(
                  lat: hero.hubLat!,
                  lng: hero.hubLng!,
                  hubName: hero.hubName!,
                  hubAddress: hero.hubAddress,
                ),
              ],
            ]),
          ),
          const SizedBox(height: 16),
        ],

        // Required documents
        _SectionTitle('Required Documents'),
        _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.l10n.text('Please bring the following documents for your visit:'),
              style: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
            ),
            const SizedBox(height: 14),
            _DocItem(label: 'Aadhaar Card', required: true),
            _DocItem(label: 'PAN Card', required: true),
            // Offered to heroes who ride; optional — not everyone has one.
            if (hero?.needsDrivingLicence == true)
              _DocItem(label: 'Driving Licence', required: false),
            _DocItem(label: 'Bank Account Details', required: true),
            _DocItem(label: 'Recent Passport Size Photo', required: true),
            _DocItem(label: 'Address Proof', required: true),
            _DocItem(label: 'Educational Certificates', required: false),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.jf.warningSoft,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: context.jf.outline, width: JfBrutal.border),
              ),
              child: Text(context.l10n.text('Note: Please carry original documents along with one photocopy of each.'),
                style: TextStyle(fontSize: 12, color: context.jf.warning),
              ),
            ),
          ]),
        ),

        const SizedBox(height: 16),

        // What happens next
        _SectionTitle('What happens next?'),
        _Card(
          child: Column(children: [
            _StepRow(number: 1, text: 'Visit your assigned hub with the documents above'),
            _StepRow(number: 2, text: 'HR team verifies your documents in person'),
            _StepRow(number: 3, text: 'Your profile gets approved — usually same day'),
            _StepRow(number: 4, text: 'Log back in to start accepting jobs!'),
          ]),
        ),

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onCheckStatus,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: context.jf.brand),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(context.l10n.text('Check Status'), style: TextStyle(color: context.jf.brand, fontWeight: FontWeight.w600, fontSize: 15)),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ─── Rejected Content ─────────────────────────────────────────────────────────

class _RejectedContent extends StatelessWidget {
  final dynamic hero;
  final VoidCallback onRefresh;
  const _RejectedContent({required this.hero, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Text(context.l10n.text('Application Status'),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF1A1A2E)),
          ),
        ),
        const SizedBox(height: 20),

        // Rejected status card
        _Card(
          borderColor: const Color(0xFFFCA5A5),
          child: Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: context.jf.danger, shape: BoxShape.circle),
              child: const Icon(Icons.close, color: Colors.white, size: 30),
            ),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.l10n.text('Application Rejected'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: context.jf.danger)),
              SizedBox(height: 3),
              Text(context.l10n.text('Please contact HR for more information'), style: TextStyle(fontSize: 13, color: Color(0xFF6B7280))),
            ])),
          ]),
        ),

        if (hero?.rejectionReason != null) ...[
          const SizedBox(height: 16),
          _SectionTitle('Reason for Rejection'),
          _Card(
            borderColor: const Color(0xFFFCA5A5),
            child: Text(hero!.rejectionReason!, style: const TextStyle(fontSize: 14, color: Color(0xFF7F1D1D), height: 1.6)),
          ),
        ],

        const SizedBox(height: 24),

        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onRefresh,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: context.jf.brand),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(context.l10n.text('Refresh Status'), style: TextStyle(color: context.jf.brand, fontWeight: FontWeight.w600, fontSize: 15)),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ─── Onboarding step tracker ──────────────────────────────────────────────────

class _OnboardingSteps extends StatelessWidget {
  final bool detailsDone;
  final VoidCallback onOpenDetails;
  const _OnboardingSteps({required this.detailsDone, required this.onOpenDetails});

  @override
  Widget build(BuildContext context) {
    return _Card(
      child: Column(
        children: [
          // Step 1 — already completed during registration
          const _StepItem(
            index: 1,
            title: 'Account Created',
            subtitle: 'City, hub and work role selected',
            status: _StepStatus.done,
          ),
          const _StepConnector(),

          // Step 2 — fill personal & financial details
          _StepItem(
            index: 2,
            title: 'Personal & Financial Details',
            subtitle: detailsDone
                ? 'Details submitted'
                : 'Add your KYC, address and bank details',
            status: detailsDone ? _StepStatus.done : _StepStatus.active,
            action: detailsDone
                ? null
                : ElevatedButton(
                    onPressed: onOpenDetails,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.jf.brandFill,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(context.l10n.text('Fill Details'), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  ),
            trailing: detailsDone
                ? TextButton(
                    onPressed: onOpenDetails,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(context.l10n.text('Edit'), style: TextStyle(color: context.jf.brand, fontWeight: FontWeight.w600, fontSize: 12)),
                  )
                : null,
          ),
          const _StepConnector(),

          // Step 3 — visit office (details shown below)
          _StepItem(
            index: 3,
            title: 'Visit Office',
            subtitle: detailsDone
                ? 'Bring your documents to your assigned hub'
                : 'Complete step 2 first',
            status: detailsDone ? _StepStatus.active : _StepStatus.pending,
          ),
        ],
      ),
    );
  }
}

enum _StepStatus { done, active, pending }

class _StepItem extends StatelessWidget {
  final int index;
  final String title;
  final String subtitle;
  final _StepStatus status;
  final Widget? action;
  final Widget? trailing;
  const _StepItem({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.status,
    this.action,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDone = status == _StepStatus.done;
    final isActive = status == _StepStatus.active;
    final circleColor = isDone
        ? const Color(0xFF22C55E)
        : isActive
            ? context.jf.brand
            : const Color(0xFFE5E7EB);
    final titleColor = status == _StepStatus.pending ? const Color(0xFF9CA3AF) : const Color(0xFF1A1A2E);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: circleColor, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: isDone
              ? const Icon(Icons.check, color: Colors.white, size: 18)
              : Text('$index',
                  style: TextStyle(
                    color: status == _StepStatus.pending ? const Color(0xFF9CA3AF) : Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  )),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(context.l10n.text(title),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: titleColor)),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 2),
              Text(context.l10n.text(subtitle), style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B7280))),
              if (action != null) ...[
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: action!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StepConnector extends StatelessWidget {
  const _StepConnector();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 15),
      width: 2,
      height: 18,
      color: const Color(0xFFE5E7EB),
    );
  }
}

// ─── Shared widgets ───────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  final Widget child;
  final Color? borderColor;
  const _Card({required this.child, this.borderColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? const Color(0xFFE5E7EB)),
        boxShadow: [BoxShadow(color: context.jf.hardShadow, blurRadius: 0, offset: const Offset(0, 2))],
      ),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(context.l10n.text(text), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF1A1A2E))),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.iconColor, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: iconColor.withAlpha(20), shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: iconColor),
      ),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(context.l10n.text(label), style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF), fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1A1A2E))),
      ])),
    ]);
  }
}

class _DocItem extends StatelessWidget {
  final String label;
  final bool required;
  const _DocItem({required this.label, required this.required});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 20,
          height: 20,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: context.jf.outline, width: JfBrutal.border),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.l10n.text(label), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFF1A1A2E))),
          if (required)
            Text(context.l10n.text('Required *'), style: TextStyle(fontSize: 11, color: context.jf.danger, fontWeight: FontWeight.w500)),
        ])),
      ]),
    );
  }
}

class _StepRow extends StatelessWidget {
  final int number;
  final String text;
  const _StepRow({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(color: context.jf.brandFill, shape: BoxShape.circle),
          child: Center(child: Text('$number', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
        ),
        const SizedBox(width: 12),
        Expanded(child: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(context.l10n.text(text), style: const TextStyle(fontSize: 13, color: Color(0xFF374151), height: 1.4)),
        )),
      ]),
    );
  }
}

class _MapActions extends StatelessWidget {
  final double lat;
  final double lng;
  final String hubName;
  final String? hubAddress;
  const _MapActions({ required this.lat, required this.lng, required this.hubName, this.hubAddress });

  String get _mapsUrl => 'https://www.google.com/maps?q=$lat,$lng';

  Future<void> _open(BuildContext context) async {
    final uri = Uri.parse(_mapsUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('Could not open Maps'))),
      );
    }
  }

  Future<void> _share() async {
    final addressLine = hubAddress != null && hubAddress!.isNotEmpty ? '\n$hubAddress' : '';
    await Share.share(
      '📍 $hubName$addressLine\n\n$_mapsUrl',
      subject: 'Jiffit Hub location',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.map_outlined, size: 18),
          label: Text(context.l10n.text('Open in Maps')),
          onPressed: () => _open(context),
          style: OutlinedButton.styleFrom(
            foregroundColor: context.jf.brand,
            side: BorderSide(color: context.jf.brand),
            padding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.share_outlined, size: 18),
          label: Text(context.l10n.text('Share')),
          onPressed: _share,
          style: OutlinedButton.styleFrom(
            foregroundColor: context.jf.success,
            side: BorderSide(color: context.jf.success),
            padding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
    ]);
  }
}
