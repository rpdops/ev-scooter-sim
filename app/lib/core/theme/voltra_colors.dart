import 'package:flutter/material.dart';

/// Theme extension: soft matte neumorphic base + translucent glassmorphism fills,
/// while status colors remain constant across light and dark modes.
class VoltraColors extends ThemeExtension<VoltraColors> {
  const VoltraColors({
    required this.bg,
    required this.card,
    required this.cardElevated,
    required this.border,
    required this.text,
    required this.textSecondary,
    required this.neuLight,
    required this.neuDark,
    required this.glassFill,
    required this.glassBorder,
  });

  final Color bg;
  final Color card;
  final Color cardElevated;
  final Color border;
  final Color text;
  final Color textSecondary;
  final Color neuLight;
  final Color neuDark;
  final Color glassFill;
  final Color glassBorder;

  static const Color accent = Color(0xFF3B82F6);
  static const Color normal = Color(0xFF2ECC71);
  static const Color warning = Color(0xFFF5A623);
  static const Color critical = Color(0xFFE5484D);
  static const Color criticalDeep = Color(0xFF9F1D22);
  static const Color offline = Color(0xFF7A8794);

  static const VoltraColors dark = VoltraColors(
    bg: Color(0xFF131B26),
    card: Color(0xFF192331),
    cardElevated: Color(0xFF1F2B3C),
    border: Color(0xFF2A394E),
    text: Color(0xFFEAF0F6),
    textSecondary: Color(0xFF94A3B8),
    neuLight: Color(0xFF263549),
    neuDark: Color(0xFF090E15),
    glassFill: Color(0x991A2433),
    glassBorder: Color(0x26FFFFFF),
  );

  static const VoltraColors light = VoltraColors(
    bg: Color(0xFFD3DCE6),
    card: Color(0xFFDCE3EC),
    cardElevated: Color(0xFFC9D4E0),
    border: Color(0xFFBAC7D6),
    text: Color(0xFF141E2E),
    textSecondary: Color(0xFF47576B),
    neuLight: Color(0xFFEFF4F9),
    neuDark: Color(0xFFA6B4C6),
    glassFill: Color(0xA8DEE5EE),
    glassBorder: Color(0x99F1F5FA),
  );

  @override
  VoltraColors copyWith({
    Color? bg,
    Color? card,
    Color? cardElevated,
    Color? border,
    Color? text,
    Color? textSecondary,
    Color? neuLight,
    Color? neuDark,
    Color? glassFill,
    Color? glassBorder,
  }) =>
      VoltraColors(
        bg: bg ?? this.bg,
        card: card ?? this.card,
        cardElevated: cardElevated ?? this.cardElevated,
        border: border ?? this.border,
        text: text ?? this.text,
        textSecondary: textSecondary ?? this.textSecondary,
        neuLight: neuLight ?? this.neuLight,
        neuDark: neuDark ?? this.neuDark,
        glassFill: glassFill ?? this.glassFill,
        glassBorder: glassBorder ?? this.glassBorder,
      );

  @override
  VoltraColors lerp(ThemeExtension<VoltraColors>? other, double t) {
    if (other is! VoltraColors) return this;
    return VoltraColors(
      bg: Color.lerp(bg, other.bg, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardElevated: Color.lerp(cardElevated, other.cardElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      text: Color.lerp(text, other.text, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      neuLight: Color.lerp(neuLight, other.neuLight, t)!,
      neuDark: Color.lerp(neuDark, other.neuDark, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
    );
  }
}
