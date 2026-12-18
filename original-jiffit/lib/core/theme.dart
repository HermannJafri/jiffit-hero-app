import 'package:flutter/material.dart';

// ── Brand colours ─────────────────────────────────────────────────────────────
//
// The Jiffit brand book's own four, by their own names — the same set the
// customer app runs on, so a hero and a customer looking at their two apps see
// one company.

/// Primary. The deep indigo the identity is built on.
const kCleanDigo = Color(0xFF470066);

/// Primary. The blue that carries the "clean" half of the brand, and the only
/// one of the four with real contrast on a dark ground.
const kSqueakyBlue = Color(0xFF66ADFF);

/// Secondary. The lighter indigo.
const kRipePlum = Color(0xFF803BA3);

/// Secondary. The orange that adds pop — highlights, never body copy.
const kSunnyDay = Color(0xFFF0A202);

// Older names, kept so screens compile while they migrate to `context.jf.*`.
// They are only correct in light mode.
const kBrand = kRipePlum;
const kBrandLight = kRipePlum;
const kBrandDark = kCleanDigo;
const kBg = Color(0xFFFDF7E4);
const kSurface = Color(0xFFFFFFFF);
const kTextPrimary = Color(0xFF141018);
const kTextSecondary = Color(0xFF5F5868);
const kDivider = Color(0xFF141018);

/// The semantic colours every hero screen paints with.
///
/// Roles, not values: a screen asks for "a card surface" or "body text" and
/// gets the right answer for the active theme, so the same widget renders in
/// both without an `if (isDark)` anywhere in the tree.
@immutable
class JfColors extends ThemeExtension<JfColors> {
  /// Behind everything.
  final Color bg;

  /// Cards, sheets, app bars.
  final Color surface;

  /// A second surface for rows nested inside a card.
  final Color surfaceAlt;

  final Color textPrimary;
  final Color textSecondary;

  /// The hard outline every brutalist element is drawn with. Near-black on a
  /// light page, near-white on a dark one — inverted rather than dropped,
  /// because the outline *is* the style.
  final Color outline;

  /// The solid, unblurred drop shadow that sits under a card or button.
  final Color hardShadow;

  /// The brand as ink — an icon, a figure, a link.
  final Color brand;

  /// The brand as a filled block, which carries white type. Split from [brand]
  /// because on a dark page ink has to lift off the background while a block
  /// has to stay dark enough to hold white text.
  final Color brandFill;

  /// A flat brand wash behind a chip or tile. Flat, never a gradient — this
  /// style does not do gradients.
  final Color brandSoft;

  /// Squeaky Blue, for secondary marks and links.
  final Color accent;

  /// Sunny Day, for the thing on screen that must be noticed.
  final Color highlight;

  final Color success;
  final Color warning;
  final Color danger;

  /// Flat tinted panels: a green note, a red warning, an amber banner.
  ///
  /// Split from [success]/[warning]/[danger] because those are ink and these
  /// are ground. A pale green panel that stays pale on a dark page keeps the
  /// tint but loses the type written on it in [textPrimary], which by then is
  /// near-white - so the panel darkens with the page instead.
  final Color successSoft;
  final Color warningSoft;
  final Color dangerSoft;

  /// In this style a divider is not a hairline, it is the same hard rule that
  /// outlines everything else — so the two are one colour rather than two that
  /// have to be kept in step.
  Color get divider => outline;

  const JfColors({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.textPrimary,
    required this.textSecondary,
    required this.outline,
    required this.hardShadow,
    required this.brand,
    required this.brandFill,
    required this.brandSoft,
    required this.accent,
    required this.highlight,
    required this.success,
    required this.warning,
    required this.danger,
    required this.successSoft,
    required this.warningSoft,
    required this.dangerSoft,
  });

