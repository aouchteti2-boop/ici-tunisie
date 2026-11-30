import 'dart:math' as math;
import 'package:firebase_messaging/firebase_messaging.dart' show AuthorizationStatus;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import '../../core/brand.dart';
import '../../core/config.dart';
import '../../core/category_visual.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/notifier.dart';
import '../../core/push.dart';
import '../../core/online_pay.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../addresses/addresses_screens.dart';
import '../catalog/catalog_repo.dart';
import '../catalog/categories_screens.dart';
import '../geo/geo_picker.dart';
import '../geo/location_controller.dart';
import '../map/map_screen.dart';
import '../search/search_repo.dart';
import '../bookings/booking_screens.dart';
import '../chat/notifications_screen.dart';
import '../chat/notification_prefs.dart';
import '../search/favorites_controller.dart';
import '../subscription/payments_screens.dart';
import '../search/search_screens.dart';
import '../search/pro_profile_screen.dart';
import '../../core/contact.dart' show OpenBadge;
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../pro/pro_screens.dart';
import '../promos/promos.dart';
import '../community/live_screen.dart';
import '../plus/daily.dart' show DailyEntryCard, MyPointsScreen;
import '../requests/sos_screen.dart' show SosEntryCard;
import '../plus/my_prefs.dart' show InterestsScreen, PrivacyScreen;
import '../commerce/product_asks.dart' show ProductAskEntry;
import '../plus/houmti_plus.dart';
import '../plus/reminders.dart';
import '../commerce/cart_screen.dart' show CartButton;
import '../../core/cart.dart';
import '../bookings/next_appointment.dart';

/// Navigation adaptée au rôle : le client voit Accueil / Catégories / Profil, le professionnel Accueil / Profil.
/// Le rôle vient du serveur (table profiles).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _profile;
  bool _failed = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
    // Clients actifs (statistiques admin) : un passage par jour suffit
    supabase.rpc('touch_activity').then((_) {}, onError: (_) {});
    // Son + bannière quand une notification arrive (application ouverte)
    InAppNotifier.i
      ..textOf = notificationText
      ..iconOf = notificationIcon
      ..onOpen = openNotification
      ..onOpenAll = ((ctx) {
        Navigator.push(ctx, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
      })
      ..start();
    // Notifications push (téléphone qui sonne même application fermée)
    PushService.i.start();
    // Retour de la page de paiement en ligne (version web)
    final back = OnlinePay.returnMessage();
    if (back != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showMsg(context, back, error: Uri.base.queryParameters['ok'] != '1');
      });
    }
  }

  @override
  void dispose() {
    AppointmentAlarm.stop();
    InAppNotifier.i.stop();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final uid = supabase.auth.currentUser!.id;
      final data =
          await supabase.from('profiles').select().eq('id', uid).single();
      if (data['role'] != 'professional') {
        FavoritesController.i.ensureLoaded().catchError((_) {});
        ClientActivity.refresh();
        LocationController.i.syncToServer();
        Cart.i.load();
        if (mounted) {
          AppointmentAlarm.start(context);
          // Sans zone, le client ne reçoit pas les offres de sa 7ouma : on la demande une fois
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted || LocationController.i.governorateId != null) return;
            try {
              final z = await supabase.from('client_zones').select().eq('user_id', uid).maybeSingle();
              if (z != null) {
                await LocationController.i.set(z['governorate_id'] as int?, z['delegation_id'] as int?);
                return;
              }
            } catch (_) {}
            if (mounted) askZoneOnce(context);
          });
        }
      }
      if (mounted) setState(() => _profile = data);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('error_generic')),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: Text(tr('retry'))),
            TextButton(onPressed: _logout, child: Text(tr('logout'))),
          ]),
        ),
      );
    }
    final p = _profile;
    if (p == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final isPro = p['role'] == 'professional';
    final pages = <Widget>[
      _HomeTab(
        profile: p,
        isPro: isPro,
        onOpenCategories: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(tr('categories'))),
                    body: const CategoriesTab()))),
        onOpenRequests: () => setState(() => _tab = isPro ? 1 : 2),
        onOpenPromos: () => setState(() => _tab = isPro ? 2 : 1),
      ),
      if (!isPro) ...[
        // Client : 5 onglets (Accueil, Promos, Mes demandes, Favoris, Profil)
        const PromosTab(),
        const RequestsHub(pro: false),
        const FavoritesTab(),
      ] else ...[
        // Pro / commerçant : 4 onglets (Accueil, Demandes, Promos, Profil)
        const RequestsHub(pro: true),
        const MyPromosTab(),
      ],
      _ProfileTab(profile: p, onSaved: _load),
    ];
    final destinations = <NavigationDestination>[
      NavigationDestination(
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: tr('home')),
      if (!isPro) ...[
        NavigationDestination(
            icon: const Icon(Icons.local_offer_outlined),
            selectedIcon: const Icon(Icons.local_offer_rounded),
            label: tr('promos_tab')),
        // « Mes demandes » : le nombre de choses en cours est affiché sur l'icône
        NavigationDestination(
            icon: _CountBadge(child: const Icon(Icons.receipt_long_outlined)),
            selectedIcon: _CountBadge(child: const Icon(Icons.receipt_long_rounded)),
            label: tr('my_requests_tab')),
        NavigationDestination(
            icon: const Icon(Icons.favorite_border),
            selectedIcon: const Icon(Icons.favorite_rounded),
            label: tr('favorites')),
      ] else ...[
        NavigationDestination(
            icon: const Icon(Icons.inbox_outlined),
            selectedIcon: const Icon(Icons.inbox_rounded),
            label: tr('requests_tab')),
        NavigationDestination(
            icon: const Icon(Icons.campaign_outlined),
            selectedIcon: const Icon(Icons.campaign_rounded),
            label: tr('promos_tab')),
      ],
      NavigationDestination(
          icon: const Icon(Icons.person_outline),
          selectedIcon: const Icon(Icons.person_rounded),
          label: tr('profile')),
    ];
    return Scaffold(
      appBar: AppBar(
        // Logo Houmti + (client) le petit calendrier du prochain rendez-vous juste dessous
        title: isPro
            ? const LogoMark()
            : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                const LogoMark(),
                NextAppointmentChip(onTap: () {
                  RequestsHub.openSection.value = 1;
                  setState(() => _tab = 2);
                }),
              ]),
        toolbarHeight: isPro ? 64 : 70,
        actions: [
          if (!isPro) const CartButton(),
          const MessagesButton(),
          const NotificationsBell(),
          const SizedBox(width: 10),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
                  .animate(a),
              child: child),
        ),
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: NavigationBar(
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          tapFeedback();
          setState(() => _tab = i);
        },
        destinations: destinations,
      ),
    );
  }
}

