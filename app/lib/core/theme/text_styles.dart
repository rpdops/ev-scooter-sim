import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Inter with tabular numerals so live values do not jitter.
TextStyle numStyle(double size, Color color, {FontWeight weight = FontWeight.w700, double? height}) {
  return GoogleFonts.inter(
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height ?? 1.05,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

TextStyle captionStyle(Color color, {double size = 12, FontWeight weight = FontWeight.w500, double letterSpacing = 0.2}) {
  return GoogleFonts.inter(fontSize: size, color: color, fontWeight: weight, letterSpacing: letterSpacing);
}
