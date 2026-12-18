import 'package:flutter/material.dart';
import '../../core/app_language.dart';
import '../../core/theme.dart';

class JiffitButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final bool outlined;
  final IconData? icon;

  const JiffitButton({
    super.key,
    required this.label,
    this.onTap,
    this.loading = false,
    this.outlined = false,
    this.icon,
  });

  @override
  State<JiffitButton> createState() => _JiffitButtonState();
}

class _JiffitButtonState extends State<JiffitButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shineCtrl;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    )..repeat();
  }

  @override
  void dispose() {
    _shineCtrl.dispose();
    super.dispose();
  }

  Widget _child() {
    if (widget.loading) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
      );
    }
    if (widget.icon != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.icon, size: 20),
          const SizedBox(width: 8),
          Text(context.l10n.text(widget.label)),
        ],
      );
    }
    return Text(context.l10n.text(widget.label));
  }

  @override
  Widget build(BuildContext context) {
    final btn = widget.outlined
        ? OutlinedButton(
            onPressed: widget.loading ? null : widget.onTap,
            child: _child(),
          )
        : ElevatedButton(
            onPressed: widget.loading ? null : widget.onTap,
            child: _child(),
          );

    return Listener(
      onPointerDown: (_) {
        if (!widget.loading) setState(() => _pressed = true);
      },
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
        child: Stack(
          children: [
            btn,
            if (!widget.outlined && !widget.loading)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AnimatedBuilder(
                      animation: _shineCtrl,
                      builder: (_, _) {
                        final t = _shineCtrl.value;
                        final cx = t < 0.4 ? -1.5 + (t / 0.4) * 3.0 : 3.0;
                        return Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(cx - 0.5, 0),
                              end: Alignment(cx + 0.5, 0),
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.30),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Wraps any widget with a press-scale feedback (0.96 scale on tap down).
class PressFeedback extends StatefulWidget {
  final Widget child;
  final double scale;
  const PressFeedback({super.key, required this.child, this.scale = 0.96});

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class JiffitOptionCard extends StatelessWidget {
  final String label;
  final String? subtitle;
  final Widget? leading;
  final bool selected;
  final VoidCallback onTap;

  const JiffitOptionCard({
    super.key,
    required this.label,
    this.subtitle,
    this.leading,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? context.jf.brand.withAlpha(20) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? context.jf.brand : context.jf.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.text(label),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? context.jf.brand : context.jf.textPrimary,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.text(subtitle!),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.jf.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle, color: context.jf.brand, size: 22),
          ],
        ),
      ),
    );
  }
}