// C10 — Accueil
class _HomeTab extends StatelessWidget {
  final Map<String, dynamic> profile;
  final bool isPro;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenPromos;
  const _HomeTab(
      {required this.profile,
      required this.isPro,
      required this.onOpenCategories,
      required this.onOpenRequests,
      required this.onOpenPromos});

  @override
  Widget build(BuildContext context) {
    final greeting = Row(children: [
      Expanded(
        child: Text('${tr('hello')} ${profile['first_name'] ?? ''}',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
      ),
      StatusBadge(
          label: isPro ? tr('role_pro') : tr('role_client'),
          color: isPro ? AppColors.primary : AppColors.green),
    ]);
    if (isPro)
      return ProHomeTab(
          greeting: greeting,
          onOpenRequests: onOpenRequests,
          onOpenPromos: onOpenPromos);
    final first = ((profile['first_name'] as String?) ?? '').trim();
    void explore(DbRow c) {
      tapFeedback();
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ResultsScreen(
                  filters:
                      SearchFilters.withLocation(categoryId: c['id'] as String),
                  title: nameOf(c))));
    }

    void openHub(String kind) {
      tapFeedback();
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ClientHubScreen(
                    kind: kind,
                    firstName: first,
                    explore: explore,
                    onOpenCategories: onOpenCategories,
                    onOpenRequests: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      onOpenRequests();
                    },
                    onOpenPromos: () {
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      onOpenPromos();
                    },
                  )));
    }

    // Page d'accueil : bonjour animé, zone, puis le choix Commerces / Services et l'explication de Houmti
    return _ClientLanding(firstName: first, onOpenHub: openHub, onOpenPromos: onOpenPromos);
  }
}

/// Accueil du client (1re page) : bonjour animé, recherche, zone, Commerces / Services côte à côte, et « Comment ça marche ».
class _ClientLanding extends StatelessWidget {
  final String firstName;
  final void Function(String kind) onOpenHub;
  final VoidCallback onOpenPromos;
  const _ClientLanding({required this.firstName, required this.onOpenHub, required this.onOpenPromos});

  Widget _choice(
          {required String emoji,
          required String title,
          required String sub,
          required bool lime,
          required VoidCallback onTap}) =>
      Expanded(
        child: Pressable(
          scale: 0.97,
          child: Material(
            color: lime ? AppColors.accent : AppColors.ink,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 56,
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: lime ? AppColors.ink : AppColors.accent,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 28)),
                  ),
                  const SizedBox(height: 14),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(title,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 19, fontWeight: FontWeight.w900, color: lime ? AppColors.onAccent : Colors.white)),
                  ),
                  const SizedBox(height: 4),
                  Text(sub,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: lime ? AppColors.onAccent : Colors.white70)),
                  const SizedBox(height: 12),
                  Row(children: [
                    Text(tr('landing_enter'),
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                            color: lime ? AppColors.onAccent : AppColors.accent)),
                    const SizedBox(width: 4),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: lime ? AppColors.onAccent : AppColors.accent),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          // 1) Bonjour animé + présentation
          _AnimatedHello(firstName: firstName),
          const SizedBox(height: 16),

          // 2) Recherche (avec le bouton Carte)
          FadeSlideIn(delayMs: 100, child: _HomeHero(firstName: firstName, showGreeting: false)),
          const SizedBox(height: 12),
          // 3) Choisir la zone
          FadeSlideIn(
            delayMs: 150,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
                  child: Icon(Icons.location_on_rounded, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('choose_zone'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                    const LocationChip(),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 22),
          // 4) Commerces ou Services, côte à côte
          FadeSlideIn(
            delayMs: 250,
            child: Text(tr('landing_question'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            delayMs: 320,
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _choice(
                    emoji: '🏪',
                    title: tr('commerces_word'),
                    sub: tr('landing_shops_sub'),
                    lime: true,
                    onTap: () => onOpenHub('commerce')),
                const SizedBox(width: 12),
                _choice(
                    emoji: '🛠️',
                    title: tr('services_word'),
                    sub: tr('landing_services_sub'),
                    lime: false,
                    onTap: () => onOpenHub('service')),
              ]),
            ),
          ),
          const SizedBox(height: 22),
          // 5) Offres du jour dans la 7ouma (flash + promos), sous Commerces / Services
          FadeSlideIn(
            delayMs: 380,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionHeader(title: tr('today_offers_title'), subtitle: tr('today_offers_sub')),
              const SizedBox(height: 10),
              HomeOfferBanner(onOpenPromos: onOpenPromos),
              const SizedBox(height: 14),
              const DailyEntryCard(),
              const SizedBox(height: 12),
              const LiveEntryCard(),
              const SizedBox(height: 12),
              const ProductAskEntry(),
              const SizedBox(height: 12),
              const SosEntryCard(),
            ]),
          ),
          // 6) Explication de l'application
          const FadeSlideIn(delayMs: 420, child: _HowItWorks(dismissible: false)),
        ],
      );
}

