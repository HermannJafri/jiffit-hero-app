import 'package:flutter/material.dart';

/// The colours of the punch-in screen, straight from `Attendance Punch In.dc.html`.
///
/// A screen-local palette rather than the app's [JfColors], because the design
/// specifies both themes itself and its greys are its own — a soft lilac page
/// and hairline borders, not the paper ground and hard outlines the rest of the
/// hero app is drawn with. Holding them here keeps the two vocabularies from
/// leaking into each other, and means the screen can be checked against the
/// design file value by value.
@immutable
class JfPunch {
  const JfPunch({
    required this.page,
    required this.glow,
    required this.chipBorder,
    required this.chipFill,
    required this.chipIcon,
    required this.profileFill,
    required this.halo,
    required this.avatarFill,
    required this.avatarBorder,
    required this.avatarIcon,
    required this.offFill,
    required this.offBorder,
    required this.offInk,
    required this.onDutyFill,
    required this.onDutyInk,
    required this.onDutyDot,
    required this.title,
    required this.sub,
    required this.cardFill,
    required this.cardBorder,
    required this.rule,
    required this.shiftTile,
    required this.shiftIcon,
    required this.placeTile,
    required this.placeIcon,
    required this.label,
    required this.value,
    required this.clock,
    required this.actionFill,
    required this.actionArrow,
    required this.endBorder,
    required this.endFill,
    required this.endInk,
  });

  /// Behind everything.
  final Color page;

  /// The blue wash that spills in from the top right corner.
  final Color glow;

  /// The three header buttons: border, ground, and the glyph on them.
  final Color chipBorder;
  final Color chipFill;
  final Color chipIcon;

  /// The profile button, which is filled rather than outlined.
  final Color profileFill;

  /// The ring that breathes behind the avatar.
  final Color halo;
  final Color avatarFill;
  final Color avatarBorder;
  final Color avatarIcon;

  /// The status pill, off duty and on.
  final Color offFill;
  final Color offBorder;
  final Color offInk;
  final Color onDutyFill;
  final Color onDutyInk;
  final Color onDutyDot;

  final Color title;
  final Color sub;

  /// The card carrying shift, location and the clock.
  final Color cardFill;
  final Color cardBorder;
  final Color rule;

  /// The two icon tiles inside it, each with its own tint.
  final Color shiftTile;
  final Color shiftIcon;
  final Color placeTile;
  final Color placeIcon;

  final Color label;
  final Color value;
  final Color clock;

  /// Start Your Day.
  final Color actionFill;
  final Color actionArrow;

  /// End Your Day, which is outlined rather than filled — ending a shift
  /// should not be the loudest thing on the screen.
  final Color endBorder;
  final Color endFill;
  final Color endInk;

  static const light = JfPunch(
    page: Color(0xFFF7F4FA),
    glow: Color(0x4766ADFF),
    chipBorder: Color(0xFFE4DCEC),
    chipFill: Color(0xFFFFFFFF),
    chipIcon: Color(0xFF470066),
    profileFill: Color(0xFF470066),
    halo: Color(0xFFEFE6F5),
    avatarFill: Color(0xFFFFFFFF),
    avatarBorder: Color(0xFFE4DCEC),
    avatarIcon: Color(0xFFB49CC6),
    offFill: Color(0xFFFDF0D6),
    offBorder: Color(0xFFF3D79A),
    offInk: Color(0xFF6B4700),
    onDutyFill: Color(0xFF470066),
    onDutyInk: Color(0xFFFFFFFF),
    onDutyDot: Color(0xFF66ADFF),
    title: Color(0xFF1E1225),
    sub: Color(0xFF6E6178),
    cardFill: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE9E1F0),
    rule: Color(0xFFF1EAF6),
    shiftTile: Color(0xFFF3ECF8),
    shiftIcon: Color(0xFF470066),
    placeTile: Color(0xFFEAF3FF),
    placeIcon: Color(0xFF2C7BD1),
    label: Color(0xFF8C7F96),
    value: Color(0xFF1E1225),
    clock: Color(0xFF470066),
    actionFill: Color(0xFF470066),
    actionArrow: Color(0xFF66ADFF),
    endBorder: Color(0xFF470066),
    endFill: Color(0xFFFFFFFF),
    endInk: Color(0xFF470066),
  );

  static const dark = JfPunch(
    page: Color(0xFF140B1B),
    glow: Color(0x3866ADFF),
    chipBorder: Color(0xFF35213F),
    chipFill: Color(0xFF1E1226),
    chipIcon: Color(0xFFD9C7E6),
    profileFill: Color(0xFF803BA3),
    halo: Color(0xFF2A1636),
    avatarFill: Color(0xFF1E1226),
    avatarBorder: Color(0xFF3A2049),
    avatarIcon: Color(0xFF6F5680),
    offFill: Color(0xFF3B2A0F),
    offBorder: Color(0xFF6B4E14),
    offInk: Color(0xFFFFD07A),
    onDutyFill: Color(0xFF66ADFF),
    onDutyInk: Color(0xFF0B2440),
    onDutyDot: Color(0xFF0B2440),
    title: Color(0xFFF6F0FA),
    sub: Color(0xFFA797B4),
    cardFill: Color(0xFF1C1024),
    cardBorder: Color(0xFF33203F),
    rule: Color(0xFF2A1836),
    shiftTile: Color(0xFF2C1839),
    shiftIcon: Color(0xFFC79BDE),
    placeTile: Color(0xFF17293D),
    placeIcon: Color(0xFF66ADFF),
    label: Color(0xFF9A88A8),
    value: Color(0xFFF6F0FA),
    clock: Color(0xFF66ADFF),
    actionFill: Color(0xFF803BA3),
    actionArrow: Color(0xFFBFE0FF),
    endBorder: Color(0xFF6F4187),
    endFill: Color(0x00000000),
    endInk: Color(0xFFE2C9F0),
  );

  static JfPunch of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// The amber the offline dot and the notification badge share.
const kJfPunchAmber = Color(0xFFF0A202);