  /// A warm off-white page rather than pure white: the style leans on flat
  /// blocks separated by hard outlines, and a paper-coloured ground stops the
  /// white cards from dissolving into it.
  static const light = JfColors(
    bg: Color(0xFFFDF7E4),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF3ECFA),
    textPrimary: Color(0xFF141018),
    textSecondary: Color(0xFF5F5868),
    outline: Color(0xFF141018),
    hardShadow: Color(0xFF141018),
    brand: kCleanDigo,
    brandFill: kCleanDigo,
    brandSoft: Color(0xFFE9DAF3),
    accent: kSqueakyBlue,
    highlight: kSunnyDay,
    success: Color(0xFF1E9E5A),
    warning: kSunnyDay,
    danger: Color(0xFFE23B3B),
    successSoft: Color(0xFFECFDF5),
    warningSoft: Color(0xFFFFF7ED),
    dangerSoft: Color(0xFFFEF2F2),
  );

  static const dark = JfColors(
    bg: Color(0xFF0F0D14),
    surface: Color(0xFF1A1720),
    surfaceAlt: Color(0xFF262030),
    textPrimary: Color(0xFFF7F3FA),
    textSecondary: Color(0xFFA39BAE),
    // The outline inverts. A near-black border on a near-black page would take
    // the style away entirely rather than merely dim it.
    outline: Color(0xFFF7F3FA),
    hardShadow: Color(0xFF000000),
    brand: kSqueakyBlue,
    brandFill: kRipePlum,
    brandSoft: Color(0xFF2E2038),
    accent: kSqueakyBlue,
    highlight: kSunnyDay,
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFFF6B6B),
    // Deep enough to carry near-white type, tinted enough to still read as a
    // green, an amber and a red panel.
    successSoft: Color(0xFF12301F),
    warningSoft: Color(0xFF33240D),
    dangerSoft: Color(0xFF361618),
  );

  @override
  JfColors copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? textPrimary,
    Color? textSecondary,
    Color? outline,
    Color? hardShadow,
    Color? brand,
    Color? brandFill,
    Color? brandSoft,
    Color? accent,
    Color? highlight,
    Color? success,
    Color? warning,
    Color? danger,
    Color? successSoft,
    Color? warningSoft,
    Color? dangerSoft,
  }) {
    return JfColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      outline: outline ?? this.outline,
      hardShadow: hardShadow ?? this.hardShadow,
      brand: brand ?? this.brand,
      brandFill: brandFill ?? this.brandFill,
      brandSoft: brandSoft ?? this.brandSoft,
      accent: accent ?? this.accent,
      highlight: highlight ?? this.highlight,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      successSoft: successSoft ?? this.successSoft,
      warningSoft: warningSoft ?? this.warningSoft,
      dangerSoft: dangerSoft ?? this.dangerSoft,
    );
  }

  @override
  JfColors lerp(ThemeExtension<JfColors>? other, double t) {
    if (other is! JfColors) return this;
    return JfColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      outline: Color.lerp(outline, other.outline, t)!,
      hardShadow: Color.lerp(hardShadow, other.hardShadow, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      brandFill: Color.lerp(brandFill, other.brandFill, t)!,
      brandSoft: Color.lerp(brandSoft, other.brandSoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
    );
  }
}

/// The measurements that make the style what it is.
///
/// Neubrutalism is not a colour scheme, it is a set of dimensions: a thick
/// outline, a solid unblurred shadow offset down and right, a small radius,
/// and no elevation anywhere. Keeping them here means a screen cannot drift by
/// picking 3.5 instead of 3.
class JfBrutal {
  const JfBrutal._();

  /// The outline on a card, a button, an input.
  static const border = 2.5;

  /// A heavier outline for the one element that has to dominate a screen.
  static const borderStrong = 3.5;

  /// How far the hard shadow sits down and right. Never blurred: the whole
  /// point is that it reads as a second flat shape, not as depth.
  static const shadow = Offset(4, 4);

