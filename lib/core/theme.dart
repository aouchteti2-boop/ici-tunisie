import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apparence choisie par l'utilisateur : noir (par défaut) ou blanc. Enregistrée sur le téléphone.
class AppTheme {
  AppTheme._();
  static final mode = ValueNotifier<bool>(false); // true = noir, false = crème (par défaut)
  static bool get dark => mode.value;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      mode.value = p.getBool('houmti_dark') ?? false;
    } catch (_) {}
  }

  static Future<void> setDark(bool v) async {
    mode.value = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('houmti_dark', v);
    } catch (_) {}
  }
}

/// Identité Houmti : bordeaux #6D1F37, crème #FFF8E8, gris #898989 et blanc.
/// Les couleurs « de surface » changent avec l'apparence (crème / noir) ; le bordeaux reste le même.
class AppColors {
  static bool get _d => AppTheme.dark;
  /// Encre principale (texte fort, icônes actives) : noir sur blanc, blanc sur noir
  static Color get primary => _d ? const Color(0xFFFFF8E8) : const Color(0xFF241A1D);
  /// Texte / icône posé SUR la couleur principale
  static Color get onPrimary => _d ? const Color(0xFF120C0E) : Colors.white;
  /// Titres très contrastés
  static Color get dark => _d ? Colors.white : Colors.black;
  /// Fonds d'icônes (bordeaux très clair / bordeaux très sombre)
  static Color get soft => _d ? const Color(0xFF3B1C26) : const Color(0xFFF6E3E8);
  /// Noir Houmti fixe (blocs sombres avec texte blanc, dans les deux apparences)
  static const ink = Color(0xFF241A1D);
  static const accent = Color(0xFF6D1F37); // bordeaux Houmti (boutons, mise en valeur)
  /// Texte / icône posé SUR le bordeaux (toujours blanc)
  static const onAccent = Colors.white;
  /// Crème Houmti (texte clair sur bordeaux, fonds doux)
  static const cream = Color(0xFFFFF8E8);
  /// Gris Houmti
  static const grey = Color(0xFF898989);
  /// Bordeaux lisible sur le fond (liens, icônes)
  static Color get accentDark => _d ? const Color(0xFFD5869C) : const Color(0xFF6D1F37);
  static const green = Color(0xFF6D1F37); // succès / disponible (bordeaux Houmti)
  static const gold = Color(0xFFF5A623); // étoiles
  static const goldDark = Color(0xFFB45309);
  static Color get bg => _d ? const Color(0xFF120C0E) : const Color(0xFFFFF8E8);
  /// Cartes, listes, barres
  static Color get card => _d ? const Color(0xFF1C1517) : Colors.white;
  static Color get surface => _d ? const Color(0xFF271E21) : const Color(0xFFF7EEDC); // champs, puces
  static Color get text => _d ? const Color(0xFFFFF8E8) : const Color(0xFF241A1D);
  static Color get textSecondary => _d ? const Color(0xFFA9A2A4) : const Color(0xFF6F6F6F);
  static Color get border => _d ? const Color(0xFF352A2D) : const Color(0xFFEFE4D0);
  static const error = Color(0xFFD92D20); // rouge vif, distinct du bordeaux
  static const warning = Color(0xFFF59E0B);
}

