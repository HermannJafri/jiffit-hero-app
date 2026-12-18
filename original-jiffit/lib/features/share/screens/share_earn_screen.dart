import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/referrals_provider.dart';
import '../../../core/app_language.dart';

class ShareEarnScreen extends ConsumerWidget {
  const ShareEarnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hero = ref.watch(authProvider).hero;
    final heroName = hero?.name ?? 'Hero';
    final statsAsync = ref.watch(referralStatsProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(context.l10n.text('Share & Earn'),
            style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async {
          ref.invalidate(referralStatsProvider);
          await ref.read(referralStatsProvider.future);
        },
        child: statsAsync.when(
          loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (_, __) => Center(child: Text(context.l10n.text('Failed to load'), style: TextStyle(color: context.jf.textSecondary))),
          data: (stats) {
            final referralCode = stats.referralCode ?? hero?.referralCode ?? '—';
            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ReferralCard(
                    heroName: heroName,
                    referralCode: referralCode,
                    bonus: stats.bonusPerReferral,
                    successful: stats.successful,
                  ),
                  const SizedBox(height: 24),

                  // How it works
                  Text(context.l10n.text('How it Works'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
                  const SizedBox(height: 14),
                  _HowItWorksStep(
                    step: 1,
                    title: 'Share your code',
                    subtitle: 'Share your unique referral code with friends and family',
                  ),
                  _HowItWorksStep(
                    step: 2,
                    title: 'They sign up',
                    subtitle: 'Your friend enters your code when verifying their phone',
                  ),
                  _HowItWorksStep(
                    step: 3,
                    title: 'You both earn',
                    subtitle: 'You earn ₹${stats.bonusPerReferral.toStringAsFixed(0)} when they complete their first booking',
                    isLast: true,
                  ),

                  const SizedBox(height: 24),

                  // Stats card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.jf.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: context.jf.divider),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _ReferralStat(label: 'Total Referrals', value: '${stats.total}'),
                        Container(width: 1, height: 40, color: context.jf.divider),
                        _ReferralStat(label: 'Successful', value: '${stats.successful}'),
                        Container(width: 1, height: 40, color: context.jf.divider),
                        _ReferralStat(label: 'Earned', value: '₹${stats.earned.toStringAsFixed(0)}'),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Referrals list
                  if (stats.referrals.isNotEmpty) ...[
                    Text(context.l10n.text('Your Referrals'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
                    const SizedBox(height: 12),
                    ...stats.referrals.map((r) => _ReferralRow(r: r)),
                    const SizedBox(height: 16),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: context.jf.surfaceAlt,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.jf.divider),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, color: context.jf.textSecondary),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(context.l10n.text('When someone installs and signs up with your code, their status will appear here.'),
                              style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Buttons
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => Share.share(
                        '👋 Join me on Jiffit!\n\n'
                        'Use my referral code *$referralCode* when you sign up and we both earn ₹${stats.bonusPerReferral.toStringAsFixed(0)}!\n\n'
                        '📲 Download the Jiffit Hero app: https://jiffit.in',
                        subject: 'Join Jiffit — Use my referral code $referralCode',
                      ),
                      icon: const Icon(Icons.share, size: 20),
                      label: Text(context.l10n.text('Share with Friends')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.jf.brandFill,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: referralCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(context.l10n.text('Referral code copied!')), duration: Duration(seconds: 2)),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 20),
                      label: Text(context.l10n.text('Copy Code')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.jf.brand,
                        side: BorderSide(color: context.jf.brand),
                        minimumSize: const Size(double.infinity, 52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: const AppBottomNav(current: AppTab.share),
    );
  }
}

class _ReferralCard extends StatelessWidget {
  final String heroName;
  final String referralCode;
  final double bonus;
  final int successful;

  const _ReferralCard({
    required this.heroName,
    required this.referralCode,
    required this.bonus,
    required this.successful,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF803BA3), Color(0xFF5C2A78)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Stack(children: [
        Positioned(
          right: -30, top: -30,
          child: Container(
            width: 120, height: 120,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(20)),
          ),
        ),
        Positioned(
          right: 20, bottom: -20,
          child: Container(
            width: 80, height: 80,
            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withAlpha(15)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(25),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Text('⭐', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$heroName — Earn ₹${bonus.toStringAsFixed(0)} for every friend who joins & completes a job!',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500, height: 1.4),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              Text(context.l10n.text('Your Referral Code'), style: TextStyle(fontSize: 13, color: Colors.white70)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(25),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withAlpha(60)),
                    ),
                    child: Text(
                      referralCode,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 3,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: referralCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.l10n.text('Referral code copied!')), duration: Duration(seconds: 2)),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: context.jf.surface, borderRadius: BorderRadius.circular(10)),
                    child: Icon(Icons.copy, size: 22, color: context.jf.brand),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(20),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.currency_rupee, size: 18, color: Color(0xFFFBBF24)),
                  const SizedBox(width: 6),
                  Text(
                    '$successful successful · Earn ₹${bonus.toStringAsFixed(0)} per referral',
                    style: const TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _HowItWorksStep extends StatelessWidget {
  final int step;
  final String title;
  final String subtitle;
  final bool isLast;

  const _HowItWorksStep({
    required this.step, required this.title, required this.subtitle, this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: context.jf.brandFill),
            alignment: Alignment.center,
            child: Text('$step',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
          ),
          if (!isLast) Container(width: 2, height: 36, color: context.jf.brand.withAlpha(40)),
        ]),
        const SizedBox(width: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                Text(context.l10n.text(title),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary)),
                const SizedBox(height: 3),
                Text(context.l10n.text(subtitle),
                    style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.4)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReferralStat extends StatelessWidget {
  final String label;
  final String value;
  const _ReferralStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: context.jf.brand)),
      const SizedBox(height: 4),
      Text(context.l10n.text(label), style: TextStyle(fontSize: 11, color: context.jf.textSecondary, fontWeight: FontWeight.w500)),
    ]);
  }
}

class _ReferralRow extends StatelessWidget {
  final Referral r;
  const _ReferralRow({required this.r});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('MMM d, yyyy').format(r.joinedAt);
    final pendingLabel = switch (r.status) {
      'PENDING_APPROVAL' => 'Installed - verification pending',
      'VERIFIED' => 'Verified - first job pending',
      'REJECTED' => 'Rejected',
      _ => 'Joined - first job pending',
    };
    final pendingColor = r.status == 'REJECTED'
        ? context.jf.danger
        : context.jf.warning;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.jf.divider),
      ),
      child: Row(children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: context.jf.brand.withAlpha(20),
          child: Icon(Icons.person_outline, color: context.jf.brand, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(r.name ?? r.phone,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary)),
              Text(dateStr, style: TextStyle(fontSize: 11, color: context.jf.textSecondary)),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: r.isSuccessful ? context.jf.successSoft : const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(context.l10n.text(r.isSuccessful ? '+₹200 earned' : pendingLabel),
            style: TextStyle(
              fontSize: 11,
              color: r.isSuccessful ? context.jf.success : pendingColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ]),
    );
  }
}
