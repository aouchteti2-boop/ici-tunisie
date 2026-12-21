// LENA — nouvelle application (écosystème e-commerce, protection d'achat, livraison). Étape 1.
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'client.dart';
import 'core.dart';
import 'launch.dart';
import 'i18n.dart';
import 'more.dart';
import 'feat4.dart';
import 'grow.dart';
import 'justice.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: _url, anonKey: _key);
  await Future.wait([AppState.i.boot(), Saved.i.load(), HomeCache.load(), RoleState.i.load()]);
  sb.auth.onAuthStateChange.listen((_) async {
    await AppState.i.refresh();
    MarketPush.i.resume();
  });
  installErrorReporting();
  RescueAlerts.install();
  runApp(const LenaApp());
  Updater.i.start();
}

class LenaApp extends StatelessWidget {
  const LenaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) => MaterialApp(
          title: 'LENA',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: Updater.messenger,
          navigatorKey: lenaNav,
          locale: I18n.locale,
          supportedLocales: const [Locale('fr'), Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: _theme(false),
          darkTheme: _theme(true),
          themeMode: AppState.i.dark ? ThemeMode.dark : ThemeMode.light,
          builder: (context, child) {
            // Sur grand écran : contenu centré, largeur confortable
            Widget c = ColoredBox(
              color: AppState.i.dark ? const Color(0xFF050D1A) : const Color(0xFFDDE7F5),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: child!)),
            );
            c = MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(AppState.i.bigText ? 1.18 : 1.0)), child: c);
            return kPreview ? Banner(message: t('preview_badge'), location: BannerLocation.topEnd, color: cOrange, child: c) : c;
          },
          home: const RoleRoot(),
        ),
      );
}

ThemeData _theme(bool dark) {
  final surface = dark ? const Color(0xFF14233A) : Colors.white;
  final onSurface = dark ? const Color(0xFFE8EEF8) : cNavy;
  final base = dark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    textTheme: GoogleFonts.cairoTextTheme(base.textTheme),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: cNavy, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: cOrange, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)))),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)))),
    colorScheme: ColorScheme.fromSeed(
      seedColor: cBlue, brightness: dark ? Brightness.dark : Brightness.light,
      primary: dark ? cPeach : cBlue, secondary: cOrange, surface: surface, onSurface: onSurface,
      surfaceContainerHighest: dark ? const Color(0xFF1D3150) : cBg,
    ),
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: BgTransitions(ZoomPageTransitionsBuilder()),
      TargetPlatform.iOS: BgTransitions(CupertinoPageTransitionsBuilder()),
      TargetPlatform.macOS: BgTransitions(CupertinoPageTransitionsBuilder()),
      TargetPlatform.windows: BgTransitions(ZoomPageTransitionsBuilder()),
      TargetPlatform.linux: BgTransitions(ZoomPageTransitionsBuilder()),
      TargetPlatform.fuchsia: BgTransitions(ZoomPageTransitionsBuilder()),
    }),
    cardTheme: CardThemeData(color: surface.withValues(alpha: dark ? .86 : .88), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    cardColor: surface,
    dialogTheme: DialogThemeData(backgroundColor: surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: surface, showDragHandle: true, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)))),
    appBarTheme: AppBarTheme(
        backgroundColor: cNavy, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        centerTitle: false, toolbarHeight: 60,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(26))),
        iconTheme: const IconThemeData(color: Colors.white), actionsIconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: GoogleFonts.cairo(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
    tabBarTheme: const TabBarThemeData(labelColor: Colors.white, unselectedLabelColor: Color(0xFFC9D7EC), indicatorColor: cOrange,
        dividerColor: Colors.transparent, labelStyle: TextStyle(fontWeight: FontWeight.w800)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: dark ? const Color(0xFF2A3F60) : cLine)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: dark ? const Color(0xFF2A3F60) : cLine)),
    ),
    chipTheme: const ChipThemeData(shape: StadiumBorder()),
  );
}
