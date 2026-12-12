import '../calls/call_history.dart';
import '../calls/callkit.dart';
import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../chat/lena_chat.dart';
import 'client_home.dart';
import '../../core/acting_shop.dart';
import '../../core/client_mode.dart';
import '../commerce/commerce_products.dart' show CommerceProductsScreen;
import '../commerce/team.dart';
import '../commerce/shop_growth.dart' show ShopGrowthSection;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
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
import '../community/live_screen.dart';
import '../plus/daily.dart' show MyPointsScreen;
import '../plus/my_prefs.dart' show PrivacyScreen;
import '../plus/houmti_plus.dart';
import '../plus/reminders.dart';
import '../commerce/cart_screen.dart' show CartButton;
import '../../core/cart.dart';
import '../bookings/next_appointment.dart';
import '../../core/art.dart';
import '../../core/glass.dart';
import '../../core/notif_prompt.dart';
import '../drivers/drivers.dart';
import '../commerce/group_recurring.dart' show GroupOrderScreen;
import '../plus/quartier_plus.dart' show QuartierPlusHome;
import '../../core/guided_tour.dart';
import '../../core/home_hero.dart';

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
  bool _livePromos = false;
  /// Commerçant (pas pro des services) : 4 onglets Accueil · Commandes · Produits · Profil
  bool _isCommerce = false;
  // Visite guidée (première connexion)
  final _tourNav = GlobalKey();
  final _tourMsg = GlobalKey();
  final _tourBell = GlobalKey();
  bool _tourAsked = false;

  List<TourStep> _tourSteps(String role) {
    if (role == 'driver') {
      return [
        TourStep(emoji: '🛵', title: tr('tour2_drv_welcome_t'), body: tr('tour2_drv_welcome_b')),
        TourStep(target: HomeTourKeys.drvSwitch, emoji: '🟢', title: tr('tour2_drv_switch_t'), body: tr('tour2_drv_switch_b')),
        TourStep(target: HomeTourKeys.drvMap, emoji: '🗺️', title: tr('tour2_drv_map_t'), body: tr('tour2_drv_map_b')),
        TourStep(target: HomeTourKeys.drvStats, emoji: '💰', title: tr('tour2_drv_stats_t'), body: tr('tour2_drv_stats_b')),
        TourStep(target: _tourNav, navIndex: 1, navCount: 3, emoji: '🧾', title: tr('dj_mine'), body: tr('tour2_drv_mine_b')),
        TourStep(target: _tourNav, navIndex: 2, navCount: 3, emoji: '👤', title: tr('profile'), body: tr('tour2_drv_profile_b')),
        TourStep(target: _tourBell, emoji: '🔔', title: tr('notifications'), body: tr('tour2_drv_bell_b')),
      ];
    }
    final isPro = role == 'professional';
    if (isPro) {
      return [
        TourStep(emoji: '👋', title: tr('tour_welcome_t'), body: tr('tour2_pro_welcome_b')),
        TourStep(target: HomeTourKeys.proTodo, emoji: '🔥', title: tr('todo_now'), body: tr('tour2_pro_todo_b')),
        TourStep(target: HomeTourKeys.proTools, emoji: '🧰', title: tr('activity'), body: tr('tour2_pro_tools_b')),
        if (_isCommerce) ...[
          TourStep(target: _tourNav, navIndex: 1, emoji: '🛍️', title: tr('orders_tab'), body: tr('cm_tour_orders_b')),
          TourStep(target: _tourNav, navIndex: 2, emoji: '📦', title: tr('cm_products_tab'), body: tr('cm_tour_products_b')),
          TourStep(emoji: '🔁', title: tr('cm_pill'), body: tr('cm_tour_switch_b')),
        ] else ...[
          TourStep(target: _tourNav, navIndex: 1, emoji: '📥', title: tr('requests_tab'), body: tr('tour_req_pro_b')),
          TourStep(target: _tourNav, navIndex: 2, emoji: '📣', title: tr('live_tab'), body: tr('tour_live_pro_b')),
        ],
        TourStep(target: _tourNav, navIndex: 3, emoji: '👤', title: tr('profile'), body: tr('tour_profile_pro_b')),
        TourStep(target: _tourBell, emoji: '🔔', title: tr('notifications'), body: tr('tour_notif_b')),
      ];
    }
    return [
      TourStep(emoji: '👋', title: tr('tour_welcome_t'), body: tr('tour_welcome_b')),
      TourStep(target: HomeTourKeys.offers, emoji: '🔎', title: tr('search'), body: tr('tour3_search_b')),
      TourStep(target: HomeTourKeys.choices, emoji: '🛍️', title: tr('categories'), body: tr('tour3_cats_b')),
      TourStep(target: HomeTourKeys.map, emoji: '📍', title: tr('ch_near'), body: tr('tour3_near_b')),
      TourStep(target: _tourNav, navIndex: 1, emoji: '🗺️', title: tr('map_tab'), body: tr('tour3_map_b')),
      TourStep(target: _tourNav, navIndex: 2, emoji: '🛍️', title: tr('orders_tab'), body: tr('tour3_orders_b')),
      TourStep(target: _tourNav, navIndex: 3, emoji: '👤', title: tr('profile'), body: tr('tour_profile_b')),
      TourStep(target: _tourBell, emoji: '🔔', title: tr('notifications'), body: tr('tour_notif_b')),
    ];
  }

  /// Visite guidée : automatiquement à la première connexion, ou depuis le Profil (« Revoir la visite »)
  void _startTour({bool force = false}) {
    final p = _profile;
    final uid = supabase.auth.currentUser?.id;
    if (p == null || uid == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (force) setState(() => _tab = 0);
      // On laisse la page d'accueil charger ses données avant d'éclairer ses éléments
      Future.delayed(const Duration(milliseconds: 1400), () {
        if (mounted) GuidedTour.maybeShow(context, uid, _tourSteps((p['role'] as String?) ?? 'client'), force: force);
      });
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
    // Entrée / sortie d'une boutique (équipe) : tout l'écran change d'identité
    ActingShop.i.addListener(_onActing);
    // Passage mode commerçant ⇄ mode client : on recharge comme un autre compte
    ClientMode.i.addListener(_onClientMode);
    // Clients actifs (statistiques admin) : un passage par jour suffit
    supabase.rpc('touch_activity').then((_) {}, onError: (_) {});
    // Pastille « nouveautés » sur l'onglet Houmti Live
    LiveUnread.i.start();
    // Son + bannière quand une notification arrive (application ouverte)
    InAppNotifier.i
      ..textOf = notificationText
      ..iconOf = notificationIcon
      ..onOpen = openNotification
      ..onOpenAll = ((ctx) {
        Navigator.push(ctx, LenaRoute(builder: (_) => const NotificationsScreen()));
      })
      ..start();
    // Notifications push (téléphone qui sonne même application fermée)
    PushService.i.start();
    // Android : écran d'appel natif (Répondre / Refuser) même app fermée
    CallKit.init();
    // Retour de la page de paiement en ligne (version web)
    final back = OnlinePay.returnMessage();
    if (back != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showMsg(context, back, error: Uri.base.queryParameters['ok'] != '1');
      });
    }
  }

  void _onActing() {
    if (!mounted) return;
    setState(() {
      _profile = null;
      _tab = 0;
    });
    _load();
  }

  void _onClientMode() {
    if (!mounted) return;
    setState(() => _tab = 0);
    final p = _profile;
    if (p != null && ClientMode.i.on) _initClient(myUid);
  }

  @override
  void dispose() {
    ClientMode.i.removeListener(_onClientMode);
    ActingShop.i.removeListener(_onActing);
    AppointmentAlarm.stop();
    InAppNotifier.i.stop();
    LiveUnread.i.stop();
    super.dispose();
  }

  bool _restored = false;

  Future<void> _load() async {
    setState(() => _failed = false);
    if (!_restored) {
      _restored = true;
      await ActingShop.i.restore();
    }
    try {
      final uid = myUid;
      Map<String, dynamic> data;
      try {
        data = await supabase.from('profiles').select().eq('id', uid).single();
      } catch (e) {
        // Retiré de l'équipe entre-temps : on revient sur son propre compte
        if (!ActingShop.i.active) rethrow;
        await ActingShop.i.exit();
        return;
      }
      var isCommerce = false;
      final canSwitch = data['role'] == 'professional' || data['role'] == 'driver';
      if (canSwitch && !ActingShop.i.active) await ClientMode.i.load();
      if (data['role'] == 'professional') {
        try {
          final k = await supabase.from('professional_profiles').select('account_kind').eq('user_id', uid).maybeSingle();
          isCommerce = k?['account_kind'] == 'commerce';
        } catch (_) {}
      }
      if (data['role'] == 'client' || (canSwitch && ClientMode.i.on && !ActingShop.i.active)) _initClient(uid);
      _isCommerce = isCommerce;
      // Bouton « retour » du bandeau orange en mode client
      ClientMode.i.backKey = data['role'] == 'driver' ? 'cm_back_driver' : (isCommerce ? 'cm_back' : 'cm_back_pro');
      if (mounted) setState(() => _profile = data);
      _openShortcut(data['role'] as String?);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Ce qu'il faut pour utiliser l'app en client : favoris, panier, zone, rappel des rendez-vous
  void _initClient(String uid) {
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

  bool _shortcutDone = false;

  /// Raccourcis de l'icône (appui long sur l'icône Houmti) : ?go=drivers | orders | deliveries
  void _openShortcut(String? role) {
    if (_shortcutDone) return;
    _shortcutDone = true;
    final group = Uri.base.queryParameters['group'];
    if (group != null && group.trim().length >= 4 && role != 'driver') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(context, LenaRoute(builder: (_) => GroupOrderScreen(code: group.trim())));
      });
      return;
    }
    // Lien d'une page boutique publique (lena.tn/s/…) : ouvrir la boutique
    final shop = Uri.base.queryParameters['shop'];
    if (shop != null && RegExp(r'^[0-9a-f-]{36}$').hasMatch(shop)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: shop)));
      });
      return;
    }
    final go = Uri.base.queryParameters['go'];
    if (go == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (go == 'drivers' && role != 'driver') {
        Navigator.push(context, LenaRoute(builder: (_) => const DriversScreen()));
      } else if (go == 'deliveries') {
        if (role == 'driver') {
          setState(() => _tab = 1);
        } else {
          Navigator.push(context, LenaRoute(builder: (_) => const MyDeliveriesScreen()));
        }
      } else if (go == 'orders' && role != 'driver') {
        setState(() => _tab = role == 'professional' ? 1 : 2);
      }
    });
  }

  Widget _driverScaffold(Map<String, dynamic> p) {
    final tab = _tab.clamp(0, 2);
    final pages = <Widget>[
      const DriverHomeTab(),
      const DriverCoursesTab(),
      _ProfileTab(profile: p, onSaved: _load, onTour: () => _startTour(force: true)),
    ];
    if (!_tourAsked) {
      _tourAsked = true;
      _startTour();
    }
    return Scaffold(
      extendBody: true,
      appBar: GlassAppBar(
        title: const LogoMark(),
        toolbarHeight: 64,
        actions: [
          KeyedSubtree(key: _tourMsg, child: const MessagesButton()),
          KeyedSubtree(key: _tourBell, child: const NotificationsBell()),
          const SizedBox(width: 10),
        ],
      ),
      body: KeyedSubtree(key: ValueKey('drv$tab'), child: pages[tab]),
      bottomNavigationBar: GlassNavBar(
        child: NavigationBar(
          key: _tourNav,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: tab,
          onDestinationSelected: (i) {
            tapFeedback();
            setState(() => _tab = i);
          },
          destinations: [
            NavigationDestination(
                icon: const Icon(Icons.two_wheeler_outlined),
                selectedIcon: const Icon(Icons.two_wheeler_rounded),
                label: tr('nav_courses')),
            NavigationDestination(
                icon: const Icon(Icons.receipt_long_outlined),
                selectedIcon: const Icon(Icons.receipt_long_rounded),
                label: tr('dj_mine')),
            NavigationDestination(
                icon: const Icon(Icons.account_circle_outlined),
                selectedIcon: const Icon(Icons.account_circle_rounded),
                label: tr('profile')),
          ],
        ),
      ),
    );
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
    final realProfile = _profile;
    if (realProfile == null)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    // Mode client : le commerçant / pro voit exactement l'app client (son compte reste le même)
    final clientMode = (realProfile['role'] == 'professional' || realProfile['role'] == 'driver') &&
        ClientMode.i.on &&
        !ActingShop.i.active;
    final p = clientMode ? {...realProfile, 'role': 'client'} : realProfile;
    final isPro = p['role'] == 'professional';
    final shopTabs = isPro && _isCommerce;
    // Livreur : son propre espace (courses disponibles, mes courses, profil)
    if (p['role'] == 'driver') return _driverScaffold(p);
    if (!_tourAsked) {
      _tourAsked = true;
      _startTour();
    }
    final pages = <Widget>[
      _HomeTab(
        profile: p,
        isPro: isPro,
        onOpenCategories: () => Navigator.push(
            context,
            LenaRoute(
                builder: (_) => Scaffold(
                    appBar: GlassAppBar(title: Text(tr('categories'))),
                    body: const CategoriesTab()))),
        onOpenRequests: () => setState(() => _tab = isPro ? 1 : 2),
        onOpenProfile: () => setState(() => _tab = 3),
        onOpenPromos: () {
          if (isPro && !shopTabs) {
            setState(() {
              _livePromos = true;
              _tab = 2;
            });
          } else {
            Navigator.push(context, LenaRoute(
                builder: (_) => Scaffold(appBar: AppBar(title: Text(tr('live_tab'))), body: const LiveScreen(embedded: true, openPromos: true))));
          }
        },
      ),
      if (!isPro) ...[
        // Client : 4 onglets simples (Accueil, Carte, Commandes, Profil) ; Live est dans le Profil
        ExploreView(initial: SearchFilters.withLocation()),
        const RequestsHub(pro: false),
      ] else if (shopTabs) ...[
        // Commerçant : 4 onglets simples (Accueil, Commandes, Produits, Profil)
        const RequestsHub(pro: true),
        const CommerceProductsScreen(),
      ] else ...[
        // Pro des services : 4 onglets (Accueil, Demandes, Live + promos, Profil)
        const RequestsHub(pro: true),
        LiveScreen(key: ValueKey(_livePromos), isPro: true, embedded: true, openPromos: _livePromos),
      ],
      _ProfileTab(profile: p, onSaved: _load, onTour: () => _startTour(force: true)),
    ];
    final destinations = <NavigationDestination>[
      NavigationDestination(
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: tr('home')),
      if (!isPro) ...[
        NavigationDestination(
            icon: const Icon(Icons.map_outlined),
            selectedIcon: const Icon(Icons.map_rounded),
            label: tr('map_tab')),
        // « Commandes » : commandes, réservations et demandes ; le nombre en cours est sur l'icône
        NavigationDestination(
            icon: _CountBadge(child: const Icon(Icons.shopping_bag_outlined)),
            selectedIcon: _CountBadge(child: const Icon(Icons.shopping_bag_rounded)),
            label: tr('orders_tab')),
      ] else if (shopTabs) ...[
        NavigationDestination(
            icon: const Icon(Icons.shopping_bag_outlined),
            selectedIcon: const Icon(Icons.shopping_bag_rounded),
            label: tr('orders_tab')),
        NavigationDestination(
            icon: const Icon(Icons.inventory_2_outlined),
            selectedIcon: const Icon(Icons.inventory_2_rounded),
            label: tr('cm_products_tab')),
      ] else ...[
        NavigationDestination(
            icon: const Icon(Icons.inbox_outlined),
            selectedIcon: const Icon(Icons.inbox_rounded),
            label: tr('requests_tab')),
        NavigationDestination(
            icon: const LiveTabIcon(),
            selectedIcon: const LiveTabIcon(selected: true),
            label: tr('live_tab')),
      ],
      NavigationDestination(
          icon: const Icon(Icons.account_circle_outlined),
          selectedIcon: const Icon(Icons.account_circle_rounded),
          label: tr('profile')),
    ];
    final wide = DesktopPage.wide(context);
    void onNav(int i) {
      tapFeedback();
      if (isPro && !shopTabs && i == 2) LiveUnread.i.markSeen();
      setState(() {
        if (i != _tab) _livePromos = false;
        _tab = i;
      });
    }
    final Widget tabBody = AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, 0.03), end: Offset.zero)
                  .animate(a),
              child: child),
        ),
        child: KeyedSubtree(
          key: ValueKey(_tab),
          // Accueil et Profil défilent sous la barre du haut ; les autres onglets commencent juste dessous
          child: _tab == 0 || _tab == pages.length - 1 || (shopTabs && _tab == 2)
              ? pages[_tab]
              : Builder(
                  builder: (ctx) => Padding(
                    padding: EdgeInsets.only(top: MediaQuery.paddingOf(ctx).top),
                    child: MediaQuery.removePadding(context: ctx, removeTop: true, child: pages[_tab]),
                  ),
                ),
        ),
      );
    final scaffold = Scaffold(
      // Le contenu passe sous la barre du bas en verre (effet transparent) ; les listes gardent une marge en bas
      extendBody: true,
      // … et sous la barre du haut (arrondie, transparente quand on défile)
      extendBodyBehindAppBar: true,
      appBar: shopTabs && _tab == 2
          ? null
          : GlassAppBar(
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
          KeyedSubtree(key: _tourMsg, child: const MessagesButton()),
          KeyedSubtree(key: _tourBell, child: const NotificationsBell()),
          const SizedBox(width: 10),
        ],
      ),
      body: wide
          ? Builder(
              builder: (ctx) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Ordinateur : barre latérale à la place de la barre du bas
                Container(
                  color: AppColors.card,
                  padding: EdgeInsets.only(top: MediaQuery.paddingOf(ctx).top),
                  child: NavigationRail(
                    key: _tourNav,
                    extended: MediaQuery.sizeOf(ctx).width >= 1200,
                    minExtendedWidth: 220,
                    backgroundColor: AppColors.card,
                    labelType: MediaQuery.sizeOf(ctx).width >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                    selectedIndex: _tab,
                    onDestinationSelected: onNav,
                    destinations: [
                      for (final d in destinations)
                        NavigationRailDestination(icon: d.icon, selectedIcon: d.selectedIcon, label: Text(d.label)),
                    ],
                  ),
                ),
                VerticalDivider(width: 1, color: AppColors.border),
                Expanded(
                  child: (!isPro && _tab == 1)
                      ? tabBody
                      : LayoutBuilder(builder: (lc, c) {
                          // Contenu centré dans une colonne confortable (la carte reste en plein écran)
                          final w = c.maxWidth.clamp(0.0, 980.0);
                          final mq = MediaQuery.of(lc);
                          return ColoredBox(
                            color: AppColors.bg,
                            child: Center(
                              child: SizedBox(
                                width: w,
                                child: MediaQuery(data: mq.copyWith(size: Size(w, mq.size.height)), child: tabBody),
                              ),
                            ),
                          );
                        }),
                ),
              ]),
            )
          : tabBody,
      // Barre du bas flottante en verre (style iOS) — téléphone et tablette
      bottomNavigationBar: wide
          ? null
          : GlassNavBar(
              child: NavigationBar(
                key: _tourNav,
                labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                selectedIndex: _tab,
                onDestinationSelected: onNav,
                destinations: destinations,
              ),
            ),
    );
    if (clientMode) {
      // Bandeau orange « Tu es en mode client · Ma boutique » au-dessus de tout
      return Column(children: [
        const ClientModeBanner(),
        Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: scaffold)),
      ]);
    }
    if (!ActingShop.i.active) return scaffold;
    // Membre de l'équipe : bandeau « Boutique · rôle · Quitter » au-dessus de tout
    return Column(children: [
      ActingBanner(onExit: () {}),
      Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: scaffold)),
    ]);
  }
}

