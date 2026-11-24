import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import '../../core/brand.dart';
import '../../core/config.dart';
import '../../core/category_visual.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/notifier.dart';
import '../../core/push.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../addresses/addresses_screens.dart';
import '../catalog/catalog_repo.dart';
import '../catalog/categories_screens.dart';
import '../geo/geo_picker.dart';
import '../geo/geo_repo.dart';
import '../map/map_screen.dart';
import '../search/search_repo.dart';
import '../bookings/booking_screens.dart';
import '../chat/notifications_screen.dart';
import '../search/favorites_controller.dart';
import '../subscription/payments_screens.dart';
import '../search/search_screens.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../pro/pro_screens.dart';
import '../promos/promos.dart';
import '../commerce/commerce_orders.dart';
import '../community/community_screen.dart';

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
        onOpenRequests: () => setState(() => _tab = isPro ? 1 : 3),
        onOpenPromos: () => setState(() => _tab = isPro ? 2 : 1),
      ),
      if (!isPro) ...[
        const PromosTab(),
        const CommerceOrdersScreen(merchant: false, embedded: true),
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
            icon: const Icon(Icons.shopping_bag_outlined),
            selectedIcon: const Icon(Icons.shopping_bag_rounded),
            label: tr('my_commerce_orders')),
        NavigationDestination(
            icon: const Icon(Icons.request_quote_outlined),
            label: tr('requests_tab')),
        NavigationDestination(
            icon: const Icon(Icons.favorite_border), label: tr('favorites')),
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
              builder: (_) => ExploreScreen(
                  filters:
                      SearchFilters.withLocation(categoryId: c['id'] as String),
                  title: nameOf(c))));
    }

    return ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          FadeSlideIn(
            child: Text('${tr('hello')} ${first.isEmpty ? '' : first} 👋',
                style: const TextStyle(
                    fontSize: 16,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 2),
          FadeSlideIn(
            delayMs: 80,
            child: Text(tr('what_need'),
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w900, height: 1.15)),
          ),
          const SizedBox(height: 14),
          // Barre de recherche : ouvre la carte des services
          Pressable(
            scale: 0.98,
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(30),
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const SearchScreen())),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                  child: Row(children: [
                    const Icon(Icons.search_rounded, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(tr('search_category'),
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 15))),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.map_rounded,
                            size: 16, color: AppColors.primary),
                        const SizedBox(width: 4),
                        Text(tr('map'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12)),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const LocationChip(),
          const SizedBox(height: 14),
          FadeSlideIn(
              delayMs: 120,
              child: _PromoBanner(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const SearchScreen())))),
          const SizedBox(height: 24),
          Card(
            child: ListTile(
              leading:
                  const Icon(Icons.groups_outlined, color: AppColors.primary),
              title: Text(tr('community')),
              subtitle: Text(tr('community_hint')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const CommunityScreen())),
            ),
          ),
          const SizedBox(height: 12),
          HomePromosStrip(onSeeAll: onOpenPromos),
          FutureBuilder<List<DbRow>>(
            future: CatalogRepo.categories(),
            builder: (_, snap) {
              if (snap.hasError)
                return Text(tr('error_generic'),
                    style: const TextStyle(color: AppColors.error));
              final all = snap.data;
              if (all == null)
                return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()));
              final cats = all
                  .where((c) => (c['kind'] ?? 'service') == 'service')
                  .toList();
              final shops = all.where((c) => c['kind'] == 'commerce').toList();
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (shops.isNotEmpty) ...[
                      Row(children: [
                        const Icon(Icons.storefront_rounded,
                            color: AppColors.primary, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(tr('commerces_near'),
                                style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900))),
                        TextButton(
                          onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => ExploreScreen(
                                      filters: SearchFilters.withLocation()
                                        ..kind = 'commerce',
                                      title: tr('commerces_word')))),
                          child: Text('${tr('see_all')} ›'),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 190,
                        child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final c in shops)
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(end: 12),
                                  child: Pressable(
                                    child: GestureDetector(
                                      onTap: () => explore(c),
                                      child: SizedBox(
                                        width: 150,
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              CategoryVisual(
                                                  category: c,
                                                  size: 150,
                                                  radius: 18),
                                              const SizedBox(height: 8),
                                              Text(nameOf(c),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      fontSize: 14)),
                                            ]),
                                      ),
                                    ),
                                  ),
                                ),
                            ]),
                      ),
                    ],
                    const SizedBox(height: 26),
                    Row(children: [
                      const Icon(Icons.handyman_rounded,
                          color: AppColors.primary, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(tr('services_word'),
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w900))),
                      TextButton(
                          onPressed: onOpenCategories,
                          child: Text('${tr('see_all')} ›')),
                    ]),
                    const SizedBox(height: 8),
                    // Laisse assez de place aux libellés sur les petits écrans.
                    LayoutBuilder(builder: (context, box) {
                      final columns =
                          (box.maxWidth / 100).floor().clamp(2, 4).toInt();
                      const spacing = 12.0;
                      final tile =
                          (box.maxWidth - spacing * (columns - 1)) / columns;
                      return Wrap(spacing: spacing, runSpacing: 14, children: [
                        for (final (k, c) in cats.take(8).indexed)
                          FadeSlideIn(
                            delayMs: 150 + k * 40,
                            child: SizedBox(
                              width: tile,
                              child: Pressable(
                                child: GestureDetector(
                                  onTap: () => explore(c),
                                  child: Column(children: [
                                    CategoryVisual(
                                        category: c, size: tile, radius: 18),
                                    const SizedBox(height: 6),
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
                      ]);
                    }),
                  ]);
            },
          ),
          const SizedBox(height: 24),
          const _HowItWorks(),
        ]);
  }
}

