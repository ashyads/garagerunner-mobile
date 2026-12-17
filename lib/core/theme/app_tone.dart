import 'package:flutter/material.dart';

import 'app_colors.dart';

/// The premium neutral palette used across the app (home, clients, sheets,
/// dropdowns, menus). Mostly neutrals; colour only where it means
/// something (accent for actions, positive/negative for money and status,
/// gold for priority).
///
/// [AppColors] keeps the web portal's raw scales; reach for [Tone] first
/// when styling new screens.
abstract final class Tone {
  // Surfaces
  static const canvas = Color(0xFFF5F6F8);
  static const wash = Color(0xFFF3F5F9);
  static const hairline = Color(0xFFE7E9EE);

  /// The grey strip along a card's foot (stats, totals) and field fills.
  static const strip = Color(0xFFF8F9FB);

  /// A firmer line, for borders that must show on [strip].
  static const line = Color(0xFFD9DDE6);

  /// Background of a selected row (pickers, menus).
  static const selectedWash = Color(0xFFF2F4FF);

  // Text
  static const ink = Color(0xFF0B1220);
  static const body = Color(0xFF3A4458);
  static const muted = Color(0xFF7A8499);
  static const faint = Color(0xFFA9B0BF);

  // Navy (hero cards, selected chips, icon tiles)
  /// Lighter navy where gradients start.
  static const navySoft = Color(0xFF16205A);
  static const navy = Color(0xFF0A1238);
  static const navyDeep = Color(0xFF050A24);

  // Meaning
  static const accent = AppColors.primary;
  static const positive = Color(0xFF0E8A55);
  static const negative = Color(0xFFC4362B);

  /// Fill and border behind negative (delete, logout) icons.
  static const negativeWash = Color(0xFFFDF1F0);
  static const negativeBorder = Color(0xFFF6D9D6);
  static const gold = Color(0xFFB8862B);

  /// The navy gradient used by hero tiles and icon wells.
  static const navyGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navySoft, navy],
  );
}

/// Even-width digits for amounts and counts.
const tabular = [FontFeature.tabularFigures()];

/// White card: hairline border and two soft, low-contrast shadows (a tight
/// contact shadow and a wide ambient one).
BoxDecoration surface({double radius = 18, Color? border}) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border ?? Tone.hairline),
  boxShadow: const [
    BoxShadow(color: Color(0x0A0B1220), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(
      color: Color(0x120B1220),
      blurRadius: 28,
      spreadRadius: -8,
      offset: Offset(0, 14),
    ),
  ],
);

/// A card lifted off the page (Home, client, invoice and receipt cards): the same
/// white card, with a firmer contact edge, a soft mid shadow and a wide
/// ambient one below, so it reads as raised without looking glossy.
BoxDecoration raisedSurface({double radius = 18, Color? border}) =>
    BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border ?? const Color(0xFFE9ECF2)),
      boxShadow: raisedShadows,
    );

/// The raised card's shadow, for cards with their own fill (the Home hero).
const raisedShadows = [
  BoxShadow(color: Color(0x140B1220), blurRadius: 3, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x140B1220), blurRadius: 12, offset: Offset(0, 5)),
  BoxShadow(
    color: Color(0x1A0B1220),
    blurRadius: 34,
    spreadRadius: -10,
    offset: Offset(0, 20),
  ),
];
