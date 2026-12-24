// Espace client : accueil, recherche, boutique, produit, panier, commande, mes commandes, profil.
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'admin.dart';
import 'auth.dart';
import 'company.dart';
import 'legal.dart' show SellerLegalBox, LegalPagesScreen;
import 'core.dart';
import 'launch.dart';
import 'ops.dart' show SupportChatScreen;
import 'grow2.dart';
import 'grow.dart';
import 'driver.dart';
import 'i18n.dart';
import 'merchant.dart';
import 'orders.dart';
import 'trust.dart';
import 'more.dart';
import 'justice.dart';
import 'bridge.dart';
import 'sellers.dart';
import 'batch.dart';
import 'feat4.dart';
import 'site_editor.dart' show siteBase;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart' show launchUrl, LaunchMode;
part 'client_shop.dart';
part 'client_checkout.dart';
part 'client_profile.dart';

IconData catIcon(String? n) => switch (n) {
      'checkroom' => Icons.checkroom_rounded,
      'ice_skating' => Icons.ice_skating_rounded,
      'spa' => Icons.spa_rounded,
      'devices' => Icons.devices_rounded,
      'chair' => Icons.chair_rounded,
      'child_care' => Icons.child_care_rounded,
      'local_grocery_store' => Icons.local_grocery_store_rounded,
      _ => Icons.category_rounded,
    };

String catName(Map c) => '${c[switch (I18n.lang) { 'ar' => 'name_ar', 'en' => 'name_en', _ => 'name_fr' }] ?? c['name_fr'] ?? ''}';

/// Libellé d'un champ / point à vérifier dans la langue de l'app
String lbl(Map f) {
  final v = '${f[switch (I18n.lang) { 'ar' => 'ar', 'en' => 'en', _ => 'fr' }] ?? ''}'.trim();
  return v.isNotEmpty ? v : '${f['fr'] ?? f['k'] ?? ''}';
}

/// Fiche : champs de la catégorie (dans l'ordre, traduits) puis les autres caractéristiques
List<MapEntry<String, String>> sheetRows(Map<String, dynamic> p) {
  final specs = asList(p['specs']);
  final fields = asList(asMap(p['category'])['fields']);
  final used = <int>{};
  final out = <MapEntry<String, String>>[];
  for (final f in fields) {
    final i = specs.indexWhere((s) => s['id'] == f['k'] || '${s['k']}'.trim().toLowerCase() == '${f['fr']}'.toLowerCase());
    if (i >= 0 && '${specs[i]['v'] ?? ''}'.trim().isNotEmpty) {
      used.add(i);
      out.add(MapEntry(lbl(f), '${specs[i]['v']}'));
    }
  }
  for (var i = 0; i < specs.length; i++) {
    if (!used.contains(i) && '${specs[i]['v'] ?? ''}'.trim().isNotEmpty) out.add(MapEntry('${specs[i]['k']}', '${specs[i]['v']}'));
  }
  return out;
}

// ------------------------------------------------------------------ Coquille avec onglets
class ClientShell extends StatefulWidget {
  const ClientShell({super.key});
  @override
  State<ClientShell> createState() => _ClientShellState();
}

class _ClientShellState extends State<ClientShell> {
  int _i = 0;