/// « Comment ça marche ? » : les 3 étapes d'une demande, pour que le client comprenne tout de suite.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();
  @override
  Widget build(BuildContext context) {
    Widget step(String n, IconData icon, String title, String sub) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: Icon(icon, size: 23, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$n. $title',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(sub,
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 13)),
                  ]),
            ),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      decoration: BoxDecoration(
          color: AppColors.soft, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('how_title'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 14),
        step('1', Icons.search_rounded, tr('how_1'), tr('how_1_sub')),
        step('2', Icons.chat_bubble_outline_rounded, tr('how_2'),
            tr('how_2_sub')),
        step('3', Icons.check_circle_outline_rounded, tr('how_3'),
            tr('how_3_sub')),
      ]),
    );
  }
}

// C08 — Profil (nom, téléphone, adresses, langue, déconnexion)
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
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                const Icon(Icons.payments_outlined, color: AppColors.primary),
            title: Text(tr('my_payments')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const PaymentsScreen(asPro: false))),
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

/// Bannière rouge de l'accueil (style Houmti) : message + flèche.
class _PromoBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _PromoBanner({required this.onTap});
  @override
  Widget build(BuildContext context) => Pressable(
        child: GestureDetector(
          onTap: () {
            tapFeedback();
            onTap();
          },
          child: Container(
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.dark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x40E3141B),
                    blurRadius: 18,
                    offset: Offset(0, 8))
              ],
            ),
            child: Stack(children: [
              PositionedDirectional(
                end: -10,
                top: -6,
                child: Opacity(
                    opacity: 0.18,
                    child: IciMark(size: 150, color: Colors.white)),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('promo_title'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              height: 1.15)),
                      const SizedBox(height: 6),
                      Text(tr('promo_sub'),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 14)),
                      const Spacer(),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                            color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.arrow_forward_rounded,
                            color: AppColors.primary),
                      ),
                    ]),
              ),
            ]),
          ),
        ),
      );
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
          gradient: const LinearGradient(
              colors: [AppColors.primary, AppColors.dark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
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
          const IciMark(size: 34, color: Colors.white),
        ]),
      ),
    );
  }
}

Future<void> _logout() async {
  await PushService.i.forget();
  await supabase.auth.signOut();
}
