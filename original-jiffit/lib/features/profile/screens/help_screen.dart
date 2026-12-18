import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme.dart';
import '../../help/providers/faqs_provider.dart';
import '../../app_settings/app_settings_provider.dart';
import '../../../core/app_language.dart';

class HelpScreen extends ConsumerStatefulWidget {
  const HelpScreen({super.key});

  @override
  ConsumerState<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends ConsumerState<HelpScreen> {
  int? _openFaq;
  String _search = '';

  Future<void> _dial(BuildContext context, String number) async {
    if (number.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No number configured. Please contact admin.'))),
      );
      return;
    }
    final uri = Uri(scheme: 'tel', path: number);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No dialer available on this device'))),
      );
    }
  }

  Future<void> _emailSupport(BuildContext context, String email) async {
    if (email.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No support email configured.'))),
      );
      return;
    }
    // Prefer Gmail compose if installed, fall back to default mail handler
    final gmail = Uri.parse(
      'https://mail.google.com/mail/?view=cm&to=$email&su=${Uri.encodeComponent('Jiffit Hero — Support Request')}',
    );
    final mailto = Uri(
      scheme: 'mailto',
      path: email,
      query: 'subject=${Uri.encodeComponent('Jiffit Hero — Support Request')}',
    );
    if (await canLaunchUrl(mailto)) {
      await launchUrl(mailto);
    } else if (await canLaunchUrl(gmail)) {
      await launchUrl(gmail, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('No mail app available'))),
      );
    }
  }

  Future<void> _whatsapp(BuildContext context, String number) async {
    if (number.trim().isEmpty) return;
    final n = number.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse('https://wa.me/$n');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.text('WhatsApp not installed'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final faqsAsync = ref.watch(faqsProvider);
    final support   = ref.watch(appSettingsProvider).support;

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Help Center'),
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
          ref.invalidate(faqsProvider);
          await ref.read(faqsProvider.future);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Search
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  hintText: context.l10n.text('Search for help'),
                  hintStyle: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
                  prefixIcon: Icon(Icons.search, color: context.jf.textSecondary, size: 20),
                  fillColor: context.jf.surface,
                  filled: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.divider)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.divider)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: context.jf.brand)),
                ),
              ),

              const SizedBox(height: 16),

              // Contact options
              Container(
                decoration: BoxDecoration(
                  color: context.jf.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.jf.divider),
                ),
                child: Column(children: [
                  _ContactRow(
                    icon: Icons.sos,
                    iconBg: context.jf.dangerSoft,
                    iconColor: context.jf.danger,
                    title: 'SOS / Emergency',
                    subtitle: support.sosPhone.isEmpty ? 'Not configured' : support.sosPhone,
                    onTap: () => _dial(context, support.sosPhone),
                    showDivider: true,
                  ),
                  _ContactRow(
                    icon: Icons.chat_bubble_outline,
                    iconBg: context.jf.brand.withAlpha(25),
                    iconColor: context.jf.brand,
                    title: 'Chat with Support',
                    subtitle: 'Open a chat with our support team',
                    onTap: () => context.push('/profile/help/chat'),
                    showDivider: true,
                  ),
                  _ContactRow(
                    icon: Icons.phone_outlined,
                    iconBg: const Color(0xFFE8F5E9),
                    iconColor: context.jf.success,
                    title: 'Call Support',
                    subtitle: support.supportPhone.isEmpty ? 'Not configured' : support.supportPhone,
                    onTap: () => _dial(context, support.supportPhone),
                    showDivider: true,
                  ),
                  _ContactRow(
                    icon: Icons.headset_mic_outlined,
                    iconBg: const Color(0xFFEDE7F6),
                    iconColor: const Color(0xFF6D3A8A),
                    title: support.headphoneTitle.isEmpty ? 'Voice Support' : support.headphoneTitle,
                    subtitle: support.headphoneNumber.isEmpty ? 'Not configured' : support.headphoneNumber,
                    onTap: () => _dial(context, support.headphoneNumber),
                    showDivider: true,
                  ),
                  if (support.supportWhatsapp.isNotEmpty)
                    _ContactRow(
                      icon: Icons.message_outlined,
                      iconBg: context.jf.successSoft,
                      iconColor: context.jf.success,
                      title: 'WhatsApp Support',
                      subtitle: support.supportWhatsapp,
                      onTap: () => _whatsapp(context, support.supportWhatsapp),
                      showDivider: true,
                    ),
                  _ContactRow(
                    icon: Icons.email_outlined,
                    iconBg: const Color(0xFFE3F2FD),
                    iconColor: const Color(0xFF1976D2),
                    title: 'Email Support',
                    subtitle: support.supportEmail.isEmpty ? 'Not configured' : support.supportEmail,
                    onTap: () => _emailSupport(context, support.supportEmail),
                    showDivider: false,
                  ),
                ]),
              ),

              const SizedBox(height: 24),

              // FAQs
              Text(context.l10n.text('Frequently Asked Questions'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
              const SizedBox(height: 12),

              faqsAsync.when(
                loading: () => Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator(color: context.jf.brand)),
                ),
                error: (_, __) => Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: Text(context.l10n.text('Could not load FAQs'), style: TextStyle(color: context.jf.textSecondary))),
                ),
                data: (faqs) {
                  final q = _search.toLowerCase().trim();
                  final visible = q.isEmpty
                      ? faqs
                      : faqs.where((f) =>
                          f.question.toLowerCase().contains(q) ||
                          f.answer.toLowerCase().contains(q) ||
                          (f.category?.toLowerCase().contains(q) ?? false)).toList();

                  if (visible.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Center(
                        child: Column(children: [
                          Icon(Icons.help_outline, size: 48, color: context.jf.brand.withAlpha(60)),
                          const SizedBox(height: 8),
                          Text(context.l10n.text(q.isEmpty ? 'No FAQs available yet' : 'No matches for "$_search"'),
                            style: TextStyle(color: context.jf.textSecondary),
                          ),
                        ]),
                      ),
                    );
                  }

                  return Column(children: List.generate(visible.length, (i) {
                    final faq = visible[i];
                    final isOpen = _openFaq == faq.id;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: context.jf.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isOpen ? context.jf.brand.withAlpha(80) : context.jf.divider),
                      ),
                      child: InkWell(
                        onTap: () => setState(() => _openFaq = isOpen ? null : faq.id),
                        borderRadius: BorderRadius.circular(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              child: Row(children: [
                                Icon(
                                  isOpen ? Icons.keyboard_arrow_down : Icons.chevron_right,
                                  size: 20,
                                  color: isOpen ? context.jf.brand : context.jf.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (faq.category != null && faq.category!.isNotEmpty)
                                        Text(
                                          faq.category!.toUpperCase(),
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: context.jf.brand,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.5),
                                        ),
                                      Text(
                                        faq.question,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: isOpen ? FontWeight.w600 : FontWeight.w500,
                                          color: isOpen ? context.jf.brand : context.jf.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ]),
                            ),
                            if (isOpen)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(46, 0, 16, 14),
                                child: Text(
                                  faq.answer,
                                  style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }));
                },
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showDivider;

  const _ContactRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.showDivider,
  });

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.text(title), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary)),
                  const SizedBox(height: 2),
                  Text(context.l10n.text(subtitle), style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: context.jf.textSecondary),
          ]),
        ),
      ),
      if (showDivider) Divider(height: 1, color: context.jf.divider, indent: 72),
    ]);
  }
}