/// « Bonjour Yassine 👋 » animé (la main fait coucou) + phrase de présentation.
class _AnimatedHello extends StatefulWidget {
  final String firstName;
  const _AnimatedHello({required this.firstName});
  @override
  State<_AnimatedHello> createState() => _AnimatedHelloState();
}

class _AnimatedHelloState extends State<_AnimatedHello> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.firstName;
    return FadeSlideIn(
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text('${tr('hello')}${name.isEmpty ? '' : ' $name'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.dark)),
              ),
              const SizedBox(width: 6),
              AnimatedBuilder(
                animation: _wave,
                builder: (_, child) => Transform.rotate(
                  angle: 0.45 * math.sin(_wave.value * math.pi * 4) * (1 - _wave.value),
                  alignment: const Alignment(0.2, 0.8),
                  child: child,
                ),
                child: const Text('👋', style: TextStyle(fontSize: 28)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(tr('landing_intro'),
                style: TextStyle(fontSize: 15, color: AppColors.textSecondary, height: 1.35)),
          ]),
        ),
        const SizedBox(width: 10),
        const IciMark(size: 56),
      ]),
    );
  }
}

/// Page « Commerces » ou « Services » : demande, catégories (avec photos), offres,
/// puis « Mon espace » qui regroupe le suivi, les besoins, les disponibles, les pros de confiance et les recommandés.
class ClientHubScreen extends StatelessWidget {
  final String kind;
  final String firstName;
  final void Function(DbRow) explore;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenPromos;
  const ClientHubScreen(
      {super.key,
      required this.kind,
      required this.firstName,
      required this.explore,
      required this.onOpenCategories,
      required this.onOpenRequests,
      required this.onOpenPromos});