// C10 — Accueil
class _HomeTab extends StatelessWidget {
  final Map<String, dynamic> profile;
  final bool isPro;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenRequests;
  final VoidCallback onOpenPromos;
  final VoidCallback? onOpenProfile;
  const _HomeTab(
      {required this.profile,
      required this.isPro,
      required this.onOpenCategories,
      required this.onOpenRequests,
      required this.onOpenPromos,
      this.onOpenProfile});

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
          LenaRoute(
              builder: (_) => ResultsScreen(
                  filters:
                      SearchFilters.withLocation(categoryId: c['id'] as String),
                  title: nameOf(c))));
    }

    void openHub(String kind) {
      tapFeedback();
      Navigator.push(
          context,
          LenaRoute(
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
    return ClientHome(firstName: first, onOpenAll: onOpenCategories, onOpenProfile: onOpenProfile);
  }
}

/// Accueil du client (1re page) : bonjour animé, recherche, zone, Commerces / Services côte à côte, et « Comment ça marche ».
class _ClientLanding extends StatelessWidget {
  final String firstName;
  final void Function(String kind) onOpenHub;
  final VoidCallback onOpenPromos;
  const _ClientLanding({required this.firstName, required this.onOpenHub, required this.onOpenPromos});

  /// Tuile simple : symbole dans un carré, nom dessous (la première en bleu Lena)
  Widget _choice(IconData icon, String title, bool main, VoidCallback onTap) => Expanded(
        child: Pressable(
          scale: 0.97,
          child: Material(
            color: AppColors.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: AppColors.border)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                tapFeedback();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                child: Column(children: [
                  IosTile(icon: icon, color: main ? IosColors.action : IosColors.black, size: 44),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(title, maxLines: 1, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
      // Pendant qu'on touche la carte, la page ne défile pas (la carte suit le doigt).
      valueListenable: HomeMap.touching,
      builder: (context, lock, _) => ListView(
        physics: lock ? const NeverScrollableScrollPhysics() : null,
        padding: (const EdgeInsets.fromLTRB(20, 8, 20, 28))
            .add(EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: MediaQuery.paddingOf(context).bottom)),
        children: [
          // 1) Bonjour + ma zone, sobre
          FadeSlideIn(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const LocationChip(),
              const SizedBox(height: 4),
              Text('${helloWord()}${firstName.isEmpty ? '' : ', $firstName'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppColors.text)),
            ]),
          ),
          const SizedBox(height: 14),
          // 2) Grande barre de recherche
          FadeSlideIn(
            delayMs: 60,
            child: Pressable(
              scale: 0.98,
              child: Material(
                color: AppColors.card,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16), side: BorderSide(color: AppColors.border)),
                child: InkWell(
                  customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  onTap: () {
                    tapFeedback();
                    Navigator.push(context, LenaRoute(builder: (_) => const SearchScreen(initial: '')));
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: AppColors.textSecondary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(tr('home_search_hint'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 15, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 3) L'offre du jour dans la 7ouma
          FadeSlideIn(
            delayMs: 120,
            child: KeyedSubtree(key: HomeTourKeys.offers, child: HomeOfferBanner(onOpenPromos: onOpenPromos)),
          ),
          const SizedBox(height: 16),
          // 4) Commerces, Services ou Livraison : trois tuiles simples
          FadeSlideIn(
            delayMs: 180,
            child: KeyedSubtree(
              key: HomeTourKeys.choices,
              child: Row(children: [
                _choice(Icons.shopping_bag_outlined, tr('commerces_word'), true, () => onOpenHub('commerce')),
                const SizedBox(width: 10),
                _choice(Icons.handyman_outlined, tr('services_word'), false, () => onOpenHub('service')),
                const SizedBox(width: 10),
                _choice(Icons.two_wheeler_rounded, tr('drv_title'), false,
                    () => Navigator.push(context, LenaRoute(builder: (_) => const DriversScreen()))),
              ]),
            ),
          ),
          // 5) Près de toi : commerces et pros mis en avant dans la zone
          const _Featured(),
          const SizedBox(height: 22),
          // 6) La carte de la 7ouma
          FadeSlideIn(
            delayMs: 240,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              HomeSectionHeader(title: tr('hero_map_title'), subtitle: tr('hero_map_sub')),
              const SizedBox(height: 10),
              KeyedSubtree(key: HomeTourKeys.map, child: const HomeMap()),
            ]),
          ),
          const SizedBox(height: 22),
          const FadeSlideIn(delayMs: 300, child: QuartierPlusHome()),
          const SizedBox(height: 12),
          const NotifPrompt(card: true),
          const HomeShortcuts(),
        ],
      ),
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
    final h = DateTime.now().hour;
    // Bonjour / Bonsoir selon l'heure
    final hello = h >= 18 || h < 4 ? tr('good_evening') : tr('hello');
    return FadeSlideIn(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$hello${name.isEmpty ? '' : ', $name'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: AppColors.text)),
        const SizedBox(height: 12),
        const LocationChip(big: true),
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
      appBar: GlassAppBar(
        title: Text(shops ? '🏪 ${tr('commerces_word')}' : '🛠️ ${tr('services_word')}'),
        actions: [
          IconButton(
            tooltip: tr('map_button'),
            icon: const ArtGlyph(Icons.map_rounded, size: 26),
            onPressed: () => Navigator.push(
                context,
                LenaRoute(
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
          padding: (const EdgeInsets.fromLTRB(20, 0, 20, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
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
                      ArtGlyph(tabs[i].$1, size: 17),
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
          ArtIcon(icon, size: 50),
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
                  LenaRoute(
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
            backgroundColor: AppColors.red,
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
    final uid = myUidOrNull;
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
                  ArtIcon(icon, size: 34),
                  const Spacer(),
                  Icon(Icons.chevron_right_rounded, size: 12, color: on ? AppColors.onAccent : AppColors.textSecondary),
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
        appBar: GlassAppBar(title: Text(kind == 'commerce' ? tr('all_shops_cats') : tr('all_services_cats'))),
        body: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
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
                    LenaRoute(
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
                    LenaRoute(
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
  /// Le bouton Maps est retiré quand la grande carte est déjà sur la page (accueil client)
  final bool showMapButton;
  const _HomeHero({required this.firstName, this.showGreeting = true, this.showMapButton = true});

  void _search(BuildContext context, [String q = '']) {
    tapFeedback();
    Navigator.push(context,
        LenaRoute(builder: (_) => SearchScreen(initial: q)));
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
        if (showMapButton) ...[
        const SizedBox(width: 10),
        // Bouton « Carte » bien visible (icône + mot)
        Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              tapFeedback();
              Navigator.push(
                  context,
                  LenaRoute(
                      builder: (_) => ExploreScreen(
                          filters: SearchFilters.withLocation(), title: tr('map_around_me_short'))));
            },
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const ArtIcon(Icons.map_rounded, size: 38),
                const SizedBox(width: 6),
                Text(tr('map_button'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                const SizedBox(width: 4),
              ]),
            ),
          ),
        ),
        ],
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
                LenaRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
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
  final VoidCallback? onTour;
  const _ProfileTab({required this.profile, required this.onSaved, this.onTour});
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

  Future<bool> _save() async {
    if (!_form.currentState!.validate()) return false;
    setState(() => _loading = true);
    try {
      await supabase.from('profiles').update({
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'phone': normalizeTnPhone(_phone.text),
        'language': L10n.i.locale.languageCode,
      }).eq('id', myUid);
      widget.onSaved();
      if (mounted) showMsg(context, tr('saved'));
      return true;
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Prénom, nom, téléphone : dans une feuille qui glisse du bas (mêmes champs, même enregistrement)
  Future<void> _editPersonal() async {
    tapFeedback();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Form(
            key: _form,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('profile_personal'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
              const SizedBox(height: 14),
              AppField(controller: _first, label: tr('first_name'), validator: vRequired),
              AppField(controller: _last, label: tr('last_name'), validator: vRequired),
              AppField(controller: _phone, label: tr('phone'), validator: vPhone, keyboard: TextInputType.phone),
              const SizedBox(height: 8),
              AppButton(
                label: tr('save'),
                loading: _loading,
                onPressed: () async {
                  setSheet(() {});
                  final ok = await _save();
                  if (ok && ctx.mounted) Navigator.pop(ctx);
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// Une ligne de réglage (style iOS) : image, titre, sous-titre, chevron
  Widget _row(IconData icon, String title, {String? sub, VoidCallback? onTap, Widget? trailing}) => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap == null
            ? null
            : () {
                tapFeedback();
                onTap();
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(children: [
            ArtIcon(icon, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (sub != null)
                  Text(sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ]),
            ),
            trailing ?? Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textSecondary),
          ]),
        ),
      );

  /// Groupe arrondi (comme les Réglages de l'iPhone) avec un petit titre au-dessus
  /// Groupe replié (réglages rarement utilisés) : un seul pli, ouvert à la demande
  Widget _fold(IconData icon, String title, String sub, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              shape: const RoundedRectangleBorder(),
              leading: Icon(icon, color: const Color(0xFF1565D8)),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(sub, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              children: children,
            ),
          ),
        ),
      );

  Widget _group(String title, List<Widget> rows) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8),
            child: Text(title.toUpperCase(),
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: AppColors.textSecondary)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border.withValues(alpha: 0.7)),
              boxShadow: [
                BoxShadow(color: AppColors.accent.withValues(alpha: 0.05), blurRadius: 18, offset: const Offset(0, 6)),
              ],
            ),
            child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1)
                  Divider(height: 1, indent: 62, endIndent: 12, color: AppColors.border.withValues(alpha: 0.7)),
              ],
            ]),
          ),
        ]),
      );

  /// Raccourci rond du haut (client) : Points, Portefeuille, Adresses
  Widget _quick(IconData icon, String label, Widget page) => Expanded(
        child: Pressable(
          scale: 0.95,
          child: Glass(
            borderRadius: BorderRadius.circular(22),
            opacity: 0.9,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                tapFeedback();
                Navigator.push(context, LenaRoute(builder: (_) => page));
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                child: Column(children: [
                  ArtIcon(icon, size: 44),
                  const SizedBox(height: 8),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isPro = widget.profile['role'] == 'professional';
    final isDriver = widget.profile['role'] == 'driver';
    return ListView(padding: (const EdgeInsets.fromLTRB(16, 6, 16, 32)).add(EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: MediaQuery.paddingOf(context).bottom)), children: [
      _ProfileHeader(profile: widget.profile),
      // Commerçant / pro : passer en mode client (acheter, réserver comme un client)
      if ((isPro || isDriver) && !ActingShop.i.active)
        _group(tr('cm_title'), [
          _row(Icons.swap_horiz_rounded, tr('cm_pill'),
              sub: tr('cm_client_sub'),
              onTap: () => isDriver
                  ? showAccountSwitch(context,
                      shopName: '',
                      myName: '${widget.profile['first_name'] ?? ''}',
                      workIcon: Icons.two_wheeler_rounded,
                      workSubKey: 'cm_driver_sub',
                      workTitleKey: 'cm_driver_title',
                      backKey: 'cm_back_driver')
                  : showAccountSwitch(context, shopName: '', myName: '${widget.profile['first_name'] ?? ''}',
                      backKey: ClientMode.i.backKey)),
        ]),
      // Livreur : sa fiche (véhicule, zone, prix, pièces)
      if (isDriver)
        _group(tr('drv_profile'), [
          _row(Icons.two_wheeler_outlined, tr('drv_setup_open'),
              sub: tr('drv_setup_sub'),
              onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const DriverSetupScreen()))),
        ]),
      // Client : 3 raccourcis en verre
      if (!isPro && !isDriver) ...[
        const SizedBox(height: 14),
        FadeSlideIn(
          delayMs: 80,
          child: Row(children: [
            _quick(Icons.card_giftcard_rounded, tr('points_title'), const MyPointsScreen()),
            const SizedBox(width: 10),
            _quick(Icons.account_balance_wallet_outlined, tr('my_wallet'), const WalletScreen()),
            const SizedBox(width: 10),
            _quick(Icons.location_on_outlined, tr('my_addresses'), const AddressesScreen()),
          ]),
        ),
      ],
      // Membre d'une équipe : ses boutiques
      if (!isPro) MyShopsCard(onEntered: () {}),
      // Pro / commerçant : tous les réglages de la fiche et de la boutique ici
      // Tous les réglages pro, rangés dans un seul pli (le quotidien est sur l'accueil et dans « Ma boutique »)
      if (isPro)
        _fold(Icons.tune_rounded, tr('pf_pro_settings'), tr('pf_pro_settings_sub'),
            const [ProSettingsSection(), ShopGrowthSection()]),
      // Propriétaire : son équipe (gérants, caissiers)
      if (isPro && !ActingShop.i.active)
        _group(tr('team_title'), [
          _row(Icons.groups_2_outlined, tr('team_title'),
              sub: tr('team_tile_sub'),
              onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const TeamScreen()))),
        ]),
      _group(tr('profile_section_account'), [
        // Discuter avec l'équipe Lena (réponses aux messages du tableau de bord)
        if (!isPro && !isDriver)
          _row(Icons.campaign_outlined, tr('live_tab'),
              sub: tr('ch_live_sub'),
              onTap: () => Navigator.push(context, LenaRoute(
                  builder: (_) => Scaffold(appBar: AppBar(title: Text(tr('live_tab'))), body: const LiveScreen(embedded: true))))),
        _row(Icons.call_rounded, tr('calls_title'),
            sub: tr('calls_sub'),
            onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const CallHistoryScreen()))),
        _row(Icons.support_agent_rounded, tr('lc_title'),
            sub: tr('lc_tile_sub'),
            onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const LenaChatScreen()))),
        _row(Icons.person_outline, tr('profile_personal'), sub: tr('profile_personal_sub'), onTap: _editPersonal),
        if (isPro)
          _row(Icons.location_on_outlined, tr('my_addresses'),
              onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const AddressesScreen()))),
        const NotifPrompt(),
      ]),
      // Paramètres : notifications, rappels, confidentialité, langue, apparence — repliés
      _fold(Icons.settings_rounded, tr('profile_section_prefs'), tr('pf_prefs_sub'), [
        _row(Icons.notifications_active_outlined, tr('notif_prefs_title'),
            sub: tr('notif_prefs_sub'),
            onTap: () => Navigator.push(
                context, LenaRoute(builder: (_) => NotificationPrefsScreen(isPro: isPro)))),
        _row(Icons.bedtime_outlined, tr('rem_title'),
            sub: tr('rem_tile_sub'),
            onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const RemindersScreen()))),
        _row(Icons.privacy_tip_outlined, tr('privacy_title'),
            sub: tr('privacy_tile_sub'),
            onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const PrivacyScreen()))),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const ArtIcon(Icons.language_rounded, size: 38),
              const SizedBox(width: 12),
              Text(tr('language'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'fr', label: Text('Français')),
                ButtonSegment(value: 'ar', label: Text('العربية')),
                ButtonSegment(value: 'en', label: Text('English'))
              ],
              selected: {L10n.i.locale.languageCode},
              onSelectionChanged: (s) => L10n.i.set(s.first),
            ),
          ]),
        ),
        // Apparence : crème ou noir (enregistré sur le téléphone)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const ArtIcon(Icons.dark_mode_rounded, size: 38),
              const SizedBox(width: 12),
              Text(tr('appearance'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
            const SizedBox(height: 10),
            ValueListenableBuilder<String>(
              valueListenable: AppTheme.pref,
              builder: (_, v, __) => SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: 'system', icon: const Icon(Icons.phone_iphone_rounded), label: Text(tr('theme_system'))),
                  ButtonSegment(value: 'light', icon: const Icon(Icons.light_mode_rounded), label: Text(tr('theme_light'))),
                  ButtonSegment(value: 'dark', icon: const Icon(Icons.dark_mode_rounded), label: Text(tr('theme_dark'))),
                ],
                selected: {v},
                onSelectionChanged: (s) => AppTheme.setPref(s.first),
              ),
            ),
          ]),
        ),
      ]),
      _group(tr('profile_section_help'), [
        _row(Icons.help_outline_rounded, tr('tour_replay'), sub: tr('tour_replay_sub'), onTap: widget.onTour),
      ]),
      const SizedBox(height: 22),
      OutlinedButton.icon(
        onPressed: _logout,
        icon: const Icon(Icons.logout_rounded),
        label: Text(tr('logout')),
      ),
      const SizedBox(height: 14),
      Center(
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
          onPressed: _deleteAccount,
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          label: Text(tr('delete_account')),
        ),
      ),
    ]);
  }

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
    final since = DateTime.tryParse('${profile['created_at'] ?? ''}');
    return FadeSlideIn(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: brandGradient,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 14)),
          ],
        ),
        child: Stack(children: [
          // Bulles décoratives
          Positioned(right: -40, top: -50, child: _Bubble(size: 170, alpha: 0.10)),
          Positioned(left: -30, bottom: -60, child: _Bubble(size: 140, alpha: 0.08)),
          Positioned(right: 18, top: 18, child: const ShinyLogo(size: 30, color: Colors.white)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFFFFFFFF), Color(0xFFF2F2F2)]),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 16, offset: const Offset(0, 6))],
                ),
                child: FutureBuilder<String?>(
                  // Le professionnel voit sa photo ; le client voit ses initiales
                  future: isPro
                      ? supabase
                          .from('professional_profiles')
                          .select('photo_path')
                          .eq('user_id', myUid)
                          .maybeSingle()
                          .then((r) => r?['photo_path'] as String?)
                      : Future<String?>.value(null),
                  builder: (context, snap) {
                    final photo = snap.data;
                    return CircleAvatar(
                      radius: 38,
                      backgroundColor: Colors.white,
                      backgroundImage: photo == null ? null : NetworkImage(publicPhotoUrl(photo)),
                      child: photo == null
                          ? Text(initials,
                              style: const TextStyle(color: Color(0xFF0F0F0F), fontWeight: FontWeight.w900, fontSize: 26))
                          : null,
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Text(name.isEmpty ? tr('profile') : name,
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                _HeaderChip(
                    text: profile['role'] == 'driver' ? tr('role_driver_title') : (isPro ? tr('role_pro') : tr('role_client')),
                    icon: profile['role'] == 'driver'
                        ? Icons.two_wheeler_rounded
                        : (isPro ? Icons.work_rounded : Icons.person_rounded)),
                if ((profile['phone'] as String?)?.isNotEmpty == true)
                  _HeaderChip(text: profile['phone'] as String, icon: Icons.call_rounded),
                if (since != null)
                  _HeaderChip(text: '${tr('profile_member_since')} ${since.year}', icon: Icons.star_rounded),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Petite étiquette en verre sur l'en-tête du profil
class _HeaderChip extends StatelessWidget {
  final String text;
  final IconData icon;
  const _HeaderChip({required this.text, required this.icon});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
        ]),
      );
}

class _Bubble extends StatelessWidget {
  final double size;
  final double alpha;
  const _Bubble({required this.size, required this.alpha});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
      );
}

