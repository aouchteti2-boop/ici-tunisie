import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/geo/location_controller.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await L10n.i.load();
  await LocationController.i.load();
  if (Config.supabaseUrl.isEmpty || Config.supabaseAnonKey.isEmpty) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('SUPABASE_URL et SUPABASE_ANON_KEY manquent (voir README, étape 3).', textAlign: TextAlign.center),
          ),
        ),
      ),
    ));
    return;
  }
  await Supabase.initialize(url: Config.supabaseUrl, anonKey: Config.supabaseAnonKey);
  runApp(const IciApp());
}

class IciApp extends StatelessWidget {
  const IciApp({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: L10n.i,
        builder: (_, __) => MaterialApp(
          title: 'ICI TUNISIE',
          debugShowCheckedModeBanner: false,
          locale: L10n.i.locale,
          supportedLocales: const [Locale('ar'), Locale('fr')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(L10n.i.locale),
          home: const Gate(),
        ),
      );
}

/// Décide quel écran afficher : langue → bienvenue (pas connecté) → accueil (connecté).
class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: L10n.i,
        builder: (_, __) {
          if (!L10n.i.hasChosen) return const LanguageScreen();
          return StreamBuilder<AuthState>(
            stream: supabase.auth.onAuthStateChange,
            builder: (_, snap) {
              if (snap.connectionState == ConnectionState.waiting) return const SplashScreen();
              return supabase.auth.currentSession == null ? const WelcomeScreen() : const HomeScreen();
            },
          );
        },
      );
}
