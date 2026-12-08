import 'package:flutter/material.dart';

/// Premium Midnight Gold palette.
abstract final class AppColors {
  static const midnightNavy = Color(0xFF0B1426);
  static const deepInk = Color(0xFF141C2F);
  static const royalGold = Color(0xFFD4AF37);
  static const champagne = Color(0xFFF2D27A);
  static const ivory = Color(0xFFF8F3E6);
  static const mistGrey = Color(0xFFA7A9B4);
  static const error = Color(0xFFE57373);

  static const goldGradient = LinearGradient(
    colors: [royalGold, champagne],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
