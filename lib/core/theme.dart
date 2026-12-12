import 'dart:ui' show ColorSpace;
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apparence : suit le téléphone par défaut (clair / sombre), ou forcée par l'utilisateur. Enregistrée sur le téléphone.
class AppTheme {
  AppTheme._();
  /// Apparence effective : true = noir, false = blanc
  static final mode = ValueNotifier<bool>(false);
  static bool get dark => mode.value;

  /// Choix de l'utilisateur : 'system' (suit le téléphone, par défaut), 'light' ou 'dark'
  static final pref = ValueNotifier<String>('system');

  static bool get _phoneDark =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;

  static void _apply() => mode.value = pref.value == 'system' ? _phoneDark : pref.value == 'dark';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      pref.value = p.getString('houmti_theme') ?? 'system';
    } catch (_) {}
    _apply();
    // Le téléphone passe en sombre / clair (réglage ou automatique le soir) → l'app suit.
    final d = WidgetsBinding.instance.platformDispatcher;
    final prev = d.onPlatformBrightnessChanged;
    d.onPlatformBrightnessChanged = () {
      prev?.call();
      if (pref.value == 'system') _apply();
    };
  }

  static Future<void> setPref(String v) async {
    pref.value = v;
    _apply();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('houmti_theme', v);
    } catch (_) {}
  }

  /// Compatibilité : forcer clair / sombre
  static Future<void> setDark(bool v) => setPref(v ? 'dark' : 'light');
}

/// Couleur qui change avec l'apparence (comme CupertinoDynamicColor) tout en restant « const » :
/// on peut l'utiliser partout (const TextStyle…), elle donne la version claire ou sombre au moment du dessin.
/// L'application est reconstruite quand l'apparence change, donc tout se met à jour.
class MonoColor extends Color {
  final Color light;
  final Color dark;
  const MonoColor(this.light, this.dark) : super(0);
  Color get _c => AppTheme.dark ? dark : light;
  @override
  double get a => _c.a;
  @override
  double get r => _c.r;
  @override
  double get g => _c.g;
  @override
  double get b => _c.b;
  @override
  ColorSpace get colorSpace => _c.colorSpace;
  @override
  bool operator ==(Object other) => other is MonoColor && other.light == light && other.dark == dark;
  @override
  int get hashCode => Object.hash(light, dark);
}

/// Identité Lena : bleu Sidi Bou Saïd #1565D8 (boutons, liens, éléments actifs), touche orange harissa #F2551D
/// (promos, offres flash, LIVE, pastilles), base blanc / noir / gris. Clair ou sombre selon le téléphone.
class AppColors {
  static bool get _d => AppTheme.dark;
  /// Encre principale (texte fort, icônes actives) : noir sur blanc, blanc sur noir
  static Color get primary => _d ? const Color(0xFF3B82F6) : const Color(0xFF1565D8);
  /// Texte / icône posé SUR la couleur principale
  static Color get onPrimary => Colors.white;
  /// Titres très contrastés
  static Color get dark => _d ? Colors.white : Colors.black;
  /// Fonds d'icônes (rouge très clair / rouge très sombre)
  static Color get soft => _d ? const Color(0xFF17263F) : const Color(0xFFEAF2FD);
  /// Noir Houmti fixe (blocs sombres avec texte blanc, dans les deux apparences)
  static const ink = Color(0xFF0B1F3A);
  /// Couleur principale (boutons, mise en valeur) : noir en clair, blanc en sombre
  static const accent = MonoColor(Color(0xFF1565D8), Color(0xFF3B82F6));
  /// Texte / icône posé SUR la couleur principale
  static const onAccent = MonoColor(Color(0xFFFFFFFF), Color(0xFFFFFFFF));
  /// La petite touche de rouge Houmti (pastilles, SOS, LIVE, logo)
  static const red = Color(0xFFF2551D);
  static const softRed = MonoColor(Color(0xFFFEEDE6), Color(0xFF3A2218));
  /// Blanc (texte clair sur rouge / sur noir)
  static const cream = Color(0xFFFFFFFF);
  /// Gris Houmti
  static const grey = Color(0xFF606060);
  /// Rouge lisible sur le fond (liens, icônes)
  static Color get accentDark => _d ? const Color(0xFF7FB0FF) : const Color(0xFF1565D8);
  static const green = accent; // succès / disponible (monochrome)
  static const gold = MonoColor(Color(0xFFF2551D), Color(0xFFFF8A57)); // étoiles (orange)
  static const goldDark = MonoColor(Color(0xFFC2410C), Color(0xFFFDBA94));
  static Color get bg => _d ? const Color(0xFF1C1C1E) : const Color(0xFFF7F7F8);
  /// Cartes, listes, barres
  static Color get card => _d ? const Color(0xFF2C2C2E) : Colors.white;
  static Color get surface => _d ? const Color(0xFF3A3A3C) : const Color(0xFFEFEFF1); // champs, puces
  static Color get text => _d ? const Color(0xFFF1F1F1) : const Color(0xFF0F0F0F);
  static Color get textSecondary => _d ? const Color(0xFFAEAEB2) : const Color(0xFF6B6B70);
  static Color get border => _d ? const Color(0xFF48484A) : const Color(0xFFE4E4E7);
  static const error = Color(0xFFB3261E); // rouge foncé, distinct du rouge de la marque
  static const warning = Color(0xFF8E8E93); // en attente (gris)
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
    // Zones de toucher d'au moins 48 px partout (doigts, gants, en roulant)
    materialTapTargetSize: MaterialTapTargetSize.padded,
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
      backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new_rounded, size: 26),
      closeButtonIconBuilder: (_) => const Icon(Icons.close_rounded, size: 22),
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
      minTileHeight: 56,
      minVerticalPadding: 10,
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
      suffixIconColor: AppColors.text,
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
        minimumSize: const Size(48, 48),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
    badgeTheme: const BadgeThemeData(backgroundColor: AppColors.red, textColor: Colors.white),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.onAccent : Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.accent : AppColors.border),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
