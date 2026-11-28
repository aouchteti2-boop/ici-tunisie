import 'package:firebase_messaging/firebase_messaging.dart' show AuthorizationStatus;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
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
import '../geo/geo_repo.dart';
import '../map/map_screen.dart';
import '../search/search_repo.dart';
import '../bookings/booking_screens.dart';
import '../chat/notifications_screen.dart';
import '../search/favorites_controller.dart';
import '../subscription/payments_screens.dart';
import '../search/search_screens.dart';
import '../search/pro_profile_screen.dart';
import '../../core/contact.dart' show OpenBadge;
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../pro/pro_screens.dart';
import '../promos/promos.dart';
import '../community/community_screen.dart';
import '../plus/houmti_plus.dart';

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
    // Son + bannière quand une notification arrive (application ouverte)
    InAppNotifier.i
      ..textOf = notificationText
      ..iconOf = notificationIcon
      ..onOpen = openNotification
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
    InAppNotifier.i.stop();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final uid = supabase.auth.currentUser!.id;
      final data =
          await supabase.from('profiles').select().eq('id', uid).single();
      if (data['role'] != 'professional')
        FavoritesController.i.ensureLoaded().catchError((_) {});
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
        NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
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
        title: const LogoMark(),
        toolbarHeight: 64,
        actions: const [
          MessagesButton(),
          NotificationsBell(),
          SizedBox(width: 10),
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

    void openResults(SearchFilters f, String title) {
      tapFeedback();
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => ResultsScreen(filters: f, title: title)));
    }

    return RefreshIndicator(
      onRefresh: _NearbySection.refresh,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            // 1) En-tête : bonjour + quartier, grande recherche, idées rapides
            FadeSlideIn(child: _HomeHero(firstName: first)),
            const SizedBox(height: 16),
            // 2) Bannière d'offres (offres flash puis promos de la 7ouma)
            FadeSlideIn(delayMs: 80, child: HomeOfferBanner(onOpenPromos: onOpenPromos)),
            const SizedBox(height: 18),
            // 3) Raccourcis : carte autour de moi, ouvert maintenant, livraison, promos
            Row(children: [
              _QuickAction(
                  icon: Icons.map_rounded,
                  label: tr('map_around_me_short'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ExploreScreen(
                              filters: SearchFilters.withLocation(), title: tr('map_around_me_short'))))),
              _QuickAction(
                  icon: Icons.bolt_rounded,
                  label: tr('available_now_chip'),
                  onTap: () => openResults(
                      SearchFilters.withLocation()..availableNow = true, tr('available_now_title'))),
              _QuickAction(
                  icon: Icons.schedule_rounded,
                  label: tr('quick_open'),
                  onTap: () => openResults(
                      SearchFilters.withLocation()
                        ..kind = 'commerce'
                        ..sort = 'open_now',
                      tr('open_now'))),
              _QuickAction(
                  icon: Icons.delivery_dining_rounded,
                  label: tr('quick_delivery'),
                  onTap: () => openResults(
                      SearchFilters.withLocation()..deliveryOnly = true,
                      tr('quick_delivery'))),
            ]),
            const SizedBox(height: 20),
            // 4) Mon suivi : ce qui est en cours
            _ClientTracker(onOpen: (section) {
              tapFeedback();
              RequestsHub.openSection.value = section;
              onOpenRequests();
            }),
            // 5) Catégories : cartes blanches, 3 par ligne
            FutureBuilder<List<DbRow>>(
              future: CatalogRepo.categories(),
              builder: (_, snap) {
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(tr('error_generic'),
                        style: const TextStyle(color: AppColors.error)),
                  );
                }
                final all = snap.data;
                if (all == null) {
                  return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()));
                }
                final shops = all.where((c) => c['kind'] == 'commerce').toList();
                final services =
                    all.where((c) => (c['kind'] ?? 'service') == 'service').toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (shops.isNotEmpty)
                    _CategorySection(
                      title: tr('commerces_near'),
                      categories: shops,
                      onTap: explore,
                      onSeeAll: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ExploreScreen(
                                  filters: SearchFilters.withLocation()..kind = 'commerce',
                                  title: tr('commerces_word')))),
                    ),
                  if (services.isNotEmpty)
                    _CategorySection(
                      title: tr('services_word'),
                      categories: services,
                      onTap: explore,
                      onSeeAll: onOpenCategories,
                    ),
                ]);
              },
            ),
            // 6) Disponibles maintenant (Houmti Now)
            const AvailableNowStrip(),
            // 7) Mes pros de confiance (refaire en 1 clic)
            const TrustedProsSection(),
            // 8) Recommandés près de chez moi
            const _NearbySection(),
            const SizedBox(height: 8),
          ]),
    );
  }
}

