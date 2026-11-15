import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary = Color(0xFF0B7A5A); // vert émeraude
  static const dark = Color(0xFF064E3B); // émeraude foncé (titres)
  static const green = Color(0xFF0F9D6B); // succès / prix
  static const gold = Color(0xFFC9A227); // doré (accents, étoiles)
  static const goldDark = Color(0xFF9A7B0A); // doré foncé (texte sur fond clair)
  static const bg = Color(0xFFF8F7F2);
  static const text = Color(0xFF1F2933);
  static const textSecondary = Color(0xFF6B7280);
  static const error = Color(0xFFD32F2F);
  static const warning = Color(0xFFE08A00);
}

/// Cairo pour l'arabe, Inter pour le français.
ThemeData buildTheme(Locale locale) {
  final base = locale.languageCode == 'ar' ? GoogleFonts.cairoTextTheme() : GoogleFonts.interTextTheme();
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFFD9E0E8)),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      secondary: AppColors.gold,
      error: AppColors.error,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: base.apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.dark,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.primary, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    chipTheme: ChipThemeData(
      selectedColor: AppColors.gold.withValues(alpha: 0.25),
      checkmarkColor: AppColors.dark,
      side: const BorderSide(color: Color(0xFFE3E8EF)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.gold.withValues(alpha: 0.28),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
