import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Style « noir et blanc » minimaliste (inspiré des apps de mobilité) :
/// fond blanc, texte et boutons noirs, gris clairs pour les champs et les puces, une seule couleur d'accent (vert) pour les succès.
class AppColors {
  static const primary = Color(0xFF000000); // noir : boutons, liens, éléments actifs
  static const dark = Color(0xFF000000); // titres
  static const green = Color(0xFF06C167); // succès / prix / disponible
  static const gold = Color(0xFF000000); // étoiles (noires, comme le reste)
  static const goldDark = Color(0xFF000000);
  static const bg = Color(0xFFFFFFFF); // blanc
  static const surface = Color(0xFFF3F3F3); // gris très clair : champs, puces, cartes
  static const text = Color(0xFF000000);
  static const textSecondary = Color(0xFF5E5E5E);
  static const border = Color(0xFFE2E2E2);
  static const error = Color(0xFFE11900);
  static const warning = Color(0xFFFFC043);
}

/// Cairo pour l'arabe, Inter pour le français.
ThemeData buildTheme(Locale locale) {
  final base = locale.languageCode == 'ar' ? GoogleFonts.cairoTextTheme() : GoogleFonts.interTextTheme();
  final radius = BorderRadius.circular(8);
  final noBorder = OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none);
  const bold = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.primary,
      surface: Colors.white,
      error: AppColors.error,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    // Transitions fluides entre les écrans (glissement), identiques sur Android et iPhone
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    splashFactory: InkSparkle.splashFactory,
    textTheme: base.apply(bodyColor: AppColors.text, displayColor: AppColors.text).copyWith(
          titleLarge: base.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.text),
          titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: base.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 22, color: AppColors.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: noBorder,
      enabledBorder: noBorder,
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.primary, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: const BorderSide(color: AppColors.error, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: AppColors.text,
      hintStyle: const TextStyle(color: AppColors.textSecondary),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.border,
        disabledForegroundColor: AppColors.textSecondary,
        textStyle: bold,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        backgroundColor: AppColors.surface,
        side: BorderSide.none,
        textStyle: bold,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.text, textStyle: const TextStyle(fontWeight: FontWeight.w700)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: const Color(0xFFD6D6D6),
      checkmarkColor: AppColors.text,
      labelStyle: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      indicatorColor: AppColors.surface,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? AppColors.text : AppColors.textSecondary,
          )),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? AppColors.text : AppColors.textSecondary,
          )),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: AppColors.primary, foregroundColor: Colors.white),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
  );
}
