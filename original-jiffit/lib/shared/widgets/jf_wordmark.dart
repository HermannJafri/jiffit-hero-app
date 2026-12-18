import 'package:flutter/material.dart';

/// The Jiffit wordmark, as artwork rather than type.
///
/// The logo is a drawn mark — the loop of the "d", the star, the weight
/// relationship between "jiff" and "IT" — and none of that survives being set
/// in a font. Anywhere the brand signs its name, this draws the supplied PNG so
/// it is the real logo at every size.
///
/// Two files, because the brand book gives two primaries rather than one logo
/// on two backgrounds: the plum wordmark for a light page, and the white-and-
/// Squeaky-Blue one for a dark page. Picking by theme rather than by the
/// caller's guess keeps them from being used the wrong way round.
///
/// This is for the *logo*. The word "Jiffit" inside a sentence — "Jiffit
/// wallet", "Jiffit Hero" — stays as text, where it can be read aloud, scaled
/// and translated.
class JfWordmark extends StatelessWidget {
  const JfWordmark({super.key, this.height = 34, this.semanticLabel = 'Jiffit'});

  final double height;
  final String semanticLabel;

  static const _light = 'assets/images/brand/jiffit-wordmark-light.png';
  static const _dark = 'assets/images/brand/jiffit-wordmark-dark.png';

  static String assetFor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetFor(context),
      height: height,
      fit: BoxFit.contain,
      semanticLabel: semanticLabel,
    );
  }
}

/// The mark on its own — the "d" and its star, without the lettering.
///
/// For the places too small or too square for the full wordmark: an avatar
/// fallback, a compact header, a notification badge.
class JfMark extends StatelessWidget {
  const JfMark({super.key, this.size = 28, this.semanticLabel = 'Jiffit'});

  final double size;
  final String semanticLabel;

  static const _light = 'assets/images/brand/jiffit-mark-light.png';
  static const _dark = 'assets/images/brand/jiffit-mark-dark.png';

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      Theme.of(context).brightness == Brightness.dark ? _dark : _light,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: semanticLabel,
    );
  }
}