/// Titre de section de l'accueil (même style partout).
class _SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onSeeAll;
  const _SectionTitle({required this.title, this.onSeeAll});
  @override
  Widget build(BuildContext context) => HomeSectionHeader(title: title, onSeeAll: onSeeAll);
}

/// « Mon suivi » : commandes en cours, réservations à venir, devis reçus. Un appui ouvre « Mes demandes ».
class _ClientTracker extends StatefulWidget {
  final void Function(int section) onOpen;
  const _ClientTracker({required this.onOpen});
  @override
  State<_ClientTracker> createState() => _ClientTrackerState();
}

class _ClientTrackerState extends State<_ClientTracker> {
  int _orders = 0, _bookings = 0, _quotes = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _NearbySection._reload.addListener(_load);
  }

  @override
  void dispose() {
    _NearbySection._reload.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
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
      final rows = await supabase
          .from('requests')
          .select('id')
          .eq('client_id', uid)
          .eq('status', 'offers_received');
      quotes = (rows as List).length;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _orders = orders;
        _bookings = bookings;
        _quotes = quotes;
      });
    }
  }

  Widget _tile(IconData icon, int n, String label, int section) => Expanded(
        child: Pressable(
          child: Material(
            color: n > 0 ? AppColors.accent : Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => widget.onOpen(section),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: n > 0 ? AppColors.accent : AppColors.border),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, color: AppColors.primary, size: 22),
                  const SizedBox(height: 8),
                  Text('$n',
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w900, height: 1)),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 2,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          color: n > 0 ? AppColors.primary : AppColors.textSecondary)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionTitle(title: tr('my_tracking')),
          const SizedBox(height: 10),
          Row(children: [
            _tile(Icons.shopping_bag_outlined, _orders, tr('track_orders'), 0),
            const SizedBox(width: 10),
            _tile(Icons.event_available_outlined, _bookings, tr('track_bookings'), 1),
            const SizedBox(width: 10),
            _tile(Icons.request_quote_outlined, _quotes, tr('track_quotes'), 2),
          ]),
        ],
      );
}

/// Raccourci rond de l'accueil client (icône + texte).
class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Pressable(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Column(children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AppColors.soft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: AppColors.primary, size: 28),
              ),
              const SizedBox(height: 6),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

/// Bloc de catégories : titre + 6 cartes blanches (3 par ligne) + « Tout voir ».
class _CategorySection extends StatelessWidget {
  final String title;
  final List<DbRow> categories;
  final void Function(DbRow) onTap;
  final VoidCallback onSeeAll;
  const _CategorySection(
      {required this.title,
      required this.categories,
      required this.onTap,
      required this.onSeeAll});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SectionTitle(title: title, onSeeAll: onSeeAll),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, box) {
            const columns = 3;
            const spacing = 10.0;
            final tile = (box.maxWidth - spacing * (columns - 1)) / columns;
            return Wrap(spacing: spacing, runSpacing: spacing, children: [
              for (final (k, c) in categories.take(6).indexed)
                FadeSlideIn(
                  delayMs: 60 + k * 30,
                  child: SizedBox(
                    width: tile,
                    child: Pressable(
                      child: Material(
                        color: Colors.white,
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
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      height: 1.15)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ]);
          }),
        ]),
      );
}

/// « Près de toi » : quelques commerces et pros de la zone choisie (rechargés quand la zone change).
class _NearbySection extends StatefulWidget {
  const _NearbySection();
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
      SearchRepo.search(SearchFilters.withLocation(), limit: 8);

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
          if (snap.hasError || items == null || items.isEmpty) {
            return const SizedBox.shrink();
          }
          return Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _SectionTitle(
                title: tr('recommended_for_you'),
                onSeeAll: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ResultsScreen(
                            filters: SearchFilters.withLocation(),
                            title: tr('recommended_for_you')))),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 236,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) => _NearbyCard(pro: items[i]),
                ),
              ),
            ]),
          );
        },
      );
}

/// En-tête de l'accueil client : bonjour + quartier, grande recherche et idées rapides (style épuré).
class _HomeHero extends StatelessWidget {
  final String firstName;
  const _HomeHero({required this.firstName});