  @override
  void initState() {
    super.initState();
    // Lien partagé : ?p=<produit> ou ?s=<boutique>
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final q = Uri.base.queryParameters;
      if ((q['login_error'] ?? '').isNotEmpty) toast(context, q['login_error']!, error: true);
      // Liens directs : ?tab=1 (onglet), ?screen=login, ?dark=1
      final tab = int.tryParse(q['tab'] ?? '');
      if (tab != null && tab >= 0 && tab <= 3) go(tab);
      if (tab == 4) Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileTab()));
      if (q['dark'] == '1' && !AppState.i.dark) AppState.i.setDark(true);
      if ((q['ref'] ?? '').isNotEmpty) pendingRef = q['ref'];
      if (q['screen'] == 'login' && !AppState.i.signedIn) ensureSignedIn(context);
      // Aperçu : ?lang=ar|en|fr et accès direct aux espaces (captures automatiques)
      if (const ['fr', 'ar', 'en'].contains(q['lang']) && I18n.lang != q['lang']) AppState.i.setLang(q['lang']!);
      final space = switch (q['screen']) {
        'merchant' => const MerchantHome() as Widget,
        'company' => const CompanyHome(),
        'driver' => const DriverHome(),
        'requests' => const MyRequestsScreen(),
        'post' => const CompareScreen(),
        'notifications' => const NotificationsScreen(),
        'favorites' => const FavoritesScreen(),
        'follows' => const FollowsScreen(),
        'addresses' => const AddressesScreen(),
        'referral' => const ReferralScreen(),
        'security' => const SecurityScreen(),
        'privacy' => const PrivacyScreen(),
        'purchases' => const MyPurchasesScreen(),
        'support' => const SupportChatScreen(),
        'reliability' => const ReliabilityScreen(),
        'phone' => const PhoneVerifyScreen(),
        'checkout' => const MultiCheckoutScreen(),
        'upgrade' => const UpgradeScreen(),
        _ => null,
      };
      // Pages publiques (sans compte) : boutiques et pages légales
      final pub = switch (q['screen']) {
        'stores' => const StoresScreen() as Widget,
        'legal' => const LegalPagesScreen(),
        'cgu' => const LegalPagesScreen(initial: 1),
        'legal-privacy' => const LegalPagesScreen(initial: 2),
        _ => null,
      };
      if (pub != null) Navigator.push(context, MaterialPageRoute(builder: (_) => pub));
      // Dernière commande du compte connecté (captures automatiques)
      if (q['screen'] == 'last-order' && AppState.i.signedIn) {
        () async {
          final l = asList(await sb.rpc('mk_my_orders'));
          if (l.isNotEmpty && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${l.first['id']}')));
        }();
      }
      if (space != null && AppState.i.signedIn) Navigator.push(context, MaterialPageRoute(builder: (_) => space));
      // Invitation d'un commerçant par un client : ?invite=CODE
      if ((q['invite'] ?? '').length >= 6) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => InviteScreen(
              code: q['invite']!,
              openMerchantSpace: (ctx) async {
                if (!await ensureSignedIn(ctx)) return;
                await claimPendingInvite(ctx);
                if (ctx.mounted) Navigator.push(ctx, MaterialPageRoute(builder: (_) => const MerchantHome()));
              },
            )));
      }
      // Partage depuis Facebook / Instagram / TikTok (« Partager » → LENA)
      final shared = [q['shared_url'], q['shared_text'], q['shared_title']].whereType<String>().join(' ');
      final sharedLink = RegExp(r'https?://\S+').firstMatch(shared)?.group(0);
      if (sharedLink != null) openPaste(sharedLink);
      if ((q['p'] ?? '').length == 36) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: q['p']!)));
      } else if ((q['s'] ?? '').length == 36) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: q['s']!)));
      } else if ((q['o'] ?? '').length == 36) {
        // QR de l'étiquette colis : connexion d'abord si besoin, puis la commande
        () async {
          if (!AppState.i.signedIn && !await ensureSignedIn(context)) return;
          if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: q['o']!)));
        }();
      }
    });
  }
  void go(int i) => setState(() => _i = i);

  /// « Coller un lien » : lit le presse-papiers et ouvre la comparaison
  Future<void> openPaste([String? link]) async {
    var l = link;
    if (l == null) {
      try {
        final c = await Clipboard.getData('text/plain');
        final m = RegExp(r'https?://\S+').firstMatch(c?.text ?? '');
        l = m?.group(0);
      } catch (e, st) { logError(e, 'client', st); }
    }
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => CompareScreen(link: l)));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) {
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final pages = IndexedStack(index: _i, children: [
            HomeTab(onSearch: () => go(1), onTab: go),
            const SearchTab(),
            CartTab(onShop: () => go(0)),
            const OrdersTab(),
          ]);
          final cartIcon = Badge(isLabelVisible: AppState.i.cartCount > 0, label: Text('${AppState.i.cartCount}'), backgroundColor: cOrange,
              child: const Icon(Icons.shopping_bag_outlined));
          if (wide) {
            return Scaffold(
              body: Row(children: [
                NavigationRail(
                  selectedIndex: _i >= 2 ? _i + 1 : _i,
                  onDestinationSelected: (d) => d == 2 ? openPaste() : go(d > 2 ? d - 1 : d),
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  indicatorColor: cSoft,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      width: 44, height: 44, alignment: Alignment.center,
                      decoration: BoxDecoration(color: cBlue, borderRadius: BorderRadius.circular(13)),
                      child: const Text('L', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22)),
                    ),
                  ),
                  destinations: [
                    NavigationRailDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded, color: cBlue), label: Text(t('tab_home'))),
                    NavigationRailDestination(icon: const Icon(Icons.search_rounded), label: Text(t('tab_search'))),
                    NavigationRailDestination(icon: const Icon(Icons.content_paste_go_rounded, color: cOrange), label: Text(t('nav_paste'))),
                    NavigationRailDestination(icon: cartIcon, label: Text(t('tab_cart'))),
                    NavigationRailDestination(icon: const Icon(Icons.receipt_long_outlined), label: Text(t('tab_orders'))),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: pages),
              ]),
            );
          }
          return Scaffold(
          body: pages,
          // barre flottante arrondie, effet verre
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(30),
                    boxShadow: const [BoxShadow(color: Color(0x260B1F3A), blurRadius: 24, offset: Offset(0, 8))]),
                child: Glass(
                  radius: 30,
                  blur: 20,
                  opacity: AppState.i.dark ? .12 : .82,
                  tint: AppState.i.dark ? const Color(0xFF1D3150) : Colors.white,
                  child: NavigationBar(
            height: 66,
            elevation: 0,
            selectedIndex: _i >= 2 ? _i + 1 : _i,
            onDestinationSelected: (d) => d == 2 ? openPaste() : go(d > 2 ? d - 1 : d),
            backgroundColor: Colors.transparent,
            indicatorColor: cSoft,
            labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
            destinations: [
              NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded, color: cBlue), label: t('tab_home')),
              NavigationDestination(icon: const Icon(Icons.search_rounded), label: t('tab_search')),
              NavigationDestination(
                icon: Container(
                  width: 52, height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [cOrange, Color(0xFFFF8A3D)]),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Color(0x55F2551D), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  child: const Icon(Icons.content_paste_go_rounded, color: Colors.white),
                ),
                label: t('nav_paste'),
              ),
              NavigationDestination(
                icon: Badge(isLabelVisible: AppState.i.cartCount > 0, label: Text('${AppState.i.cartCount}'), backgroundColor: cOrange,
                    child: const Icon(Icons.shopping_bag_outlined)),
                label: t('tab_cart'),
              ),
              NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), label: t('tab_orders')),
            ],
          ),
                ),
              ),
            ),
          ),
        );
        },
      );
}

