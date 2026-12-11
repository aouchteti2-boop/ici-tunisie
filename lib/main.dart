import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config.dart';
import 'core/l10n.dart';
import 'core/notifier.dart';
import 'core/theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/geo/location_controller.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([L10n.i.load(), LocationController.i.load(), AppTheme.load()]);
  if (Config.supabaseUrl.isEmpty || Config.supabaseAnonKey.isEmpty) {
    runApp(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'SUPABASE_URL et SUPABASE_ANON_KEY manquent (voir README, étape 3).',
                textAlign: TextAlign.center),
          ),
        ),
      ),
    ));
    return;
  }
  await Supabase.initialize(
      url: Config.supabaseUrl, anonKey: Config.supabaseAnonKey);
  runApp(const IciApp());
}

class IciApp extends StatelessWidget {
  const IciApp({super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([L10n.i, AppTheme.mode]),
        builder: (_, __) => MaterialApp(
          scaffoldMessengerKey: rootMessenger,
          // Changer d'apparence (noir / blanc) reconstruit toute l'application avec les nouvelles couleurs
          key: ValueKey(AppTheme.dark),
          title: 'Lena',
          navigatorKey: appNavigatorKey,
          debugShowCheckedModeBanner: false,
          locale: L10n.i.locale,
          supportedLocales: const [Locale('ar'), Locale('fr'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(L10n.i.locale),
          // Responsive : taille de texte maîtrisée + colonne centrée sur tablette / ordinateur
          builder: (context, child) => ResponsiveFrame(child: child ?? const SizedBox()),
          home: const Gate(),
        ),
      );
}

/// Garde une mise en page « téléphone » lisible partout :
/// - sur grand écran (tablette, ordinateur), l'app est centrée dans une colonne de 560 px max ;
/// - la taille du texte du téléphone est respectée mais limitée (0,85 à 1,2) pour ne pas casser les écrans.
class ResponsiveFrame extends StatelessWidget {
  final Widget child;
  const ResponsiveFrame({super.key, required this.child});

  static const maxWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final text = mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.2);
    final width = mq.size.width;
    if (width <= maxWidth + 40) {
      return MediaQuery(data: mq.copyWith(textScaler: text), child: child);
    }
    // Grand écran : colonne centrée, fond neutre de chaque côté
    return ColoredBox(
      color: AppTheme.dark ? const Color(0xFF1C1C1E) : const Color(0xFFF2F2F2),
      child: Center(
        child: Container(
          width: maxWidth,
          decoration: BoxDecoration(
            color: AppColors.card,
            boxShadow: [BoxShadow(color: Color(0x22000000), blurRadius: 24)],
          ),
          child: ClipRect(
            child: MediaQuery(
              data: mq.copyWith(
                  textScaler: text, size: Size(maxWidth, mq.size.height)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Décide quel écran afficher : logo animé → langue → bienvenue (pas connecté) → accueil (connecté).
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool _introDone = false;

  @override
  void initState() {
    super.initState();
    // Laisse le temps au logo de faire son animation à l'ouverture de l'application
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _introDone = true);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: !_introDone
            ? const SplashScreen(key: ValueKey('splash'))
            : AnimatedBuilder(
                key: const ValueKey('app'),
                animation: L10n.i,
                builder: (_, __) {
                  if (!L10n.i.hasChosen) return const LanguageScreen();
                  return StreamBuilder<AuthState>(
                    stream: supabase.auth.onAuthStateChange,
                    builder: (_, snap) {
                      if (snap.connectionState == ConnectionState.waiting)
                        return const SplashScreen();
                      final session = supabase.auth.currentSession;
                      // Une clé par compte : changer de compte recharge tout l'accueil (rôle client / pro / livreur)
                      return session == null
                          ? const WelcomeScreen()
                          : HomeScreen(key: ValueKey('home-${session.user.id}'));
                    },
                  );
                },
              ),
      );
}