  void _search(BuildContext context, [String q = '']) {
    tapFeedback();
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => SearchScreen(initial: q)));
  }

  @override
  Widget build(BuildContext context) {
    final ideas = [
      ('☕', tr('idea_coffee')),
      ('🚗', tr('idea_wash')),
      ('🔧', tr('idea_plumber')),
      ('🥖', tr('idea_bread')),
      ('💇', tr('idea_hair')),
    ];
    final initial = firstName.isEmpty ? 'H' : firstName.characters.first.toUpperCase();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
          child: Text(initial,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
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
      Text(tr('what_need'),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.15, color: AppColors.primary)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: Pressable(
            scale: 0.98,
            child: Material(
              color: Colors.white,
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
                    const Icon(Icons.search_rounded, size: 24, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(tr('search_hint_smart'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 15))),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: AppColors.primary,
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
            child: const SizedBox(
              width: 54,
              height: 54,
              child: Icon(Icons.map_rounded, color: AppColors.accent),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: ideas.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Material(
            color: Colors.white,
            shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => _search(context, ideas[i].$2),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Text('${ideas[i].$1} ${ideas[i].$2}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Carte « Près de chez vous » : photo du local, nom, catégorie, ouvert/fermé, distance, note.
class _NearbyCard extends StatelessWidget {
  final DbRow pro;
  const _NearbyCard({required this.pro});

  @override
  Widget build(BuildContext context) {
    final cover = (pro['cover_path'] as String?) ?? (pro['photo_path'] as String?);
    final mainCat = pro['main_category'] is Map
        ? Map<String, dynamic>.from(pro['main_category'] as Map)
        : null;
    final commerce = pro['account_kind'] == 'commerce';
    final rated = ((pro['rating_count'] as num?) ?? 0) > 0;
    final promos = ((pro['promo_count'] as num?) ?? 0) > 0;
    Widget fallback() => mainCat == null
        ? Container(
            color: AppColors.soft,
            child: Icon(commerce ? Icons.storefront_rounded : Icons.handyman_rounded,
                size: 48, color: AppColors.primary))
        : CategoryVisual(category: mainCat, size: 220, radius: 0);
    return SizedBox(
      width: 220,
      child: Pressable(
        scale: 0.97,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              tapFeedback();
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  height: 120,
                  width: double.infinity,
                  child: Stack(fit: StackFit.expand, children: [
                    cover == null
                        ? fallback()
                        : Image.network(publicPhotoUrl(cover),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) => fallback()),
                    if (promos)
                      PositionedDirectional(
                        top: 8,
                        start: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(tr('promo_word'),
                              style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11)),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((pro['business_name'] as String?) ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    if (mainCat != null)
                      Text(nameOf(mainCat),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Row(children: [
                      if (commerce) OpenBadge(open: pro['open_now'] == true),
                      if (commerce) const SizedBox(width: 6),
                      if (rated) ...[
                        const Icon(Icons.star_rounded, size: 16, color: AppColors.gold),
                        Text(' ${pro['rating_avg']}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                      ],
                      const Spacer(),
                      if (pro['distance_km'] != null)
                        Text('${pro['distance_km']} ${tr('km')}',
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                    ]),
                  ]),
                ),
              ]),
            ),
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
              style: const TextStyle(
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
              const Icon(Icons.location_on_outlined, color: AppColors.primary),
          title: Text(tr('my_addresses')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const AddressesScreen())),
        ),
        const _NotifTile(),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined, color: AppColors.primary),
            title: Text(tr('community')),
            subtitle: Text(tr('community_hint')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CommunityScreen())),
          ),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.account_balance_wallet_outlined,
                color: AppColors.primary),
            title: Text(tr('my_wallet')),
            subtitle: Text(tr('my_wallet_sub')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const WalletScreen())),
          ),
        const Divider(),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(tr('language'))),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'fr', label: Text('Français')),
            ButtonSegment(value: 'ar', label: Text('العربية'))
          ],
          selected: {L10n.i.locale.languageCode},
          onSelectionChanged: (s) => L10n.i.set(s.first),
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
        icon: const Icon(Icons.warning_amber_rounded,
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
          color: AppColors.primary,
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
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
                          style: const TextStyle(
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
      leading: const Icon(Icons.notifications_active_outlined, color: AppColors.accentDark),
      title: Text(tr('notif_enable'), style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(_status == null ? tr('notif_ios_install') : tr('notif_enable_sub')),
      trailing: _busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.chevron_right),
      onTap: _busy ? null : _enable,
    );
  }
}