  @override
  Widget build(BuildContext context) {
    final shops = kind == 'commerce';
    return Scaffold(
      appBar: AppBar(
        title: Text(shops ? '🏪 ${tr('commerces_word')}' : '🛠️ ${tr('services_word')}'),
        actions: [
          IconButton(
            tooltip: tr('map_button'),
            icon: const Icon(Icons.map_rounded),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ExploreScreen(
                        filters: SearchFilters.withLocation()..kind = kind, title: tr('map_around_me_short')))),
          ),
          const NotificationsBell(),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _NearbySection.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          children: [
            // 1) « Chnowa t7tej lyoum ? » → Trouver la solution
            const OneRequestCard(),
            // 2) Catégories juste en dessous (avec photos + « Plus »)
            _CategoriesBlock(onTap: explore, onSeeAll: onOpenCategories, kind: kind),
            // 4) Mon espace : tout ce qui me concerne, regroupé
            _MySpacePanel(kind: kind, onOpenRequests: onOpenRequests),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// « Mon espace » : un seul bloc avec des onglets (Suivi · Besoins · Dispo · Confiance · Recommandés).
class _MySpacePanel extends StatefulWidget {
  final String kind;
  final VoidCallback onOpenRequests;
  const _MySpacePanel({required this.kind, required this.onOpenRequests});
  @override
  State<_MySpacePanel> createState() => _MySpacePanelState();
}

class _MySpacePanelState extends State<_MySpacePanel> {
  // Ouvre sur « Suivi » s'il y a quelque chose en cours, sinon sur « Besoins »
  late int _tab = ClientActivity.total > 0 ? 0 : 1;

  @override
  Widget build(BuildContext context) {
    final shops = widget.kind == 'commerce';
    final tabs = <(IconData, String)>[
      (Icons.track_changes_rounded, tr('panel_tracking')),
      (shops ? Icons.shopping_basket_outlined : Icons.build_outlined, shops ? tr('needs_title') : tr('needs_services_title')),
      (Icons.bolt_rounded, tr('available_now_chip')),
      (Icons.verified_outlined, tr('panel_trusted')),
      (Icons.thumb_up_alt_outlined, tr('panel_reco')),
    ];
    final subtitles = [
      tr('tracking_sub'),
      shops ? tr('needs_sub') : tr('needs_services_sub'),
      tr('available_now_sub'),
      tr('trusted_sub'),
      tr('recommended_sub'),
    ];
    Widget body() => switch (_tab) {
          0 => _ClientTracker(
              inPanel: true,
              onOpen: (section) {
                tapFeedback();
                RequestsHub.openSection.value = section;
                widget.onOpenRequests();
              }),
          1 => DailyNeedsRow(kind: widget.kind, inPanel: true),
          2 => AvailableNowStrip(kind: widget.kind, inPanel: true),
          3 => const TrustedProsSection(inPanel: true),
          _ => _NearbySection(kind: widget.kind, inPanel: true),
        };
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('panel_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final on = i == _tab;
              return Material(
                color: on ? AppColors.accent : AppColors.surface,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () {
                    tapFeedback();
                    setState(() => _tab = i);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(tabs[i].$1, size: 18, color: on ? AppColors.onAccent : AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Text(tabs[i].$2,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: on ? AppColors.onAccent : AppColors.text)),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Text(subtitles[_tab], style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(key: ValueKey(_tab), child: body()),
        ),
        const SizedBox(height: 6),
      ]),
    );
  }
}

/// « Comment ça marche » : 3 étapes simples, affiché jusqu'à ce que le client le ferme.
class _HowItWorks extends StatefulWidget {
  /// false : toujours affiché (page d'accueil), sans bouton pour le fermer
  final bool dismissible;
  const _HowItWorks({this.dismissible = true});
  @override
  State<_HowItWorks> createState() => _HowItWorksState();
}

class _HowItWorksState extends State<_HowItWorks> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    if (!widget.dismissible) {
      _show = true;
      return;
    }
    SharedPreferences.getInstance().then((p) {
      if (mounted && p.getBool('houmti_how_done') != true) setState(() => _show = true);
    }).catchError((_) {});
  }

  Future<void> _close() async {
    setState(() => _show = false);
    try {
      (await SharedPreferences.getInstance()).setBool('houmti_how_done', true);
    } catch (_) {}
  }

  Widget _step(String n, IconData icon, String title, String sub) => Expanded(
        child: Column(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: AppColors.primary),
          ),
          const SizedBox(height: 6),
          Text('$n. $title',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
          Text(sub,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.2)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        Row(children: [
          Expanded(child: Text(tr('home_how_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          if (widget.dismissible)
            IconButton(onPressed: _close, icon: const Icon(Icons.close_rounded), tooltip: tr('close')),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _step('1', Icons.search_rounded, tr('home_how_1'), tr('home_how_1_sub')),
          _step('2', Icons.shopping_bag_outlined, tr('home_how_2'), tr('home_how_2_sub')),
          _step('3', Icons.check_circle_outline_rounded, tr('home_how_3'), tr('home_how_3_sub')),
        ]),
      ]),
    );
  }
}

/// Catégories : bascule Commerces / Services, 6 cartes (3 par ligne) et « Tout voir ».
class _CategoriesBlock extends StatefulWidget {
  final void Function(DbRow) onTap;
  final VoidCallback onSeeAll;
  /// 'commerce' ou 'service' : seulement ce côté, 8 catégories + « Plus »
  final String? kind;
  const _CategoriesBlock({required this.onTap, required this.onSeeAll, this.kind});
  @override
  State<_CategoriesBlock> createState() => _CategoriesBlockState();
}

class _CategoriesBlockState extends State<_CategoriesBlock> {
  final _future = CatalogRepo.categories();
  late bool _shops = widget.kind != 'service';

  Widget _tab(String label, bool on, VoidCallback tap) => Expanded(
        child: GestureDetector(
          onTap: () {
            tapFeedback();
            tap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: on ? AppColors.onPrimary : AppColors.textSecondary)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<DbRow>>(
        future: _future,
        builder: (_, snap) {
          final all = snap.data;
          if (all == null) {
            return snap.hasError
                ? const SizedBox.shrink()
                : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
          }
          final shops = all.where((c) => c['kind'] == 'commerce').toList();
          final services = all.where((c) => (c['kind'] ?? 'service') == 'service').toList();
          final list = (_shops && shops.isNotEmpty) || services.isEmpty ? shops : services;
          if (widget.kind != null) {
            // Page Commerces / Services : 8 catégories + « Plus » (toutes les catégories de ce côté)
            void more() {
              tapFeedback();
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CategoriesKindScreen(
                          kind: widget.kind!, categories: list, onTap: widget.onTap)));
            }
            return Padding(
              padding: const EdgeInsets.only(top: 22),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _SectionTitle(title: tr('categories'), subtitle: tr('categories_sub'), onSeeAll: more),
                const SizedBox(height: 10),
                _CategoryGrid(categories: list, onTap: widget.onTap, max: 8, onMore: list.length > 8 ? more : null),
              ]),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle(title: tr('categories'), subtitle: tr('categories_sub'), onSeeAll: widget.onSeeAll),
              const SizedBox(height: 10),
              if (shops.isNotEmpty && services.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(children: [
                    _tab(tr('commerces_word'), _shops, () => setState(() => _shops = true)),
                    _tab(tr('services_word'), !_shops, () => setState(() => _shops = false)),
                  ]),
                ),
                const SizedBox(height: 12),
              ],
              _CategoryGrid(categories: list, onTap: widget.onTap),
            ]),
          );
        },
      );
}

