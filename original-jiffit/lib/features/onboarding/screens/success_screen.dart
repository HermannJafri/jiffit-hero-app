import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';

class SuccessScreen extends StatefulWidget {
  const SuccessScreen({super.key});

  @override
  State<SuccessScreen> createState() => _SuccessScreenState();
}

class _SuccessScreenState extends State<SuccessScreen> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _fade;
  Timer? _nav;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();

    // Auto-navigate to home after 3.5 seconds
    _nav = Timer(const Duration(milliseconds: 3500), () {
      if (mounted) context.go('/home');
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _nav?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jf.surface,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fade,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Big green tick
                ScaleTransition(
                  scale: _scale,
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      color: const Color(0xFF22C55E).withAlpha(18),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      size: 100,
                      color: Color(0xFF22C55E),
                    ),
                  ),
                ),

                const SizedBox(height: 36),

                Text(context.l10n.text('Verification\nSuccessful!'),
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: context.jf.textPrimary,
                    height: 1.2,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 14),

                Text(context.l10n.text('Welcome to the Jiffit Hero family!\nYou can now start accepting jobs and earning.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: context.jf.textSecondary, height: 1.6),
                ),

                const SizedBox(height: 40),

                // Highlights
                Row(children: [
                  _Chip(icon: Icons.work_outline, label: 'Accept Jobs'),
                  const SizedBox(width: 12),
                  _Chip(icon: Icons.account_balance_wallet_outlined, label: 'Track Earnings'),
                  const SizedBox(width: 12),
                  _Chip(icon: Icons.star_outline, label: 'Build Rating'),
                ]),

                const SizedBox(height: 48),

                ElevatedButton(
                  onPressed: () => context.go('/home'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.jf.brandFill,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  child: Text(context.l10n.text('Go to Dashboard')),
                ),

                const SizedBox(height: 16),

                Text(context.l10n.text('Redirecting automatically…'),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary.withAlpha(140)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Chip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF22C55E).withAlpha(18),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF22C55E).withAlpha(60)),
        ),
        child: Column(children: [
          Icon(icon, color: const Color(0xFF22C55E), size: 24),
          const SizedBox(height: 6),
          Text(context.l10n.text(label),
              style: const TextStyle(
                  color: Color(0xFF22C55E), fontSize: 11, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
