import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../app_language.dart';
import '../theme.dart';

enum AppTab { home, bookings, earnings, share, social }

// ── Per-tab static data ──────────────────────────────────────────────────────

const _kLabels = ['Home', 'Bookings', 'Earnings', 'Share & Earn', 'Social'];

const _kIcons = [
  Icons.home_outlined,
  Icons.work_outline,
  Icons.account_balance_wallet_outlined,
  Icons.card_giftcard_outlined,
  Icons.explore_outlined,
];

const _kActiveIcons = [
  Icons.home_rounded,
  Icons.work_rounded,
  Icons.account_balance_wallet_rounded,
  Icons.card_giftcard,
  Icons.explore,
];

// ── Public widget ────────────────────────────────────────────────────────────

class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key, required this.current});
  final AppTab current;

  void _go(BuildContext context, AppTab tab) {
    if (tab == current) return;
    HapticFeedback.selectionClick();
    switch (tab) {
      case AppTab.home:
        context.go('/home');
      case AppTab.bookings:
        context.go('/bookings');
      case AppTab.earnings:
        context.go('/earnings-attendance');
      case AppTab.share:
        context.go('/share-earn');
      case AppTab.social:
        context.go('/social');
    }
  }

  @override
  Widget build(BuildContext context) {
    // The app draws under the system bars (edge to edge is forced from Android
    // 15 on), so the strip has to lift itself clear of what sits at the bottom
    // of the screen: a thin gesture bar, or the much taller three-button
    // navigation, which was covering the tabs outright. Measured from
    // viewPadding, which always carries the bar's real height; padding, which
    // the SafeArea that used to be here read, comes back as zero under
    // three-button navigation — hence tabs that were fine on gestures only.
    final systemBar = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: context.jf.hardShadow,
            blurRadius: 0,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(6, 10, 6, 6 + systemBar),
        child: Row(
          children: AppTab.values
              .map(
                (tab) => _NavItem(
                  tab: tab,
                  isActive: tab == current,
                  onTap: () => _go(context, tab),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

// ── Single tab item ──────────────────────────────────────────────────────────

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.tab,
    required this.isActive,
    required this.onTap,
  });
  final AppTab tab;
  final bool isActive;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  // Pill: scales up + fades in from 0→1
  late final Animation<double> _pillScale;
  late final Animation<double> _pillOpacity;

  // Icon: elastic bounce on entry
  late final Animation<double> _iconBounce;

  // Label: fades + slides up
  late final Animation<double> _labelOpacity;
  late final Animation<Offset> _labelSlide;

  // Tap press scale (stateless, driven by _pressed)
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _pillScale = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(
        parent: _ctrl,
        curve: const Interval(0.0, 0.65, curve: Curves.easeOutBack),
      ),
    );
    _pillOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.0, 0.45)));
    _iconBounce =
        TweenSequence<double>([
          TweenSequenceItem(tween: Tween(begin: 0.7, end: 1.25), weight: 40),
          TweenSequenceItem(tween: Tween(begin: 1.25, end: 0.92), weight: 30),
          TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 30),
        ]).animate(
          CurvedAnimation(
            parent: _ctrl,
            curve: const Interval(0.0, 0.85, curve: Curves.easeInOut),
          ),
        );
    _labelOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _ctrl, curve: const Interval(0.35, 0.9)));
    _labelSlide = Tween<Offset>(begin: const Offset(0, 0.6), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _ctrl,
            curve: const Interval(0.25, 0.85, curve: Curves.easeOut),
          ),
        );

    if (widget.isActive) {
      // Play entrance animation after the first frame so it's visible
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void didUpdateWidget(_NavItem old) {
    super.didUpdateWidget(old);
    if (widget.isActive && !old.isActive) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final idx = widget.tab.index;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.86 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: SizedBox(
            height: 56,
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) => Stack(
                alignment: Alignment.center,
                children: [
                  // ── Pill background (active only) ─────────────────────
                  if (widget.isActive)
                    Transform.scale(
                      scale: _pillScale.value,
                      child: Opacity(
                        opacity: _pillOpacity.value,
                        child: Container(
                          width: 60,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                context.jf.brand.withAlpha(30),
                                context.jf.brand.withAlpha(16),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),

                  // ── Icon + label column ───────────────────────────────
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Icon
                      Transform.scale(
                        scale: widget.isActive && _ctrl.isAnimating
                            ? _iconBounce.value
                            : 1.0,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: anim,
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: Icon(
                            widget.isActive ? _kActiveIcons[idx] : _kIcons[idx],
                            key: ValueKey(widget.isActive),
                            color: widget.isActive ? context.jf.brand : context.jf.textSecondary,
                            size: widget.isActive ? 25 : 23,
                          ),
                        ),
                      ),

                      const SizedBox(height: 3),

                      // Label
                      SizedBox(
                        height: 13,
                        child: widget.isActive
                            ? ClipRect(
                                child: SlideTransition(
                                  position: _labelSlide,
                                  child: FadeTransition(
                                    opacity: _labelOpacity,
                                    child: Text(
                                      context.l10n.text(_kLabels[idx]),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: context.jf.brand,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.1,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : Text(
                                context.l10n.text(_kLabels[idx]),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: context.jf.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