/// Titre de section de l'accueil (même style partout).
class _SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  const _SectionTitle({required this.title, this.subtitle, this.onSeeAll});
  @override
  Widget build(BuildContext context) => HomeSectionHeader(title: title, subtitle: subtitle, onSeeAll: onSeeAll);
}

/// Petit rond avec le nombre de commandes / réservations / devis en cours.
class _CountBadge extends StatelessWidget {
  final Widget child;
  const _CountBadge({required this.child});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<(int, int, int)>(
        valueListenable: ClientActivity.counts,
        builder: (_, c, __) {
          final n = c.$1 + c.$2 + c.$3;
          return Badge(
            isLabelVisible: n > 0,
            backgroundColor: AppColors.error,
            textColor: Colors.white,
            label: Text('$n'),
            child: child,
          );
        },
      );
}

/// Activité en cours du client (commandes, réservations, devis reçus) : partagée par « Mon suivi » et l'onglet « Mes demandes ».
class ClientActivity {
  static final counts = ValueNotifier<(int, int, int)>((0, 0, 0));
  static int get total => counts.value.$1 + counts.value.$2 + counts.value.$3;

  static Future<void> refresh() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    var orders = 0, bookings = 0, quotes = 0;
    try {
      final rows = await supabase.rpc('my_commerce_orders', params: {'p_as': 'client'}) as List;
      const live = {'pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way'};
      orders = rows.where((o) => live.contains(o['status'])).length;
    } catch (_) {}
    try {
      final rows = await supabase.rpc('my_commerce_bookings', params: {'p_as': 'client'}) as List;
      bookings += rows.where((b) => b['status'] == 'pending' || b['status'] == 'confirmed').length;
    } catch (_) {}
    try {
      final rows = await supabase
          .from('bookings')
          .select('id')
          .eq('client_id', uid)
          .inFilter('status', ['scheduled', 'pro_on_way', 'in_progress']);
      bookings += (rows as List).length;
    } catch (_) {}
    try {
      final rows = await supabase.from('requests').select('id').eq('client_id', uid).eq('status', 'offers_received');
      quotes = (rows as List).length;
    } catch (_) {}
    counts.value = (orders, bookings, quotes);
  }
}

/// « Mon suivi » : 3 cartes claires (commandes, réservations, devis). Un appui ouvre « Mes demandes ».
class _ClientTracker extends StatefulWidget {
  final void Function(int section) onOpen;
  final bool inPanel;
  const _ClientTracker({required this.onOpen, this.inPanel = false});
  @override
  State<_ClientTracker> createState() => _ClientTrackerState();
}

class _ClientTrackerState extends State<_ClientTracker> {
  @override
  void initState() {
    super.initState();
    ClientActivity.refresh();
    _NearbySection._reload.addListener(ClientActivity.refresh);
  }

  @override
  void dispose() {
    _NearbySection._reload.removeListener(ClientActivity.refresh);
    super.dispose();
  }

  Widget _card(IconData icon, int n, String label, int section) {
    final on = n > 0;
    return Expanded(
      child: Pressable(
        child: Material(
          color: on ? AppColors.accent : AppColors.card,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => widget.onOpen(section),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? AppColors.accent : AppColors.border),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 22, color: on ? AppColors.onAccent : AppColors.primary),
                  const Spacer(),
                  Icon(Icons.arrow_forward_ios_rounded, size: 12, color: on ? AppColors.onAccent : AppColors.textSecondary),
                ]),
                const SizedBox(height: 10),
                Text('$n',
                    style: TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w900, height: 1, color: on ? AppColors.onAccent : AppColors.text)),
                const SizedBox(height: 4),
                Text(label,
                    maxLines: 2,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                        color: on ? AppColors.onAccent : AppColors.textSecondary)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: widget.inPanel ? 0 : 20),
        child: ValueListenableBuilder<(int, int, int)>(
          valueListenable: ClientActivity.counts,
          builder: (_, c, __) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!widget.inPanel) ...[
              _SectionTitle(title: tr('my_tracking'), subtitle: tr('tracking_sub')),
              const SizedBox(height: 10),
            ],
            Row(children: [
              _card(Icons.shopping_bag_outlined, c.$1, tr('track_orders'), 0),
              const SizedBox(width: 10),
              _card(Icons.event_available_outlined, c.$2, tr('track_bookings'), 1),
              const SizedBox(width: 10),
              _card(Icons.request_quote_outlined, c.$3, tr('track_quotes'), 2),
            ]),
          ]),
        ),
      );
}

/// « Plus » : toutes les catégories d'un côté (commerces ou services).
class CategoriesKindScreen extends StatelessWidget {
  final String kind;
  final List<DbRow> categories;
  final void Function(DbRow) onTap;
  const CategoriesKindScreen({super.key, required this.kind, required this.categories, required this.onTap});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(kind == 'commerce' ? tr('all_shops_cats') : tr('all_services_cats'))),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          _CategoryGrid(categories: categories, onTap: onTap, max: 999),
        ]),
      );
}

