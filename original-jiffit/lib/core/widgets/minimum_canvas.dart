import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Every screen gets at least [minWidth] × [minHeight] to lay out in.
///
/// The screens are drawn for a phone of about 360 × 700. A smaller phone — or
/// an ordinary one with Settings › Display size (Screen zoom) turned up, which
/// shrinks the space the app is given without changing the text-size setting —
/// gave them less, and each screen broke in its own way: buttons below the
/// edge, cards cut, text wrapped mid-word. Fixing them one screen at a time
/// never ended, because the next screen had the same problem.
///
/// So below that size the app is laid out at the minimum size and drawn
/// scaled down to fit, exactly as it would look on the phone it was designed
/// for, only a little smaller. At or above it nothing changes. The status bar,
/// the notch, the navigation bar and the keyboard are scaled with it, so they
/// still keep content clear.
class MinimumCanvas extends StatelessWidget {
  const MinimumCanvas({super.key, required this.child});

  static const double minWidth = 360;
  static const double minHeight = 680;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    if (size.isEmpty) return child;
    final scale = math.min(
      1.0,
      math.min(size.width / minWidth, size.height / minHeight),
    );
    // A hair under is not worth redrawing everything for.
    if (scale > 0.98) return child;

    final virtual = Size(size.width / scale, size.height / scale);
    EdgeInsets up(EdgeInsets insets) => insets / scale;

    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: virtual.width,
        height: virtual.height,
        child: MediaQuery(
          data: media.copyWith(
            size: virtual,
            devicePixelRatio: media.devicePixelRatio * scale,
            padding: up(media.padding),
            viewPadding: up(media.viewPadding),
            viewInsets: up(media.viewInsets),
            systemGestureInsets: up(media.systemGestureInsets),
          ),
          child: child,
        ),
      ),
    );
  }
}