/// Cairo pour l'arabe, Inter pour le français.
ThemeData buildTheme(Locale locale) {
  final base = locale.languageCode == 'ar'
      ? GoogleFonts.cairoTextTheme()
      : GoogleFonts.interTextTheme();
  // Courbes partout (style Apple) : champs 18, cartes 22, fenêtres 28
  final radius = BorderRadius.circular(18);
  final pill = BorderRadius.circular(30);
  final noBorder =
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none);
  const bold =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1);
  final dark = AppTheme.dark;
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.accent,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: AppColors.primary,
      onPrimary: AppColors.onPrimary,
      secondary: AppColors.accent,
      onSecondary: AppColors.onAccent,
      surface: AppColors.card,
      onSurface: AppColors.text,
      error: AppColors.error,
    ),
    canvasColor: AppColors.card,
    // Transitions iOS (glissement) sur tous les appareils
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
    }),
    // Flèche de retour fine, comme sur iPhone
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(CupertinoIcons.back, size: 26),
      closeButtonIconBuilder: (_) => const Icon(CupertinoIcons.xmark, size: 22),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AppColors.primary,
      textColor: AppColors.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AppColors.accentDark,
      unselectedLabelColor: AppColors.textSecondary,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      indicator: UnderlineTabIndicator(
        borderRadius: BorderRadius.circular(3),
        borderSide: BorderSide(width: 3, color: AppColors.accentDark),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      surfaceTintColor: Colors.transparent,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    splashFactory: InkSparkle.splashFactory,
    textTheme: base
        .apply(bodyColor: AppColors.text, displayColor: AppColors.text)
        .copyWith(
          titleLarge: base.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.text, letterSpacing: -0.3),
          headlineSmall: base.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w900, color: AppColors.text, letterSpacing: -0.5),
          titleMedium: base.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.text),
        ),
    dividerTheme: DividerThemeData(color: AppColors.border, thickness: 0.8, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text,
      surfaceTintColor: AppColors.bg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(size: 24, color: AppColors.text),
      actionsIconTheme: IconThemeData(size: 24, color: AppColors.text),
      titleTextStyle: base.titleLarge?.copyWith(
          fontWeight: FontWeight.w800, fontSize: 22, color: AppColors.text, letterSpacing: -0.4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surface,
      border: noBorder,
      enabledBorder: noBorder,
      focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.primary, width: 1.6)),
      errorBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: const BorderSide(color: AppColors.error, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      prefixIconColor: AppColors.textSecondary,
      hintStyle: TextStyle(color: AppColors.textSecondary),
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
                : AppColors.onAccent),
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
        backgroundColor: AppColors.card,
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
            s.contains(WidgetState.pressed) ? AppColors.soft : AppColors.card),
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
                : AppColors.card),
        foregroundColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.text),
        iconColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? AppColors.onAccent : AppColors.text),
        side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFDDDDE0), width: 1.5)),
        textStyle: const WidgetStatePropertyAll(
            TextStyle(fontWeight: FontWeight.w800)),
      ),
    ),
    // Puces façon YouTube : grises arrondies, la puce choisie passe en couleur foncée avec texte clair
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.surface,
      selectedColor: AppColors.text,
      checkmarkColor: AppColors.bg,
      showCheckmark: false,
      labelStyle: TextStyle(
          color: WidgetStateColor.resolveWith((st) => st.contains(WidgetState.selected) ? AppColors.bg : AppColors.text),
          fontWeight: FontWeight.w700,
          fontSize: 13.5),
      secondaryLabelStyle: TextStyle(color: AppColors.bg, fontWeight: FontWeight.w800, fontSize: 13.5),
      side: BorderSide.none,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: AppColors.border.withValues(alpha: 0.7))),
    ),
    // Barre du bas « verre » : transparente (le fond givré est dessiné par GlassNavBar)
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      indicatorColor: AppColors.accent.withValues(alpha: dark ? 0.35 : 0.12),
      indicatorShape: const StadiumBorder(),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? AppColors.accentDark
                : AppColors.textSecondary,
            size: 25,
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
      foregroundColor: AppColors.onAccent,
      elevation: 4,
      highlightElevation: 1,
      shape: const StadiumBorder(),
      extendedTextStyle: bold,
    ),
    progressIndicatorTheme:
        ProgressIndicatorThemeData(color: AppColors.primary),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.text,
      contentTextStyle: TextStyle(color: AppColors.bg, fontWeight: FontWeight.w600),
      behavior: SnackBarBehavior.floating,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.border),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