/// Grille de 6 catégories en cartes blanches (3 par ligne).
class _CategoryGrid extends StatelessWidget {
  final List<DbRow> categories;
  final void Function(DbRow) onTap;
  final int max;
  /// Carte « Plus » à la fin (toutes les catégories)
  final VoidCallback? onMore;
  const _CategoryGrid({required this.categories, required this.onTap, this.max = 6, this.onMore});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const columns = 3;
        const spacing = 10.0;
        final tile = (box.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(spacing: spacing, runSpacing: spacing, children: [
          for (final c in categories.take(onMore != null ? max - 1 : max))
            SizedBox(
              width: tile,
              child: Pressable(
                child: Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onTap(c),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(children: [
                        CategoryVisual(category: c, size: tile * 0.52, radius: 14),
                        const SizedBox(height: 8),
                        Text(nameOf(c),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.15)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          if (onMore != null)
            SizedBox(
              width: tile,
              child: Pressable(
                child: Material(
                  color: AppColors.soft,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: onMore,
                    child: Container(
                      height: tile * 0.52 + 52,
                      alignment: Alignment.center,
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.add_circle_outline_rounded, size: tile * 0.3, color: AppColors.primary),
                        const SizedBox(height: 6),
                        Text(tr('more_categories'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// « Près de toi » : quelques commerces et pros de la zone choisie (rechargés quand la zone change).
class _NearbySection extends StatefulWidget {
  final String? kind;
  final bool inPanel;
  const _NearbySection({this.kind, this.inPanel = false});
  static final _reload = ValueNotifier<int>(0);
  static Future<void> refresh() async {
    _reload.value++;
  }
  @override
  State<_NearbySection> createState() => _NearbySectionState();
}

class _NearbySectionState extends State<_NearbySection> {
  late Future<List<DbRow>> _future = _fetch();

  Future<List<DbRow>> _fetch() =>
      SearchRepo.search(SearchFilters.withLocation()..kind = widget.kind, limit: 8);

  void _reload() {
    if (mounted) setState(() => _future = _fetch());
  }

  @override
  void initState() {
    super.initState();
    LocationController.i.addListener(_reload);
    _NearbySection._reload.addListener(_reload);
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_reload);
    _NearbySection._reload.removeListener(_reload);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<DbRow>>(
        future: _future,
        builder: (context, snap) {
          final items = snap.data;
          if (widget.inPanel) {
            if (items == null && !snap.hasError) {
              return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
            }
            if (items == null || items.isEmpty) return panelEmpty(tr('panel_empty_reco'), Icons.storefront_outlined);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final p in items.take(5))
                Padding(padding: const EdgeInsets.only(bottom: 10), child: _RecoTile(pro: p)),
              TextButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ResultsScreen(
                            filters: SearchFilters.withLocation()..kind = widget.kind,
                            title: tr('recommended_for_you')))),
                child: Text(tr('see_all')),
              ),
            ]);
          }
          if (snap.hasError || items == null || items.isEmpty) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle(
                title: tr('recommended_for_you'),
                subtitle: tr('recommended_sub'),
                onSeeAll: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ResultsScreen(
                            filters: SearchFilters.withLocation()..kind = widget.kind,
                            title: tr('recommended_for_you')))),
              ),
              const SizedBox(height: 10),
              for (final p in items.take(4))
                Padding(padding: const EdgeInsets.only(bottom: 10), child: _RecoTile(pro: p)),
            ]),
          );
        },
      );
}

/// En-tête de l'accueil client : bonjour + quartier, puis la recherche et la carte.
class _HomeHero extends StatelessWidget {
  final String firstName;
  /// false : seulement la recherche + le bouton Carte (le bonjour est affiché ailleurs)
  final bool showGreeting;
  const _HomeHero({required this.firstName, this.showGreeting = true});

  void _search(BuildContext context, [String q = '']) {
    tapFeedback();
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => SearchScreen(initial: q)));
  }

