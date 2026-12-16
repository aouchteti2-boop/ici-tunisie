import 'features/social/share_intake.dart';
import 'features/social/social_screens.dart' show ShareListener;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config.dart';
import 'core/l10n.dart';
import 'core/lena_route.dart' show DesktopPage;
import 'core/notifier.dart';
import 'core/theme.dart';
import 'features/auth/auth_screens.dart';
import 'features/calls/callkit.dart';
import 'features/guest/guest_shell.dart';
import 'features/guest/visitor.dart' show GuestMode, VisitorGate;
import 'features/geo/location_controller.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Appels : message push reçu app fermée → écran d'appel du téléphone (Android)
  CallKit.registerBackground();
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
  // Mode invité allumé ou pas (réglage serveur, lu sans compte ; 2 s maximum)
  await GuestMode.load().timeout(const Duration(seconds: 2), onTimeout: () {});
  VisitorGate.install();
  // « Partager → Lena » : lien d'un post reçu au démarrage (PWA ou APK)
  await ShareIntake.i.init();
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
          builder: (context, child) {
            final framed = ResponsiveFrame(child: child ?? const SizedBox());
            // Version d'aperçu : bandeau orange « APERÇU » pour ne pas la confondre avec lena.tn
            if (!GuestMode.preview) return framed;
            return Banner(
              message: 'APERÇU',
              location: BannerLocation.topEnd,
              color: const Color(0xFFF2551D),
              child: framed,
            );
          },
          home: const Gate(),
        ),
      );
}

/// Taille du texte maîtrisée partout :
/// - la taille du texte du téléphone est respectée mais limitée (0,85 à 1,2) pour ne pas casser les écrans.
class ResponsiveFrame extends StatelessWidget {
  final Widget child;
  const ResponsiveFrame({super.key, required this.child});

  static const maxWidth = 560.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final text = mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.2);
    // Plein écran partout (ordinateur compris) : l'accueil passe en barre latérale sur grand écran,
    // et les autres pages se centrent elles-mêmes (voir LenaRoute)
    return MediaQuery(data: mq.copyWith(textScaler: text), child: child);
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
                  // Première ouverture : on prend la langue du téléphone (fr / ar / en) sans écran en plus ;
                  // l'écran de langue ne s'affiche que pour une autre langue. On peut la changer sur l'accueil.
                  if (!L10n.i.hasChosen) {
                    final code = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
                    if (const ['fr', 'ar', 'en'].contains(code)) {
                      Future.microtask(() => L10n.i.set(code));
                    } else {
                      return const DesktopPage(maxWidth: 560, child: LanguageScreen());
                    }
                  }
                  return StreamBuilder<AuthState>(
                    stream: supabase.auth.onAuthStateChange,
                    builder: (_, snap) {
                      if (snap.connectionState == ConnectionState.waiting)
                        return const SplashScreen();
                      final session = supabase.auth.currentSession;
                      // Une clé par compte : changer de compte recharge tout l'accueil (rôle client / pro / livreur)
                      // Sans compte : Lena s'ouvre directement (mode invité), sinon l'écran de bienvenue
                      // Invité (session anonyme) : même écran sans compte, avec ses commandes
                      final guest = session?.user.isAnonymous == true;
                      return session == null || guest
                          ? (GuestMode.enabled || guest
                              ? const ShareListener(child: GuestShell())
                              : const DesktopPage(maxWidth: 560, child: WelcomeScreen()))
                          : ShareListener(child: HomeScreen(key: ValueKey('home-${session.user.id}')));
                    },
                  );
                },
              ),
      );
}
