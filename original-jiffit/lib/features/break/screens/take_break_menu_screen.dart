import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';
import '../../../core/widgets/fill_scroll_view.dart';

class TakeBreakMenuScreen extends StatelessWidget {
  const TakeBreakMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        foregroundColor: context.jf.textPrimary,
        elevation: 0,
        title: Text(context.l10n.text('Take Break'), style: TextStyle(fontWeight: FontWeight.bold)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: FillScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            const Spacer(),
            _BreakCard(
              icon: Icons.lunch_dining,
              iconBg: const Color(0xFFEA580C),
              borderColor: const Color(0xFFEA580C),
              cardBg: context.jf.warningSoft,
              title: 'Lunch Break',
              subtitle: 'Take a 30 minutes lunch break',
              onTap: () => context.push('/break/lunch'),
            ),
            const SizedBox(height: 16),
            _BreakCard(
              icon: Icons.event_busy,
              iconBg: context.jf.brand,
              borderColor: context.jf.brand,
              cardBg: context.jf.brandSoft,
              title: 'Leave',
              subtitle: 'Apply leave by your self',
              onTap: () => context.push('/leaves/apply'),
            ),
            const SizedBox(height: 16),
            _BreakCard(
              icon: Icons.history,
              iconBg: context.jf.brand,
              borderColor: context.jf.brand,
              cardBg: context.jf.brandSoft,
              title: 'Leave History',
              onTap: () => context.push('/leaves/history'),
            ),
            const SizedBox(height: 16),
            _BreakCard(
              icon: Icons.weekend_outlined,
              iconBg: context.jf.brand,
              borderColor: context.jf.brand,
              cardBg: context.jf.brandSoft,
              title: 'Weekend Leave',
              subtitle: 'Request a Saturday or Sunday off',
              onTap: () => context.push('/leaves/weekend-request'),
            ),
            const Spacer(flex: 2),
          ],
        ),
      ),
    );
  }
}

class _BreakCard extends StatelessWidget {
  const _BreakCard({
    required this.icon,
    required this.iconBg,
    required this.borderColor,
    required this.cardBg,
    required this.title,
    this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color iconBg;
  final Color borderColor;
  final Color cardBg;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 2),
        ),
        child: Row(children: [
          CircleAvatar(radius: 26, backgroundColor: iconBg, child: Icon(icon, color: Colors.white, size: 28)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.l10n.text(title), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(context.l10n.text(subtitle!), style: TextStyle(fontSize: 13, color: context.jf.textSecondary)),
                ],
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