  @override
  Widget build(BuildContext context) {
    final initial = firstName.isEmpty ? 'H' : firstName.characters.first.toUpperCase();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (showGreeting) ...[
      Row(children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
          child: Text(initial,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.onAccent)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tr('hello')}${firstName.isEmpty ? '' : ' $firstName'} 👋',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const LocationChip(),
          ]),
        ),
      ]),
      const SizedBox(height: 14),
      ],
      Row(children: [
        Expanded(
          child: Pressable(
            scale: 0.98,
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _search(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(children: [
                    Icon(Icons.search_rounded, size: 24, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(tr('search_hint_smart'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 15))),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Bouton « Carte » bien visible (icône + mot)
        Material(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              tapFeedback();
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ExploreScreen(
                          filters: SearchFilters.withLocation(), title: tr('map_around_me_short'))));
            },
            child: SizedBox(
              height: 54,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.map_rounded, color: AppColors.onAccent, size: 24),
                  const SizedBox(width: 6),
                  Text(tr('map_button'),
                      style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 14)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    ]);
  }
}

/// Ligne « Recommandé » : photo, nom, catégorie, ouvert/fermé, note, distance.
class _RecoTile extends StatelessWidget {
  final DbRow pro;
  const _RecoTile({required this.pro});

  @override
  Widget build(BuildContext context) {
    final photo = (pro['photo_path'] as String?) ?? (pro['cover_path'] as String?);
    final mainCat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    final commerce = pro['account_kind'] == 'commerce';
    final rated = ((pro['rating_count'] as num?) ?? 0) > 0;
    final promos = ((pro['promo_count'] as num?) ?? 0) > 0;
    Widget fallback() => mainCat == null
        ? Container(
            color: AppColors.soft,
            child: Icon(commerce ? Icons.storefront_rounded : Icons.handyman_rounded, color: AppColors.primary))
        : CategoryVisual(category: mainCat, size: 56, radius: 0);
    return Pressable(
      scale: 0.98,
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            tapFeedback();
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
          },
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: photo == null
                      ? fallback()
                      : Image.network(publicPhotoUrl(photo),
                          fit: BoxFit.cover, errorBuilder: (context, error, stack) => fallback()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Text((pro['business_name'] as String?) ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                    if (promos)
                      Container(
                        margin: const EdgeInsetsDirectional.only(start: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(20)),
                        child: Text(tr('promo_word'),
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.onAccent)),
                      ),
                  ]),
                  if (mainCat != null)
                    Text(nameOf(mainCat),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (commerce) ...[OpenBadge(open: pro['open_now'] == true), const SizedBox(width: 8)],
                    if (rated) ...[
                      const Icon(Icons.star_rounded, size: 15, color: AppColors.gold),
                      Text(' ${pro['rating_avg']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ],
                    const Spacer(),
                    if (pro['distance_km'] != null)
                      Text('${pro['distance_km']} ${tr('km')}',
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ProfileTab extends StatefulWidget {
  final Map<String, dynamic> profile;
  final VoidCallback onSaved;
  const _ProfileTab({required this.profile, required this.onSaved});
  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  final _form = GlobalKey<FormState>();
  late final _first =
      TextEditingController(text: widget.profile['first_name'] ?? '');
  late final _last =
      TextEditingController(text: widget.profile['last_name'] ?? '');
  late final _phone =
      TextEditingController(text: widget.profile['phone'] ?? '');
  bool _loading = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await supabase.from('profiles').update({
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'phone': normalizeTnPhone(_phone.text),
        'language': L10n.i.locale.languageCode,
      }).eq('id', supabase.auth.currentUser!.id);
      widget.onSaved();
      if (mounted) showMsg(context, tr('saved'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.all(24), children: [
        _ProfileHeader(profile: widget.profile),
        const SizedBox(height: 20),
        // Pro / commerçant : tous les réglages de la fiche et de la boutique ici
        if (widget.profile['role'] == 'professional') const ProSettingsSection(),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
          child: Text(tr('settings_account'),
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: AppColors.textSecondary)),
        ),
        Form(
          key: _form,
          child: Column(children: [
            AppField(
                controller: _first,
                label: tr('first_name'),
                validator: vRequired),
            AppField(
                controller: _last,
                label: tr('last_name'),
                validator: vRequired),
            AppField(
                controller: _phone,
                label: tr('phone'),
                validator: vPhone,
                keyboard: TextInputType.phone),
          ]),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading:
              Icon(Icons.location_on_outlined, color: AppColors.primary),
          title: Text(tr('my_addresses')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const AddressesScreen())),
        ),
        const _NotifTile(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.dynamic_feed_rounded, color: AppColors.primary),
          title: Text(tr('live_title')),
          subtitle: Text(tr(widget.profile['role'] == 'professional' ? 'live_pro_hint' : 'live_hint')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => LiveScreen(isPro: widget.profile['role'] == 'professional'))),
        ),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.interests_rounded, color: AppColors.primary),
            title: Text(tr('interests_title')),
            subtitle: Text(tr('interests_tile_sub')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const InterestsScreen())),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.privacy_tip_outlined, color: AppColors.primary),
          title: Text(tr('privacy_title')),
          subtitle: Text(tr('privacy_tile_sub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen())),
        ),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.card_giftcard_rounded, color: AppColors.primary),
            title: Text(tr('points_title')),
            subtitle: Text(tr('points_rule')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyPointsScreen())),
          ),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.account_balance_wallet_outlined,
                color: AppColors.primary),
            title: Text(tr('my_wallet')),
            subtitle: Text(tr('my_wallet_sub')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const WalletScreen())),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.notifications_active_outlined, color: AppColors.primary),
          title: Text(tr('notif_prefs_title')),
          subtitle: Text(tr('notif_prefs_sub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => NotificationPrefsScreen(isPro: widget.profile['role'] == 'professional'))),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.notifications_active_outlined, color: AppColors.primary),
          title: Text(tr('rem_title')),
          subtitle: Text(tr('rem_tile_sub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const RemindersScreen())),
        ),
        const Divider(),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(tr('language'))),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'fr', label: Text('Français')),
            ButtonSegment(value: 'ar', label: Text('العربية')),
            ButtonSegment(value: 'en', label: Text('English'))
          ],
          selected: {L10n.i.locale.languageCode},
          onSelectionChanged: (s) => L10n.i.set(s.first),
        ),
        const SizedBox(height: 16),
        // Apparence : noir ou blanc (enregistré sur le téléphone)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(tr('appearance'))),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: true, icon: const Icon(Icons.dark_mode_rounded), label: Text(tr('theme_dark'))),
            ButtonSegment(value: false, icon: const Icon(Icons.light_mode_rounded), label: Text(tr('theme_light'))),
          ],
          selected: {AppTheme.dark},
          onSelectionChanged: (s) => AppTheme.setDark(s.first),
        ),
        const SizedBox(height: 20),
        AppButton(label: tr('save'), loading: _loading, onPressed: _save),
        const SizedBox(height: 12),
        AppButton(label: tr('logout'), secondary: true, onPressed: _logout),
        const SizedBox(height: 28),
        Center(
          child: TextButton.icon(
            style:
                TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
            onPressed: _deleteAccount,
            icon: const Icon(Icons.delete_forever_outlined, size: 20),
            label: Text(tr('delete_account')),
          ),
        ),
      ]);

  /// Suppression du compte (demandée par Google Play / App Store) : confirmation, puis fonction serveur.
  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.warning_amber_rounded,
            color: AppColors.primary, size: 44),
        title: Text(tr('delete_account')),
        content: Text(tr('delete_account_text')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('delete_forever'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _loading = true);
    try {
      await PushService.i.forget();
      final res = await supabase.functions.invoke('delete-account');
      final data = res.data;
      if (data is Map && data['ok'] == true) {
        if (mounted) showMsg(context, tr('account_deleted'));
        await supabase.auth.signOut();
        return;
      }
      if (mounted)
        showMsg(
            context,
            data is Map && data['error'] is String
                ? data['error'] as String
                : tr('error_generic'),
            error: true);
    } catch (e) {
      var msg = tr('error_generic');
      if (e is FunctionException) {
        final d = e.details;
        if (d is Map && d['error'] is String) msg = d['error'] as String;
      }
      if (mounted) showMsg(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  final Map<String, dynamic> profile;
  const _ProfileHeader({required this.profile});
  @override
  Widget build(BuildContext context) {
    final name =
        '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'.trim();
    final initials = name.isEmpty
        ? '?'
        : name
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .take(2)
            .map((w) => w.characters.first.toUpperCase())
            .join();
    final isPro = profile['role'] == 'professional';
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: AppColors.ink,
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
                color: AppColors.card, shape: BoxShape.circle),
            child: FutureBuilder<String?>(
              // Le professionnel voit sa photo ; le client voit ses initiales
              future: isPro
                  ? supabase
                      .from('professional_profiles')
                      .select('photo_path')
                      .eq('user_id', supabase.auth.currentUser!.id)
                      .maybeSingle()
                      .then((r) => r?['photo_path'] as String?)
                  : Future<String?>.value(null),
              builder: (context, snap) {
                final photo = snap.data;
                return CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.soft,
                  backgroundImage: photo == null
                      ? null
                      : NetworkImage(publicPhotoUrl(photo)),
                  child: photo == null
                      ? Text(initials,
                          style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w900,
                              fontSize: 20))
                      : null,
                );
              },
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.isEmpty ? tr('profile') : name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(isPro ? tr('role_pro') : tr('role_client'),
                  style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          const IciMark(size: 34, color: Colors.white, badge: false),
        ]),
      ),
    );
  }
}

