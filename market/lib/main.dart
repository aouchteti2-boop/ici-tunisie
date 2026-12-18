// LENA — nouvelle application (écosystème e-commerce, protection d'achat, livraison). Étape 1.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'client.dart';
import 'core.dart';
import 'i18n.dart';
import 'more.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: _url, anonKey: _key);
  await Future.wait([AppState.i.boot(), Saved.i.load()]);
  sb.auth.onAuthStateChange.listen((_) => AppState.i.refresh());
  runApp(const LenaApp());
}

class LenaApp extends StatelessWidget {
  const LenaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) => MaterialApp(
          title: 'LENA',
          debugShowCheckedModeBanner: false,
          locale: I18n.locale,
          supportedLocales: const [Locale('fr'), Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            useMaterial3: true,
            textTheme: GoogleFonts.cairoTextTheme(),
            snackBarTheme: SnackBarThemeData(backgroundColor: cNavy, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
            outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)))),
            colorScheme: ColorScheme.fromSeed(seedColor: cBlue, primary: cBlue, secondary: cOrange, surface: Colors.white),
            scaffoldBackgroundColor: cBg,
            appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: cNavy, elevation: 0, scrolledUnderElevation: 0.5,
                titleTextStyle: TextStyle(color: cNavy, fontWeight: FontWeight.w900, fontSize: 18)),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cLine)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: cLine)),
            ),
            chipTheme: const ChipThemeData(shape: StadiumBorder()),
          ),
          builder: (context, child) {
            // Sur grand écran : contenu centré, largeur confortable
            Widget c = ColoredBox(
              color: const Color(0xFFDDE7F5),
              child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: child!)),
            );
            return kPreview ? Banner(message: t('preview_badge'), location: BannerLocation.topEnd, color: cOrange, child: c) : c;
          },
          home: const ClientShell(),
        ),
      );
}
