import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/app_language.dart';
import '../../../core/widgets/fill_scroll_view.dart';

class ShareVisitCardScreen extends ConsumerWidget {
  const ShareVisitCardScreen({super.key});

  String _buildShareText(String heroName, String jobRole) =>
      '👋 Hi! I\'m $heroName, a $jobRole at Jiffit.\n\n'
      'I provide professional home services including cleaning, AC repair, pest control & more.\n\n'
      '📲 Book me via Jiffit app: https://jiffit.in\n\n'
      '✨ Trusted · Professional · Affordable';

  Future<void> _shareOnWhatsApp(String heroName, String jobRole, BuildContext context) async {
    final text = Uri.encodeComponent(_buildShareText(heroName, jobRole));
    // Try direct WhatsApp app scheme first (opens WhatsApp without browser)
    final appUrl = Uri.parse('whatsapp://send?text=$text');
    if (await canLaunchUrl(appUrl)) {
      await launchUrl(appUrl, mode: LaunchMode.externalApplication);
      return;
    }
    // Fallback: wa.me universal link
    final webUrl = Uri.parse('https://wa.me/?text=$text');
    if (await canLaunchUrl(webUrl)) {
      await launchUrl(webUrl, mode: LaunchMode.externalApplication);
      return;
    }
    // WhatsApp not installed — fall back to general share
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('WhatsApp is not installed on this device'))),
      );
    }
    await Share.share(_buildShareText(heroName, jobRole), subject: 'Book $heroName on Jiffit');
  }

  Future<void> _shareGeneral(String heroName, String jobRole) async {
    await Share.share(
      _buildShareText(heroName, jobRole),
      subject: 'Book $heroName on Jiffit',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hero = ref.watch(authProvider).hero;
    final heroName = hero?.name ?? 'Hero Partner';
    final jobRole = (hero != null && hero.jobRoles.isNotEmpty)
        ? hero.jobRoles.map((r) => r.name).join(', ')
        : 'Professional Cleaning Expert';

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Share Visit Card'), style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: FillScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 8),

            // ── Visit Card ───────────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: context.jf.hardShadow, blurRadius: 0, offset: const Offset(0, 6)),
                ],
              ),
              child: Column(
                children: [
                  // Card body
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF3D1159), Color(0xFF5C2A78)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(context.l10n.text('JIFFIT HERO'),
                                  style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700, letterSpacing: 1.5),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  heroName,
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  jobRole,
                                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                                ),
                              ],
                            ),
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withAlpha(20),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Center(child: Text('🧹', style: TextStyle(fontSize: 26))),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // Skill tags
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: const [
                            _SkillTag('Deep Cleaning'),
                            _SkillTag('Home Cleaning'),
                            _SkillTag('Office Cleaning'),
                          ],
                        ),

                        const SizedBox(height: 18),

                        const Divider(color: Colors.white24, height: 1),

                        const SizedBox(height: 16),

                        Row(children: [
                          Icon(Icons.phone_outlined, size: 14, color: Colors.white70),
                          SizedBox(width: 6),
                          Text(context.l10n.text('Book via app or link below'), style: TextStyle(fontSize: 12, color: Colors.white70)),
                        ]),
                        const SizedBox(height: 6),
                        Row(children: [
                          Icon(Icons.link, size: 14, color: Color(0xFFFBBF24)),
                          SizedBox(width: 6),
                          Text(context.l10n.text('jiffit.in/book'), style: TextStyle(fontSize: 13, color: Color(0xFFFBBF24), fontWeight: FontWeight.w600)),
                        ]),
                      ],
                    ),
                  ),

                  // Orange footer bar
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF8C00),
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(context.l10n.text('✦ Trusted · Professional · Affordable'),
                          style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                        Row(children: [
                          Icon(Icons.star, size: 14, color: Colors.white),
                          SizedBox(width: 3),
                          Text('4.9', style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w700)),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            Text(context.l10n.text('Share your visit card to bring in more customers and\ngrow your network'),
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
              textAlign: TextAlign.center,
            ),

            const Spacer(),

            // ── Buttons ──────────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _shareOnWhatsApp(heroName, jobRole, context),
                icon: const Icon(Icons.share, size: 20),
                label: Text(context.l10n.text('Share on WhatsApp')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF25D366),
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
              child: OutlinedButton(
                onPressed: () => _shareGeneral(heroName, jobRole),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.jf.brand,
                  side: BorderSide(color: context.jf.brand, width: 2),
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                child: Text(context.l10n.text('Share')),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _SkillTag extends StatelessWidget {
  final String label;
  const _SkillTag(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(20),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white30),
      ),
      child: Text(context.l10n.text(label), style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w500)),
    );
  }
}
