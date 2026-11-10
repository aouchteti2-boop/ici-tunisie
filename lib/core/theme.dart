import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary = Color(0xFF1264A3);
  static const dark = Color(0xFF103B5C);
  static const green = Color(0xFF15966A);
  static const bg = Color(0xFFF6F8FB);
  static const text = Color(0xFF202A35);
  static const textSecondary = Color(0xFF697586);
  static const error = Color(0xFFD32F2F);
  static const warning = Color(0xFFF59E0B);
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
      secondary: AppColors.green,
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
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}
