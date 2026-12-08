import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: AppColors.royalGold,
      onPrimary: AppColors.midnightNavy,
      secondary: AppColors.champagne,
      onSecondary: AppColors.midnightNavy,
      surface: AppColors.deepInk,
      onSurface: AppColors.ivory,
      error: AppColors.error,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: AppColors.ivory,
      displayColor: AppColors.ivory,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.midnightNavy,
      textTheme: text.copyWith(
        headlineLarge: GoogleFonts.playfairDisplay(textStyle: text.headlineLarge, color: AppColors.champagne),
        headlineMedium:
            GoogleFonts.playfairDisplay(textStyle: text.headlineMedium, color: AppColors.champagne),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.midnightNavy,
        foregroundColor: AppColors.ivory,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: AppColors.deepInk,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.royalGold.withValues(alpha: 0.15)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.deepInk,
        indicatorColor: AppColors.royalGold.withValues(alpha: 0.18),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              color: s.contains(WidgetState.selected) ? AppColors.royalGold : AppColors.mistGrey,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 12,
              color: s.contains(WidgetState.selected) ? AppColors.royalGold : AppColors.mistGrey,
            )),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.royalGold,
          foregroundColor: AppColors.midnightNavy,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.deepInk,
        hintStyle: const TextStyle(color: AppColors.mistGrey),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.royalGold),
        ),
      ),
    );
  }
}
