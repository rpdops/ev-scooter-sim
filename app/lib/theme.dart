import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colours and shapes from the website (web/src/index.css), which follow the Plan EV App design.
class C {
  static const bg = Color(0xFF090D11);
  static const surface = Color(0xFF111820);
  static const surface2 = Color(0xFF17212B);
  static const surface3 = Color(0xFF202C37);
  static const line = Color(0x14FFFFFF);
  static const text = Color(0xFFF4F7F5);
  static const soft = Color(0xFFC2CCD2);
  static const muted = Color(0xFF93A1AC);
  static const green = Color(0xFF51EF89);
  static const amber = Color(0xFFFFB547);
  static const red = Color(0xFFFF5D62);
  static const blue = Color(0xFF69A7FF);
}

/// The colour of a level: normal, warning, critical, or off (grey).
Color toneOf(String tone) => switch (tone) {
      'warning' => C.amber,
      'critical' => C.red,
      'off' => C.muted,
      _ => C.green,
    };

TextStyle head(double size, {FontWeight weight = FontWeight.w600, Color color = C.text, double? spacing, double? height}) =>
    GoogleFonts.spaceGrotesk(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: spacing,
      height: height,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color color = C.text}) =>
    GoogleFonts.dmSans(fontSize: size, fontWeight: weight, color: color, fontFeatures: const [FontFeature.tabularFigures()]);

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(primary: C.green, secondary: C.blue, surface: C.surface, error: C.red),
    textTheme: GoogleFonts.dmSansTextTheme(base.textTheme).apply(bodyColor: C.text, displayColor: C.text),
    sliderTheme: SliderThemeData(
      activeTrackColor: C.green,
      inactiveTrackColor: C.surface3,
      thumbColor: Colors.white,
      trackHeight: 6,
      overlayColor: const Color(0x2251EF89),
      tickMarkShape: SliderTickMarkShape.noTickMark,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.bg,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: C.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.line)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: C.green)),
    ),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: C.green),
  );
}