// ------------------------------------------------------------------ Accueil
class HomeTab extends StatefulWidget {
  final VoidCallback onSearch;
  final void Function(int)? onTab;
  const HomeTab({super.key, required this.onSearch, this.onTab});
  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async {
    final d = asMap(await sb.rpc('mk_home'));
    HomeCache.save(d);
    return d;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        initialData: HomeCache.last,
        builder: (_, s) {
          final d = s.data ?? {};
          final flash = asList(d['flash']);
          final cats = asList(d['categories']), stores = asList(d['stores']), latest = asList(d['latest']), popular = asList(d['popular']);
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: Stack(children: [
              CustomScrollView(slivers: [
              SliverToBoxAdapter(child: _Hero(onSearch: widget.onSearch, onTab: widget.onTab)),
              if (s.connectionState != ConnectionState.done)
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverList.list(children: [
                    const Skeleton(height: 74),
                    const SizedBox(height: 14),
                    Row(children: [for (var i = 0; i < 4; i++) const Expanded(child: Padding(padding: EdgeInsets.all(4), child: Skeleton(height: 90)))]),
                    const SizedBox(height: 14),
                    Row(children: [for (var i = 0; i < 2; i++) const Expanded(child: Padding(padding: EdgeInsets.all(5), child: Skeleton(height: 230)))]),
                    Row(children: [for (var i = 0; i < 2; i++) const Expanded(child: Padding(padding: EdgeInsets.all(5), child: Skeleton(height: 230)))]),
                  ]),
                )
              else if (s.hasError)
                SliverToBoxAdapter(child: _Retry(onTap: () => setState(() => _f = _load())))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  sliver: SliverList.list(children: [
                    BannerCarousel(onTap: (b) {
                      final v = '${b['link_value'] ?? ''}';
                      void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
                      switch (b['link_type']) {
                        case 'product':
                          go(ProductScreen(id: v));
                        case 'store':
                          openStore(context, v);
                        case 'category':
                          go(ProductListScreen(title: '${b['title']}', category: int.tryParse(v)));
                        case 'search':
                          go(ProductListScreen(title: '${b['title']}', query: v));
                        case 'url':
                          openUrl(v);
                      }
                    }),
                    if (flash.isNotEmpty) FlashStrip(flash),
                    const SeenElsewhereCard(),
                    SectionTitle(t('categories')),
                    SizedBox(
                      height: 96,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final c in cats)
                          _CatTile(c, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductListScreen(title: catName(c), category: c['id'] as int?)))),
                      ]),
                    ),
                    if (stores.isNotEmpty) ...[
                      SectionTitle(t('stores'), action: t('see_all'), onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StoresScreen()))),
                      SizedBox(height: 132, child: ListView(scrollDirection: Axis.horizontal, children: [for (final m in stores) StoreChip(m)])),
                    ],
                    if (latest.isEmpty && popular.isEmpty)
                      Box(children: [EmptyState(t('no_products_yet'), icon: Icons.storefront_outlined)]),
                    ListenableBuilder(
                      listenable: Saved.i,
                      builder: (_, __) => Saved.i.recent.isEmpty
                          ? const SizedBox.shrink()
                          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              SectionTitle(t('recent')),
                              SizedBox(
                                height: 250,
                                child: ListView(scrollDirection: Axis.horizontal, children: [
                                  for (final p in Saved.i.recent)
                                    Padding(padding: const EdgeInsetsDirectional.only(end: 10), child: SizedBox(width: 160, child: ProductCard(p))),
                                ]),
                              ),
                            ]),
                    ),
                    if (myGovernorate() != null) PopularIn(gov: myGovernorate()!),
                    if (popular.isNotEmpty) ...[SectionTitle(t('popular')), ProductGrid(popular)],
                    if (latest.isNotEmpty) ...[SectionTitle(t('latest')), ProductGrid(latest)],
                    const SizedBox(height: 90),
                  ]),
                ),
            ]),
            ]),
          );
        },
      );
}