  /// The press state. The shadow collapses and the element moves into it, so a
  /// tap physically pushes the block onto the page.
  static const shadowPressed = Offset(1, 1);

  /// Rounded just enough to look drawn rather than clipped.
  static const radius = 14.0;
  static const radiusSmall = 10.0;
  static const radiusPill = 999.0;
}

extension JfThemeContext on BuildContext {
  JfColors get jf => Theme.of(this).extension<JfColors>() ?? JfColors.light;

  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

/// Both themes, described once.
ThemeData appTheme([Brightness brightness = Brightness.light]) {
  final isDark = brightness == Brightness.dark;
  final c = isDark ? JfColors.dark : JfColors.light;
  final outline = BorderSide(color: c.outline, width: JfBrutal.border);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kCleanDigo,
      brightness: brightness,
    ).copyWith(
      primary: c.brandFill,
      secondary: c.accent,
      surface: c.surface,
      error: c.danger,
      onPrimary: Colors.white,
    ),
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.surface,
    dividerColor: c.outline,
    fontFamily: 'Roboto',
    extensions: [c],
    appBarTheme: AppBarTheme(
      backgroundColor: c.brandFill,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w900,
        letterSpacing: -0.2,
        fontFamily: 'Roboto',
      ),
      // The bar is a block with a hard edge under it, like everything else.
      shape: Border(bottom: BorderSide(color: c.outline, width: JfBrutal.border)),
    ),
    textTheme: Typography.material2021(platform: TargetPlatform.android)
        .black
        .apply(bodyColor: c.textPrimary, displayColor: c.textPrimary, fontFamily: 'Roboto'),
    iconTheme: IconThemeData(color: c.textPrimary),
    listTileTheme: ListTileThemeData(
      textColor: c.textPrimary,
      iconColor: c.textSecondary,
    ),
    dividerTheme: DividerThemeData(color: c.outline, space: 1, thickness: 1),
    // Elevation is the one thing this style refuses. Every raised surface is
    // raised by an outline and a flat shadow instead, so Material's blurred
    // ones are switched off wherever they would otherwise appear.
    cardTheme: CardThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: outline,
        borderRadius: BorderRadius.circular(JfBrutal.radius),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: outline,
        borderRadius: BorderRadius.circular(JfBrutal.radius),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: outline,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(JfBrutal.radius),
        ),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: outline,
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.brandFill,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w700,
        fontFamily: 'Roboto',
      ),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: c.outline, width: JfBrutal.border),
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: c.brandFill,
        foregroundColor: Colors.white,
        disabledBackgroundColor: c.surfaceAlt,
        disabledForegroundColor: c.textSecondary,
        elevation: 0,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(
          side: outline,
          borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.brandFill,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          side: outline,
          borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w900),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.textPrimary,
        backgroundColor: c.surface,
        side: outline,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(
          side: outline,
          borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        ),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.brand,
        textStyle: const TextStyle(fontWeight: FontWeight.w800),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      side: BorderSide(color: c.outline, width: JfBrutal.border),
      labelStyle: TextStyle(
        color: c.textPrimary,
        fontWeight: FontWeight.w800,
        fontSize: 12,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      hintStyle: TextStyle(color: c.textSecondary),
      labelStyle: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w700),
      prefixIconColor: c.textSecondary,
      suffixIconColor: c.textSecondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        borderSide: outline,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        borderSide: outline,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        borderSide: BorderSide(color: c.brand, width: JfBrutal.borderStrong),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(JfBrutal.radiusSmall),
        borderSide: BorderSide(color: c.danger, width: JfBrutal.border),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.brand),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? c.brandFill : null,
      ),
      trackOutlineColor: WidgetStateProperty.all(c.outline),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.textPrimary,
      unselectedLabelColor: c.textSecondary,
      labelStyle: const TextStyle(fontWeight: FontWeight.w900),
      indicatorColor: c.brand,
    ),
  );
}
