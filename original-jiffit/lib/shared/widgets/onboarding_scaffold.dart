import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_language.dart';
import '../../core/theme.dart';

class OnboardingScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget body;
  final Widget? bottom;
  final int? step;
  final int? totalSteps;
  final bool showBack;

  const OnboardingScaffold({
    super.key,
    required this.title,
    this.subtitle,
    required this.body,
    this.bottom,
    this.step,
    this.totalSteps,
    this.showBack = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: showBack
            ? IconButton(
                icon: Icon(
                  Icons.arrow_back_ios_new,
                  color: context.jf.textPrimary,
                  size: 20,
                ),
                onPressed: () => context.pop(),
              )
            : null,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (step != null && totalSteps != null) ...[
                _StepIndicator(current: step!, total: totalSteps!),
                const SizedBox(height: 24),
              ],
              Text(
                context.l10n.text(title),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: context.jf.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  context.l10n.text(subtitle!),
                  style: TextStyle(fontSize: 14, color: context.jf.textSecondary),
                ),
              ],
              const SizedBox(height: 28),
              Expanded(child: body),
              if (bottom != null) ...[
                const SizedBox(height: 16),
                bottom!,
                const SizedBox(height: 24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  final int current;
  final int total;

  const _StepIndicator({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.t(
            'step_of',
            params: {'current': '$current', 'total': '$total'},
          ),
          style: TextStyle(
            fontSize: 12,
            color: context.jf.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: current / total,
            backgroundColor: context.jf.divider,
            color: context.jf.brand,
            minHeight: 4,
          ),
        ),
      ],
    );
  }
}
