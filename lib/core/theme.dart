import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Identité Houmti : noir et vert citron (couleurs du logo H). Le noir porte le texte, le vert citron met en valeur.
class AppColors {
  static const primary = Color(0xFF141414); // noir Houmti (boutons, icônes actives)
  static const dark = Color(0xFF000000); // noir profond (dégradés)
  static const soft = Color(0xFFF1FCD2); // vert citron très clair (fonds d'icônes)
  static const accent = Color(0xFFB4F505); // vert citron Houmti (boutons, mise en valeur)
  static const accentDark = Color(0xFF5E8F00); // vert plus sombre (appui, icônes sur fond blanc)
  static const green = Color(0xFF16A34A); // succès / disponible
  static const gold = Color(0xFFF5A623); // étoiles
  static const goldDark = Color(0xFFB45309);
  static const bg = Color(0xFFF7F8F5);
  static const surface = Color(0xFFF4F4F5); // champs, puces
  static const text = Color(0xFF1A1A1A);
  static const textSecondary = Color(0xFF6B6B6B);
  static const border = Color(0xFFECECEC);
  static const error = Color(0xFFD32F2F);
  static const warning = Color(0xFFF59E0B);
}

/// Cairo pour l'arabe, Inter pour le français.
ThemeData buildTheme(Locale locale) {
  final base = locale.languageCode == 'ar'
      ? GoogleFonts.cairoTextTheme()
      : GoogleFonts.interTextTheme();
  final radius = BorderRadius.circular(14);
  final pill = BorderRadius.circular(30);
  final noBorder =
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none);
  const bold =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1);
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.accent,
      onSecondary: AppColors.primary,
      surface: Colors.white,
      error: AppColors.error,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: InkSparkle.splashFactory,
    textTheme: base
        .apply(bodyColor: AppColors.text, displayColor: AppColors.text)
        .copyWith(
          titleLarge: base.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.text),
          titleMedium: base.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: AppColors.bg,
      elevation: 0,
      centerTitle: false,
      iconTheme: const IconThemeData(size: 22),
      titleTextStyle: base.titleLarge?.copyWith(
          fontWeight: FontWeight.w800, fontSize: 22, color: AppColors.text),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: noBorder,
      enabledBorder: noBorder,
      focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6)),
      errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: AppColors.textSecondary,
      hintStyle: const TextStyle(color: AppColors.textSecondary),
    ),
    // Boutons : vert citron Houmti plein + texte noir gras pour l'action principale (bien visible), retour à l'appui
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.disabled)
                ? AppColors.border
                : (s.contains(WidgetState.pressed)
                    ? AppColors.accentDark
                    : AppColors.accent)),
        foregroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.disabled)
                ? AppColors.textSecondary
                : AppColors.primary),
        overlayColor: const WidgetStatePropertyAll(Color(0x14000000)),
        elevation: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.disabled) || s.contains(WidgetState.pressed)
                ? 0
                : 3),
        shadowColor:
            WidgetStatePropertyAll(AppColors.accentDark.withValues(alpha: 0.45)),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 0.1)),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 22, vertical: 12)),
        iconSize: const WidgetStatePropertyAll(20),
        shape:
            WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: pill)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.text,
        elevation: 3,
        shadowColor: Colors.black26,
        textStyle: bold,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: pill),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.disabled)
                ? AppColors.textSecondary
                : AppColors.text),
        iconColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.disabled)
                ? AppColors.textSecondary
                : AppColors.primary),
        backgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.pressed) ? AppColors.soft : Colors.white),
        overlayColor:
            WidgetStatePropertyAll(AppColors.primary.withValues(alpha: 0.06)),
        side: WidgetStateProperty.resolveWith((s) => BorderSide(
              color: s.contains(WidgetState.disabled)
                  ? const Color(0xFFDDDDE0)
                  : AppColors.primary,
              width: 1.6,
            )),
        textStyle: const WidgetStatePropertyAll(bold),
        minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
        iconSize: const WidgetStatePropertyAll(20),
        shape:
            WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: pill)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        shape: RoundedRectangleBorder(borderRadius: pill),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        highlightColor: AppColors.soft,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.all(12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape:
            WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: pill)),
        backgroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected)
                ? AppColors.accent
                : Colors.white),
        foregroundColor: const WidgetStatePropertyAll(AppColors.primary),
        iconColor: const WidgetStatePropertyAll(AppColors.primary),
        side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFDDDDE0), width: 1.5)),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.soft,
      checkmarkColor: AppColors.primary,
      labelStyle:
          const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      height: 76,
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      indicatorColor: AppColors.accent,
      indicatorShape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.textSecondary,
            size: 23,
          )),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 11,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? AppColors.primary
                : AppColors.textSecondary,
          )),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: AppColors.primary,
      elevation: 4,
      highlightElevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      extendedTextStyle: bold,
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.primary),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.text,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
  );
}