/// Barre de recherche de l'accueil : on tape ici, l'onglet Recherche s'ouvre seulement quand on valide
class _HeroSearch extends StatefulWidget {
  final VoidCallback onSearch;
  const _HeroSearch({required this.onSearch});
  @override
  State<_HeroSearch> createState() => _HeroSearchState();
}

class _HeroSearchState extends State<_HeroSearch> {
  final _c = TextEditingController();
  void _submit() {
    final q = _c.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    searchQuery.value = q;
    widget.onSearch();
    _c.clear();
  }

  @override
  Widget build(BuildContext context) => Glass(
        radius: 18,
        opacity: .22,
        padding: const EdgeInsets.fromLTRB(14, 2, 6, 2),
        child: Row(children: [
          const Icon(Icons.search_rounded, color: Colors.white),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _c,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _submit(),
              cursorColor: Colors.white,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: t('search_ph'),
                hintStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                filled: false, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          InkWell(
            onTap: _submit,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
            ),
          ),
        ]),
      );
}

class _Hero extends StatelessWidget {
  final VoidCallback onSearch;
  final void Function(int)? onTab;
  const _Hero({required this.onSearch, this.onTab});
  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: const WaveClipper(),
        child: Container(
          padding: EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 16, 18, 52),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF1B3F72), cNavy, Color(0xFF07152A)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Stack(clipBehavior: Clip.none, children: [
          PositionedDirectional(end: -60, top: -40, child: Container(width: 190, height: 190,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .08)))),
          PositionedDirectional(end: 18, top: 150, child: Container(width: 14, height: 14,
              decoration: BoxDecoration(shape: BoxShape.circle, color: cOrange.withValues(alpha: .7)))),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          Row(children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11)),
              alignment: Alignment.center,
              child: const Text('L', style: TextStyle(color: cBlue, fontWeight: FontWeight.w900, fontSize: 20)),
            ),
            const SizedBox(width: 10),
            const Text('LENA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 1)),
            const Spacer(),
            ListenableBuilder(
              listenable: AppState.i,
              builder: (_, __) => IconButton(tooltip: t('notifications'), 
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen())),
                icon: Badge(
                  isLabelVisible: AppState.i.unread > 0,
                  label: Text('${AppState.i.unread}'),
                  backgroundColor: cOrange,
                  child: const Icon(Icons.notifications_none_rounded, color: Colors.white),
                ),
              ),
            ),
            const RoleSwitcher(light: true),
            AccountButton(onTab: onTab, light: true),
          ]),
          const SizedBox(height: 14),
          Text(t('hero_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24)),
          const SizedBox(height: 4),
          Text(t('hero_sub'), style: const TextStyle(color: Color(0xFFC9D7EC))),
          const SizedBox(height: 14),
          _HeroSearch(onSearch: onSearch),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (ic, k) in const [(Icons.verified_rounded, 'verified'), (Icons.description_outlined, 'agreement'), (Icons.payments_outlined, 'cod')])
              Glass(
                radius: 99,
                opacity: .14,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(ic, size: 14, color: Colors.white),
                  const SizedBox(width: 5),
                  Text(t(k), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ]),
              ),
          ]),
        ]),
          ]),
        ),
      );
}