Future<void> _logout() async {
  await PushService.i.forget();
  await supabase.auth.signOut();
}


/// « Activer les notifications » : visible tant qu'elles ne sont pas autorisées.
/// Sur le web (surtout iPhone), le navigateur exige que l'utilisateur touche un bouton.
class _NotifTile extends StatefulWidget {
  const _NotifTile();
  @override
  State<_NotifTile> createState() => _NotifTileState();
}

class _NotifTileState extends State<_NotifTile> {
  AuthorizationStatus? _status;
  bool _checked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    PushService.i.status().then((s) {
      if (mounted) setState(() { _status = s; _checked = true; });
    });
  }

  bool get _ok => _status == AuthorizationStatus.authorized || _status == AuthorizationStatus.provisional;

  Future<void> _enable() async {
    if (_status == null) {
      showMsg(context, tr('notif_ios_install'));
      return;
    }
    if (_status == AuthorizationStatus.denied) {
      showMsg(context, tr('notif_blocked'), error: true);
      return;
    }
    setState(() => _busy = true);
    final s = await PushService.i.enableFromTap();
    if (!mounted) return;
    setState(() { _status = s; _busy = false; });
    final ok = s == AuthorizationStatus.authorized || s == AuthorizationStatus.provisional;
    showMsg(context, ok ? tr('notif_enabled_ok') : tr('notif_blocked'), error: !ok);
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || _ok || (!kIsWeb && _status == null) || !PushService.i.enabled) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(Icons.notifications_active_outlined, color: AppColors.accentDark),
      title: Text(tr('notif_enable'), style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(_status == null ? tr('notif_ios_install') : tr('notif_enable_sub')),
      trailing: _busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.chevron_right),
      onTap: _busy ? null : _enable,
    );
  }
}


/// « Offres de ma 7ouma » : recevoir (ou non) une notification quand un commerce de la zone publie une offre.