Future<void> _logout() async {
  await ActingShop.i.exit();
  await PushService.i.forget();
  await supabase.auth.signOut();
}


/// « Offres de ma 7ouma » : recevoir (ou non) une notification quand un commerce de la zone publie une offre.


/// Grande carte de la 7ouma sur l'accueil client (commerces + pros autour, carrousel de fiches),
/// avec un bouton « Plein écran ».
class HomeMap extends StatelessWidget {
  const HomeMap({super.key});

  /// Vrai tant qu'un doigt est posé sur la carte : la page d'accueil arrête de défiler.
  static final touching = ValueNotifier<bool>(false);

  @override
  Widget build(BuildContext context) {
    final h = (MediaQuery.sizeOf(context).height * 0.34).clamp(240.0, 320.0);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Text(tr('home_map_title'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        ),
        TextButton.icon(
          onPressed: () => Navigator.push(
              context,
              LenaRoute(
                  builder: (_) => ExploreScreen(filters: SearchFilters.withLocation(), title: tr('map_around_me_short')))),
          icon: const Icon(Icons.open_in_full_rounded, size: 18),
          label: Text(tr('home_map_full')),
        ),
      ]),
      const SizedBox(height: 8),
      Listener(
        onPointerDown: (_) => touching.value = true,
        onPointerUp: (_) => touching.value = false,
        onPointerCancel: (_) => touching.value = false,
        child: Container(
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: AppColors.border),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          clipBehavior: Clip.antiAlias,
          child: ExploreView(initial: SearchFilters.withLocation(), compact: true),
        ),
      ),
    ]);
  }
}


/// « À la une » : pros et commerces sponsorisés de la zone, en défilement horizontal
class _Featured extends StatefulWidget {
  const _Featured();
  @override
  State<_Featured> createState() => _FeaturedState();
}

class _FeaturedState extends State<_Featured> {
  List<DbRow> _list = const [];

  @override
  void initState() {
    super.initState();
    LocationController.i.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final l = await SearchRepo.featured(LocationController.i.governorateId);
    if (mounted) setState(() => _list = l);
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    final w = (MediaQuery.sizeOf(context).width - 40).clamp(260.0, 420.0) * 0.86;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr('featured_title'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
          Text(tr('sponsored'), style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => SizedBox(width: w, child: ProCard(pro: _list[i])),
          ),
        ),
      ]),
    );
  }
}