class _CatTile extends StatelessWidget {
  final Map<String, dynamic> c;
  final VoidCallback onTap;
  const _CatTile(this.c, {required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 84,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface.withValues(alpha: .86),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: .6)),
              boxShadow: const [BoxShadow(color: Color(0x0F0B1F3A), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              CircleAvatar(radius: 20, backgroundColor: cSoft, child: Icon(catIcon('${c['icon']}'), color: cBlue)),
              const SizedBox(height: 6),
              Text(catName(c), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ]),
          ),
        ),
      );
}

class _Retry extends StatelessWidget {
  final VoidCallback onTap;
  const _Retry({required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(children: [Text(t('error')), const SizedBox(height: 8), OutlinedButton(onPressed: onTap, child: Text(t('retry')))]),
      );
}

// ------------------------------------------------------------------ Cartes produit / boutique
class ProductGrid extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const ProductGrid(this.items, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final cols = max(2, (c.maxWidth / 220).floor());
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .66),
          itemBuilder: (_, i) => ProductCard(items[i]),
        );
      });
}

class ProductCard extends StatelessWidget {
  final Map<String, dynamic> p;
  const ProductCard(this.p, {super.key});
  @override
  Widget build(BuildContext context) {
    final old = p['old_price'] as num?;
    final stock = (p['stock'] as num?) ?? 0;
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}'))),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x0F0B1F3A), blurRadius: 12, offset: Offset(0, 4))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              NetImage(p['image'] as String?, radius: 0),
              if (stock > 0)
                PositionedDirectional(
                  bottom: 8, end: 8,
                  child: Material(
                    color: cBlue,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => quickAdd(context, p),
                      child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.add_shopping_cart_rounded, color: Colors.white, size: 18)),
                    ),
                  ),
                ),
              if (p['flash'] != null)
                PositionedDirectional(top: 8, start: 8, child: Pill('⚡ ${money(asMap(p['flash'])['price'])}', fg: Colors.white, bg: cOrange))
              else if (old != null && old > (p['price'] as num))
                PositionedDirectional(top: 8, start: 8,
                    child: Pill('-${(100 - 100 * (p['price'] as num) / old).round()}%', fg: Colors.white, bg: cOrange)),
              if (stock > 0 && stock <= 3)
                PositionedDirectional(bottom: 8, start: 8, child: Pill(tf('left_n', {'n': stock}), fg: Colors.white, bg: const Color(0xE6C2410C))),
              if (stock <= 0) Container(color: const Color(0x99FFFFFF), alignment: Alignment.center, child: Pill(t('out_stock'), fg: cRed, bg: Colors.white)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.2)),
              const SizedBox(height: 4),
              Row(children: [
                Text(money(p['flash'] != null ? asMap(p['flash'])['price'] : p['price']),
                    style: TextStyle(color: p['flash'] != null ? cOrange : cBlue, fontWeight: FontWeight.w900, fontSize: 15)),
                if (old != null) ...[
                  const SizedBox(width: 6),
                  Flexible(child: Text(money(old), overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: cMuted, fontSize: 11, decoration: TextDecoration.lineThrough))),
                ],
              ]),
              const SizedBox(height: 4),
              Row(children: [
                if (p['verified'] == true) ...[const Icon(Icons.verified_rounded, size: 14, color: cGreen), const SizedBox(width: 3)],
                Expanded(child: Text('${p['merchant'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cMuted, fontSize: 12))),
              ]),
              PerfLine(p),
            ]),
          ),
        ]),
      ),
    );
  }
}

