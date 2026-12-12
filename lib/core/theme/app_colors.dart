import 'package:flutter/painting.dart';

/// Design tokens, taken from the "Tap Tamak" Figma file: a warm cream page,
/// white soft-shadow cards, a bright orange action colour, peach selection
/// washes and an olive-green secondary accent.
class AppColors {
  AppColors._();

  // Brand (logo colours; the logo itself keeps them).
  static const brandOrange = Color(0xFFE26B1D);
  static const brandBlue = Color(0xFF0B6898);
  static const brandBlueSoft = Color(0xFFE4F0F6);

  // Text colours below are tuned to WCAG 2.1 AA (4.5:1) on white and cream.

  /// Action colour (Figma orange): buttons, active tabs, prices.
  static const primary = Color(0xFFFF7A00);
  static const primaryHover = Color(0xFFE86E00);

  /// Orange for text and small icons on light surfaces (prices, links,
  /// selected labels). The bright [primary] reads at only ~2.3:1 on cream;
  /// this deeper shade keeps the hue and passes WCAG AA (4.5:1) on white,
  /// cream and the peach wash.
  static const primaryText = Color(0xFFA84A00);

  /// Peach wash for selected chips, tabs and soft badges.
  static const primaryLight = Color(0xFFFDE3C9);
  static const dark = Color(0xFF1A1714);
  static const muted = Color(0xFF8A8178);
  static const border = Color(0xFFEFE8DC);
  static const success = Color(0xFF4F7A1F);
  static const warning = Color(0xFFFFA319);
  static const error = Color(0xFFC8372C);

  /// Warm cream page background.
  static const pageCream = Color(0xFFF7F2E8);
  static const heading = Color(0xFF1A1714);
  static const body = Color(0xFF2F2A25);
  static const subtle = Color(0xFF6E665E);
  static const caption = Color(0xFF7A716A);

  /// Secondary accent: the olive green used for section titles and
  /// totals in the design (a shade deeper than Figma so text passes AA).
  static const section = Color(0xFF587524);
  static const sectionLight = Color(0xFFEAF0DC);
  static const surfaceWarm = Color(0xFFF2EBDF);
  static const peachWash = Color(0xFFFFF4E8);
  static const white = Color(0xFFFFFFFF);
}

class AppRadius {
  AppRadius._();
  static const card = 22.0;
  static const field = 16.0;
  static const button = 18.0;
  static const sheet = 26.0;
  static const pill = 100.0;
}

/// Soft, warm elevation used by cards and floating bars.
class AppShadows {
  AppShadows._();
  static const card = [
    BoxShadow(color: Color(0x143A2410), blurRadius: 20, offset: Offset(0, 6)),
  ];
  static const floating = [
    BoxShadow(color: Color(0x1F3A2410), blurRadius: 26, offset: Offset(0, 8)),
  ];

  /// Orange glow under primary buttons.
  static const button = [
    BoxShadow(color: Color(0x40FF7A00), blurRadius: 16, offset: Offset(0, 6)),
  ];
}
