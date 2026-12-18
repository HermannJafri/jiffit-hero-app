import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A full-screen column that fills the screen when it fits and scrolls when
/// it does not.
///
/// Pages laid out as a Column with a Spacer pushing the buttons to the bottom
/// look right on the phone they were drawn on and lose their buttons below the
/// edge on a shorter one — the Join Request screen on a 5-inch phone with the
/// display size turned up showed every card and no Join button. Here the
/// column is given at least the screen's height, so the Spacer still works,
/// and scrolls when its content needs more.
///
/// Takes the same `padding` and `child` as the Padding it usually replaces.
/// The column must not hold anything that cannot report its height (a
/// ListView, a LayoutBuilder); those pages scroll already.
class FillScrollView extends StatelessWidget {
  const FillScrollView({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final resolved = padding.resolve(Directionality.of(context));
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: resolved,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - resolved.vertical),
          ),
          child: IntrinsicHeight(child: child),
        ),
      ),
    );
  }
}
