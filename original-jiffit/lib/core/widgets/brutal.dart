import 'package:flutter/material.dart';

import '../app_language.dart';
import '../theme.dart';

/// The neubrutalist kit: one outline, one flat shadow, no elevation.
///
/// The style is a set of dimensions rather than a palette — a thick border, a
/// solid unblurred shadow offset down and right, a small radius, and a press
/// that pushes the block onto the page. Building those into a handful of
/// widgets keeps every screen drawing the same shapes, instead of each one
/// approximating them with its own BoxDecoration.
///
/// Colours come from [JfColors], so the same widgets work in both themes: the
/// outline inverts on a dark page rather than disappearing into it.

/// A raised block: filled, outlined, sitting on a hard shadow.
class BrutalCard extends StatelessWidget {
  const BrutalCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = JfBrutal.radius,
    this.borderWidth = JfBrutal.border,
    this.offset = JfBrutal.shadow,
    this.onTap,
  });

  final Widget child;

  /// Defaults to the theme's card surface.
  final Color? color;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final double radius;
  final double borderWidth;

  /// How far the flat shadow sits. `Offset.zero` for a flush block.
  final Offset offset;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.outline, width: borderWidth),
        boxShadow: offset == Offset.zero
            ? null
            // blurRadius stays 0 on purpose: a blurred shadow reads as depth,
            // and this style wants a second flat shape instead.
            : [BoxShadow(color: c.hardShadow, offset: offset)],
      ),
      child: child,
    );

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: onTap == null
          ? body
          : _PressShift(onTap: onTap!, offset: offset, child: body),
    );
  }
}

/// Moves a block into its own shadow while it is held.
///
/// The shadow is drawn by the child, so pressing is a translation rather than a
/// repaint: the block travels the exact distance the shadow offsets, which is
/// what makes it look like it is being pushed flat against the page.
class _PressShift extends StatefulWidget {
  const _PressShift({
    required this.child,
    required this.onTap,
    required this.offset,
  });

  final Widget child;
  final VoidCallback onTap;
  final Offset offset;

  @override
  State<_PressShift> createState() => _PressShiftState();
}

class _PressShiftState extends State<_PressShift> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final travel = widget.offset - JfBrutal.shadowPressed;
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 70),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(
          _down ? travel.dx : 0,
          _down ? travel.dy : 0,
          0,
        ),
        child: widget.child,
      ),
    );
  }
}

/// The primary action: a filled, outlined block that presses into its shadow.
class BrutalButton extends StatelessWidget {
  const BrutalButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.color,
    this.foreground,
    this.expand = true,
    this.busy = false,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Defaults to the brand block colour.
  final Color? color;
  final Color? foreground;
  final bool expand;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final disabled = onPressed == null || busy;
    final fill = disabled ? c.surfaceAlt : (color ?? c.brandFill);
    final ink = disabled ? c.textSecondary : (foreground ?? Colors.white);

    return BrutalCard(
      color: fill,
      padding: EdgeInsets.symmetric(horizontal: expand ? 16 : 20),
      radius: JfBrutal.radiusSmall,
      // A disabled control should not look like it is waiting to be pushed.
      offset: disabled ? Offset.zero : JfBrutal.shadow,
      onTap: disabled ? null : onPressed,
      child: SizedBox(
        height: height,
        width: expand ? double.infinity : null,
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: ink),
              )
            else if (icon != null)
              Icon(icon, size: 20, color: ink),
            if (busy || icon != null) const SizedBox(width: 10),
            Flexible(
              child: Text(
                context.l10n.text(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A small outlined label — a status, a count, a tag.
///
/// Flush by default: a chip carrying its own shadow inside a card that already
/// has one turns a row of tags into visual noise.
class BrutalChip extends StatelessWidget {
  const BrutalChip({
    super.key,
    required this.label,
    this.color,
    this.foreground,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color? color;
  final Color? foreground;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    final fill = color ?? c.surfaceAlt;
    final ink = foreground ??
        (ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
            ? Colors.white
            : c.textPrimary);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        border: Border.all(color: c.outline, width: JfBrutal.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: ink),
            const SizedBox(width: 5),
          ],
          Text(
            context.l10n.text(label),
            style: TextStyle(
              color: ink,
              fontSize: dense ? 10.5 : 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// A section title with the brand block against it.
///
/// The hero app is a stack of unrelated sections — today's jobs, earnings,
/// attendance — and bold text alone let them run together while scrolling.
class BrutalSectionTitle extends StatelessWidget {
  const BrutalSectionTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.jf;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 5,
          height: subtitle == null ? 20 : 34,
          margin: const EdgeInsets.only(top: 2, right: 10),
          decoration: BoxDecoration(
            color: c.brand,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: c.outline, width: 1.5),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text(title),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: c.textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  context.l10n.text(subtitle!),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: c.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