class StoreChip extends StatelessWidget {
  final Map<String, dynamic> m;
  const StoreChip(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: InkWell(
          onTap: () => openStore(context, '${m['id']}'),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            width: 120,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              NetImage(m['logo'] as String?, width: 54, height: 54, radius: 27),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: Text('${m['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
                if (m['verified'] == true) ...[const SizedBox(width: 4), const Icon(Icons.verified_rounded, color: cGreen, size: 16)],
              ]),
              const SizedBox(height: 2),
              Text('${m['governorate'] ?? ''}', maxLines: 1, style: const TextStyle(color: cMuted, fontSize: 11)),
            ]),
          ),
        ),
      );
}

class StoreTile extends StatelessWidget {
  final Map<String, dynamic> m;
  const StoreTile(this.m, {super.key});
  @override
  Widget build(BuildContext context) => Box(padding: const EdgeInsets.all(10), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: NetImage(m['logo'] as String?, width: 52, height: 52, radius: 26),
          title: Row(children: [
            Flexible(child: Text('${m['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900))),
            if (m['verified'] == true) ...[const SizedBox(width: 6), const Icon(Icons.verified_rounded, color: cGreen, size: 18)],
            if (m['kind'] == 'individual') ...[const SizedBox(width: 6), Pill(t('sl_badge'), fg: cOrange)],
          ]),
          subtitle: Text('${m['governorate'] ?? ''} · ${tProducts((m['products'] as num? ?? 0).toInt())}'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => openStore(context, '${m['id']}'),
        ),
      ]);
}

// ------------------------------------------------------------------ Recherche
class SearchTab extends StatefulWidget {
  const SearchTab({super.key});
  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final _q = TextEditingController();
  int? _cat;
  List<Map<String, dynamic>> _cats = [];
  Future<List<Map<String, dynamic>>>? _f;
  String _sort = 'best';

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> l) {
    final x = [...l];
    num pr(Map p) => (p['price'] as num?) ?? 0;
    switch (_sort) {
      case 'price_up':
        x.sort((a, b) => pr(a).compareTo(pr(b)));
      case 'price_down':
        x.sort((a, b) => pr(b).compareTo(pr(a)));
      case 'new':
        x.sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
      case 'verified':
        x.sort((a, b) => (b['verified'] == true ? 1 : 0) - (a['verified'] == true ? 1 : 0));
    }
    return x;
  }

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_home').then((d) => mounted ? setState(() => _cats = asList(asMap(d)['categories'])) : null).catchError((_) => null);
    searchQuery.addListener(_fromHome);
    _loadRecent();
    if (searchQuery.value != null) {
      _fromHome();
    } else {
      _go();
    }
  }

  void _fromHome() {
    final v = searchQuery.value;
    if (v == null) return;
    _q.text = v;
    searchQuery.value = null;
    _go();
  }

  @override
  void dispose() {
    searchQuery.removeListener(_fromHome);
    super.dispose();
  }

  int _limit = 24;
  List<String> _recent = [];
  void _go({bool more = false}) {
    if (!more && _q.text.trim().length >= 2) RecentSearches.add(_q.text).then((_) => _loadRecent());
    _go2(more: more);
  }

  void _loadRecent() => RecentSearches.load().then((l) {
        if (mounted) setState(() => _recent = l);
      });

  void _go2({bool more = false}) => setState(() => _f = sb
      .rpc('mk_search', params: {'p_q': _q.text.trim().isEmpty ? null : _q.text.trim(), 'p_category': _cat, 'p_limit': more ? (_limit += 24) : (_limit = 24)})
      .then((r) => asList(r)));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              hintText: t('search_ph'),
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(50),
            child: SizedBox(
              height: 50,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(label: Text(t('see_all')), selected: _cat == null, onSelected: (_) {
                    _cat = null;
                    _go();
                  }),
                ),
                for (final c in _cats)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      avatar: Icon(catIcon('${c['icon']}'), size: 16),
                      label: Text(catName(c)),
                      selected: _cat == c['id'],
                      onSelected: (_) {
                        _cat = c['id'] as int?;
                        _go();
                      },
                    ),
                  ),
              ]),
            ),
          ),
        ),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return _Retry(onTap: _go);
            final l = _sorted(s.data ?? []);
            final recent = _q.text.trim().isEmpty && _recent.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(t('recent_searches'), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
                      for (final r in _recent)
                        ActionChip(avatar: const Icon(Icons.history_rounded, size: 16), label: Text(r), onPressed: () {
                          _q.text = r;
                          _go();
                        }),
                      TextButton(onPressed: () => RecentSearches.clear().then((_) => _loadRecent()), child: Text(t('clear'))),
                    ]),
                  )
                : const SizedBox.shrink();
            if (l.isEmpty) return ListView(padding: const EdgeInsets.all(16), children: [recent, EmptyState(t('empty'), icon: Icons.search_off_rounded)]);
            return ListView(padding: const EdgeInsets.all(16), children: [
              recent,
              Row(children: [
                Text(l.length == 1 ? t('one_result') : tf('n_results', {'n': l.length}), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
                const Spacer(),
                PopupMenuButton<String>(
                  initialValue: _sort,
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => [for (final k in const ['best', 'price_up', 'price_down', 'new', 'verified']) PopupMenuItem(value: k, child: Text(t('sort_$k')))],
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(99), border: Border.all(color: cLine)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.swap_vert_rounded, size: 18, color: cBlue),
                      const SizedBox(width: 4),
                      Text(t('sort_$_sort'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              ProductGrid(l),
              if (l.length >= _limit)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                    onPressed: () => _go(more: true),
                    icon: const Icon(Icons.expand_more_rounded),
                    label: Text(t('more')),
                  ),
                ),
            ]);
          },
        ),
      );
}

class ProductListScreen extends StatelessWidget {
  final String title;
  final int? category;
  final String? query;
  const ProductListScreen({super.key, required this.title, this.category, this.query});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Fetch(
          id: 'mk_search:${{'p_category': category, 'p_q': query}}',
          load: () => sb.rpc('mk_search', params: {'p_category': category, 'p_q': query}).then(asList),          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'));
            return ListView(padding: const EdgeInsets.all(16), children: [ProductGrid(l)]);
          },
        ),
      );
}

class StoresScreen extends StatelessWidget {
  const StoresScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('stores'))),
        body: Fetch(
          id: 'mk_stores',
          load: () => sb.rpc('mk_stores').then(asList),          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'));
            return ListView(padding: const EdgeInsets.all(16), children: [for (final m in l) StoreTile(m)]);
          },
        ),
      );
}



// ------------------------------------------------------------------ Boutique → son site LENA
// Dans l'app, une boutique s'ouvre directement sur son site LENA (/b/<nom>) : on y voit les produits et on commande
// (la commande est toujours enregistrée dans LENA). Si la boutique n'a pas encore d'adresse, on garde sa page dans l'app.
final _siteSlugs = <String, String>{};
Future<void> openShopSite(String slug, {String? product}) async {
  final u = Uri.parse('$siteBase/b/${Uri.encodeComponent(slug)}${product != null ? '/p/${Uri.encodeComponent(product)}' : ''}');
  if (kIsWeb) {
    await launchUrl(u, webOnlyWindowName: '_self');
  } else {
    await launchUrl(u, mode: LaunchMode.inAppBrowserView);
  }
}

Future<void> openStore(BuildContext context, String id, {String? product}) async {
  var slug = _siteSlugs[id];
  if (slug == null) {
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      slug = '${asMap(await sb.rpc('mk_store', params: {'p_id': id}))['site_slug'] ?? ''}';
      _siteSlugs[id] = slug;
    } catch (_) {
      slug = '';
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
  if (slug.isNotEmpty) return openShopSite(slug, product: product);
  if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: id)));
}
