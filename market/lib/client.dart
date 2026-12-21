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
        _ => null,
      };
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
      } catch (_) {}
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
                          go(StoreScreen(id: v));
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
              builder: (_, __) => IconButton(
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
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: '${m['id']}'))),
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
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: '${m['id']}'))),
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
        body: FutureBuilder(
          future: sb.rpc('mk_search', params: {'p_category': category, 'p_q': query}).then(asList),
          builder: (_, s) {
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
        body: FutureBuilder(
          future: sb.rpc('mk_stores').then(asList),
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'));
            return ListView(padding: const EdgeInsets.all(16), children: [for (final m in l) StoreTile(m)]);
          },
        ),
      );
}

// ------------------------------------------------------------------ Boutique
class StoreScreen extends StatelessWidget {
  final String id;
  const StoreScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: FutureBuilder(
          future: sb.rpc('mk_store', params: {'p_id': id}).then(asMap),
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final m = s.data ?? {};
            if (m.isEmpty) return Scaffold(appBar: AppBar(), body: EmptyState(t('empty')));
            final socials = asMap(m['socials']);
            return CustomScrollView(slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 170,
                actions: [
                  IconButton(
                    tooltip: t('share'),
                    onPressed: () => shareLink(context, 's', id, '${m['name']} – LENA'),
                    icon: const CircleAvatar(backgroundColor: Colors.white, child: Icon(Icons.ios_share_rounded, color: cNavy, size: 20)),
                  ),
                ],
                backgroundColor: Colors.transparent,
                flexibleSpace: ClipPath(
                  clipper: WaveClipper(),
                  child: FlexibleSpaceBar(
                    background: m['cover'] != null
                        ? NetImage(m['cover'] as String?, radius: 0)
                        : Container(
                            decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1B3F72), cNavy, Color(0xFF07152A)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                            child: Stack(children: [
                              Positioned(right: -50, top: -40, child: Container(width: 180, height: 180, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: .08)))),
                              Positioned(left: 30, bottom: 40, child: Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: cOrange.withValues(alpha: .8)))),
                            ]),
                          ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList.list(children: [
                  ClosedBanner(m),
                  Box(children: [
                    Row(children: [
                      NetImage(m['logo'] as String?, width: 64, height: 64, radius: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
                          Text('${m['governorate'] ?? ''} · ${tProducts(asList(m['products']).length)}', style: const TextStyle(color: cMuted)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (m['verified'] == true) const VerifiedBadge(),
                      const Spacer(),
                      FollowButton(merchantId: id),
                    ]),
                    if ('${m['description'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 10), Text('${m['description']}')],
                    if (socials.values.any((v) => '$v'.isNotEmpty)) ...[
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, children: [
                        for (final e in socials.entries)
                          if ('${e.value}'.startsWith('http')) ActionChip(label: Text(e.key), avatar: const Icon(Icons.link_rounded, size: 16), onPressed: () => openUrl('${e.value}')),
                      ]),
                    ],
                  ]),
                  TermsBox(asMap(m['terms'])),
                  SellerLegalBox(asMap(m['legal']), name: '${m['name']}'),
                  StoreReviews(merchantId: id, rating: m['rating'] as num?, count: (m['ratings_count'] as num?)?.toInt() ?? 0),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: () => reportDialog(context, 'merchant', id),
                      icon: const Icon(Icons.flag_outlined, size: 18, color: cMuted),
                      label: Text(t('report'), style: const TextStyle(color: cMuted)),
                    ),
                  ),
                  SectionTitle(t('m_products')),
                  if (asList(m['products']).isEmpty) EmptyState(t('empty')) else ProductGrid(asList(m['products'])),
                ]),
              ),
            ]);
          },
        ),
      );
}

class TermsBox extends StatelessWidget {
  final Map<String, dynamic> terms;
  const TermsBox(this.terms, {super.key});
  @override
  Widget build(BuildContext context) => Box(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), children: [
        ExpansionTile(
          shape: const Border(),
          leading: const Icon(Icons.policy_outlined, color: cBlue),
          title: Text(t('store_policies'), style: const TextStyle(fontWeight: FontWeight.w800)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final k in const ['delivery', 'returns', 'warranty'])
              if ('${terms[k] ?? ''}'.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${t(k == 'delivery' ? 'delivery_cond' : k == 'returns' ? 'returns_cond' : 'warranty')} : ',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: '${terms[k]}'),
                  ])),
                ),
          ],
        ),
      ]);
}

// ------------------------------------------------------------------ Produit
class ProductScreen extends StatefulWidget {
  final String id;
  const ProductScreen({super.key, required this.id});
  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late final Future<Map<String, dynamic>> _f = sb.rpc('mk_product', params: {'p_id': widget.id}).then(asMap);
  String? _variant;
  int _qty = 1, _img = 0;
  bool _seen = false;
  final _pages = PageController();

  double _price(Map<String, dynamic> p) {
    final v = asList(p['variants']).where((x) => x['label'] == _variant).firstOrNull;
    final base = ((v?['price'] as num?) ?? (p['price'] as num)).toDouble();
    final fl = p['flash'] == null ? null : asMap(p['flash'])['price'] as num?;
    return fl != null && fl < base ? fl.toDouble() : base;
  }

  bool _add(Map<String, dynamic> p) {
    final vs = asList(p['variants']);
    if (vs.isNotEmpty && _variant == null) {
      toast(context, t('pick_variant'), error: true);
      return false;
    }
    final m = asMap(p['merchant']);
    AppState.i.addToCart(CartLine(
      productId: '${p['id']}', merchantId: '${m['id']}', merchant: '${m['name']}', name: '${p['name']}',
      price: _price(p), variant: _variant, image: (p['images'] as List?)?.firstOrNull as String?, qty: _qty,
    ));
    return true;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final p = s.data ?? {};
          if (p.isEmpty) return Scaffold(appBar: AppBar(), body: EmptyState(t('empty')));
          if (!_seen) {
            _seen = true;
            WidgetsBinding.instance.addPostFrameCallback((_) => Saved.i.seen(p));
          }
          final m = asMap(p['merchant']);
          final vs = asList(p['variants']);
          final selV = vs.where((x) => x['label'] == _variant).firstOrNull;
          final vImg = '${selV?['image'] ?? ''}';
          final imgs = [if (vImg.isNotEmpty) vImg, for (final x in (p['images'] as List? ?? const [])) if ('$x' != vImg) '$x'];
          final specs = sheetRows(p);
          final checks = asList(asMap(p['category'])['checks']);
          // Stock de la variante choisie (si la boutique gère le stock par variante)
          final stock = selV != null && selV['stock'] != null ? (selV['stock'] as num).toInt() : (p['stock'] as num?)?.toInt() ?? 0;
          final old = p['old_price'] as num?;
          return Scaffold(
            appBar: AppBar(title: Text('${p['name']}', overflow: TextOverflow.ellipsis), actions: [
              ListenableBuilder(
                listenable: Saved.i,
                builder: (_, __) => IconButton(
                  tooltip: t('favorites'),
                  onPressed: () => Saved.i.toggleFav(p),
                  icon: Icon(Saved.i.isFav('${p['id']}') ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: cOrange),
                ),
              ),
              IconButton(tooltip: t('share'), onPressed: () => shareLink(context, 'p', '${p['id']}', '${p['name']} – ${money(_price(p))}'), icon: const Icon(Icons.ios_share_rounded)),
              PopupMenuButton<String>(
                onSelected: (_) => reportDialog(context, 'product', '${p['id']}'),
                itemBuilder: (_) => [PopupMenuItem(value: 'r', child: Text(t('report')))],
              ),
            ]),
            bottomNavigationBar: SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                color: Theme.of(context).colorScheme.surface,
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: stock <= 0 ? null : () => _add(p) ? toast(context, t('added')) : null,
                      icon: const Icon(Icons.add_shopping_cart_rounded),
                      label: Text(t('add_cart'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: stock <= 0
                          ? null
                          : () async {
                              if (asList(p['variants']).isNotEmpty && _variant == null) return toast(context, t('pick_variant'), error: true);
                              // connexion / inscription d'abord, puis la commande continue
                              if (!await ensureSignedIn(context, reason: t('login_to_finish')) || !context.mounted) return;
                              if (!_add(p)) return;
                              Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(merchantId: '${m['id']}')));
                            },
                      child: Text(t('order_now'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ),
                ]),
              ),
            ),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              AspectRatio(
                aspectRatio: imgs.isEmpty ? 16 / 9 : 1,
                child: imgs.isEmpty
                    ? const NetImage(null, radius: 22)
                    : PageView(key: ValueKey(vImg), controller: _pages, onPageChanged: (i) => setState(() => _img = i), children: [for (final x in imgs) NetImage(x, radius: 22)]),
              ),
              if (imgs.length > 1)
                SizedBox(
                  height: 64,
                  child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(top: 8), children: [
                    for (var i = 0; i < imgs.length; i++)
                      GestureDetector(
                        onTap: () => _pages.animateToPage(i, duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                        child: Container(
                          margin: const EdgeInsetsDirectional.only(end: 8),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: i == _img ? cBlue : Colors.transparent, width: 2)),
                          child: NetImage(imgs[i], width: 52, height: 52, radius: 10),
                        ),
                      ),
                  ]),
                ),
              const SizedBox(height: 14),
              Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
              ConditionBadge(product: p, merchant: m),
              const SizedBox(height: 6),
              Row(children: [
                Text(money(_price(p)), style: TextStyle(color: p['flash'] != null ? cOrange : cBlue, fontWeight: FontWeight.w900, fontSize: 24)),
                if (p['flash'] != null && old == null) ...[
                  const SizedBox(width: 8),
                  Text(money(p['price']), style: const TextStyle(color: cMuted, decoration: TextDecoration.lineThrough)),
                ],
                if (old != null) ...[
                  const SizedBox(width: 8),
                  Text(money(old), style: const TextStyle(color: cMuted, decoration: TextDecoration.lineThrough)),
                ],
                const Spacer(),
                stock <= 0
                    ? Pill(t('out_stock'), fg: cRed, bg: const Color(0xFFFEE2E2))
                    : stock <= 5
                        ? Pill(tf('left_n', {'n': stock}), fg: const Color(0xFFC2410C), bg: const Color(0xFFFEEDE6))
                        : Pill(t('in_stock'), fg: cGreen, bg: const Color(0xFFDCFCE7)),
              ]),
              if (p['flash'] != null)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.bolt_rounded, color: Colors.white),
                    const SizedBox(width: 6),
                    Expanded(child: Text('${t('flash')} · ${tf('flash_ends', {'t': leftTime(asMap(p['flash'])['ends_at'])})}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                    Text(tf('flash_left', {'n': asMap(p['flash'])['left']}), style: const TextStyle(color: Colors.white)),
                  ]),
                ),
              const SizedBox(height: 12),
              if (stock <= 0) StockAlertButton(productId: '${p['id']}'),
              if ('${p['size_guide'] ?? ''}'.trim().isNotEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => showSizeGuide(context, '${p['size_guide']}'),
                    icon: const Icon(Icons.straighten_rounded),
                    label: Text(t('size_guide')),
                  ),
                ),
              if (vs.isNotEmpty)
                Box(children: [
                  Text(t('variants'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final v in vs)
                      ChoiceChip(
                        avatar: '${v['image'] ?? ''}'.isNotEmpty ? CircleAvatar(backgroundImage: NetworkImage(publicUrl('${v['image']}'))) : null,
                        label: Text('${v['label']}${v['price'] != null ? ' · ${money(v['price'])}' : ''}'
                            '${v['stock'] != null && (v['stock'] as num) <= 0 ? ' · ${t('out_stock')}' : v['stock'] != null && (v['stock'] as num) <= 3 ? ' · ${tf('left_n', {'n': v['stock']})}' : ''}'),
                        selected: _variant == v['label'],
                        onSelected: v['stock'] != null && (v['stock'] as num) <= 0
                            ? null
                            : (_) => setState(() {
                                  _variant = '${v['label']}';
                                  _img = 0;
                                  if (_pages.hasClients) _pages.jumpToPage(0);
                                  final vs2 = (v['stock'] as num?)?.toInt();
                                  if (vs2 != null && _qty > vs2) _qty = vs2;
                                }),
                      ),
                  ]),
                ]),
              Box(children: [
                Row(children: [
                  Text(t('qty'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const Spacer(),
                  IconButton.filledTonal(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove)),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$_qty', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
                  IconButton.filledTonal(onPressed: _qty < min(stock, 50) ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add)),
                ]),
              ]),
              Box(color: cSoft, children: [
                Row(children: [
                  const Icon(Icons.local_shipping_outlined, color: cBlue),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tf('delivery_info', {'fee': money(p['delivery_fee'])}))),
                ]),
              ]),
              InkWell(
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: '${m['id']}'))),
                child: Box(children: [
                  Row(children: [
                    NetImage(m['logo'] as String?, width: 44, height: 44, radius: 22),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                    if (m['verified'] == true) const VerifiedBadge(),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ]),
              ),
              if ('${p['description'] ?? ''}'.isNotEmpty)
                Box(children: [
                  Text(t('description'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('${p['description']}'),
                ]),
              if (specs.isNotEmpty)
                Box(children: [
                  Text(t('specs'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  for (final sp in specs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(flex: 2, child: Text(sp.key, style: const TextStyle(color: cMuted))),
                        Expanded(flex: 3, child: Text(sp.value, style: const TextStyle(fontWeight: FontWeight.w700))),
                      ]),
                    ),
                ]),
              if (checks.isNotEmpty || '${p['defects'] ?? ''}'.trim().isNotEmpty)
                Box(color: const Color(0xFFFFF7ED), children: [
                  Row(children: [
                    const Icon(Icons.fact_check_rounded, color: cOrange),
                    const SizedBox(width: 8),
                    Expanded(child: Text(t('pc_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 4),
                  Text(t('pc_sub'), style: const TextStyle(color: cMuted, fontSize: 13)),
                  const SizedBox(height: 8),
                  if ('${p['defects'] ?? ''}'.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('⚠️ ${t('pc_defects')} : ${p['defects']}', style: const TextStyle(fontWeight: FontWeight.w700, color: cRed)),
                    ),
                  for (final c in checks)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.check_box_outline_blank_rounded, size: 18, color: cOrange),
                        const SizedBox(width: 8),
                        Expanded(child: Text(lbl(asMap(c)))),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  Text(t('pc_code'), style: const TextStyle(fontWeight: FontWeight.w800, color: cNavy, fontSize: 13)),
                ]),
              TermsBox(asMap(p['terms'])),
              RelatedProducts(productId: widget.id),
            ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Panier
class CartTab extends StatelessWidget {
  final VoidCallback onShop;
  const CartTab({super.key, required this.onShop});
  @override
  Widget build(BuildContext context) {
    final cart = AppState.i.cart;
    final byStore = <String, List<CartLine>>{};
    for (final l in cart) {
      byStore.putIfAbsent(l.merchantId, () => []).add(l);
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_cart'))),
      body: cart.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(t('cart_empty_sub'), title: t('cart_empty'), icon: Icons.shopping_bag_outlined, action: t('start_shopping'), onAction: onShop),
              ),
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (byStore.length > 1)
                Box(color: cSoft, children: [
                  Text(tf('multi_sub', {'n': byStore.length})),
                  const SizedBox(height: 10),
                  MainButton(tf('multi_button', {'n': byStore.length}), color: cOrange, icon: Icons.shopping_cart_checkout_rounded, onPressed: () async {
                    if (!await ensureSignedIn(context, reason: t('login_to_finish')) || !context.mounted) return;
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const MultiCheckoutScreen()));
                  }),
                ]),
              for (final e in byStore.entries)
                Box(children: [
                  Row(children: [
                    const Icon(Icons.storefront_rounded, color: cBlue),
                    const SizedBox(width: 8),
                    Expanded(child: Text(e.value.first.merchant, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                  ]),
                  const Divider(height: 20),
                  for (final l in e.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(children: [
                        NetImage(l.image, width: 58, height: 58),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (l.variant != null) Text(l.variant!, style: const TextStyle(color: cMuted, fontSize: 12)),
                            Text(money(l.price * l.qty), style: const TextStyle(color: cBlue, fontWeight: FontWeight.w900)),
                          ]),
                        ),
                        IconButton(onPressed: () => AppState.i.setQty(l, l.qty - 1), icon: Icon(l.qty == 1 ? Icons.delete_outline : Icons.remove)),
                        Text('${l.qty}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        IconButton(onPressed: () => AppState.i.setQty(l, l.qty + 1), icon: const Icon(Icons.add)),
                      ]),
                    ),
                  Row(children: [
                    Text(t('subtotal'), style: const TextStyle(color: cMuted)),
                    const Spacer(),
                    Text(money(e.value.fold<double>(0, (a, l) => a + l.price * l.qty)), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ]),
                  const SizedBox(height: 10),
                  MainButton(byStore.length > 1 ? tf('order_this_store', {'s': e.value.first.merchant}) : t('checkout'),
                      color: cOrange,
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () async {
                        if (!await ensureSignedIn(context, reason: t('login_to_finish')) || !context.mounted) return;
                        Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(merchantId: e.key)));
                      }),
                ]),
            ]),
    );
  }
}

// ------------------------------------------------------------------ Commande (paiement à la livraison)
class CheckoutScreen extends StatefulWidget {
  final String merchantId;
  const CheckoutScreen({super.key, required this.merchantId});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String? _address;
  bool _accept = false, _busy = false;
  List<String> _changes = const [];
  Map<String, dynamic>? _promo;
  final Map<String, Future<dynamic>> _fees = {};
  final Map<String, Future<dynamic>> _cov = {};
  Future<dynamic> _covered(String? gov) => _cov.putIfAbsent('${gov ?? ''}', () => gov == null ? Future.value(true) : sb.rpc('mk_delivery_covered', params: {'p_gov': gov}));
  Future<dynamic> _fee(String? gov) => _fees.putIfAbsent('${gov ?? ''}', () => sb.rpc('mk_delivery_fee', params: {'p_merchant': widget.merchantId, 'p_governorate': gov}));
  final String _key = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

  List<CartLine> get _lines => AppState.i.cart.where((l) => l.merchantId == widget.merchantId).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final changes = await AppState.i.checkCart();
      if (changes.isNotEmpty && mounted) setState(() => _changes = changes);
      if (!mounted) return;
      if (!await ensureSignedIn(context, reason: t('login_to_finish'))) {
        if (mounted) Navigator.pop(context);
        return;
      }
      if (mounted && !AppState.i.phoneVerified) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen()));
      }
    });
  }

  Future<void> _place() async {
    final st = AppState.i;
    if (!st.phoneVerified) return toast(context, t('need_phone'), error: true);
    final addrs = asList(st.me['addresses']);
    final addr = _address ?? addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'];
    if (addr == null) return toast(context, t('need_address'), error: true);
    if (!_accept) return toast(context, t('need_accept'), error: true);
    setState(() => _busy = true);
    try {
      final r = asMap(await sb.rpc('mk_place_order', params: {
        'p_merchant': widget.merchantId,
        'p_items': [for (final l in _lines) {'product_id': l.productId, 'qty': l.qty, 'variant': l.variant}],
        'p_address_id': addr,
        'p_payment': 'cod',
        'p_client_key': _key,
        if (_promo != null) 'p_promo': _promo!['code'],
      }));
      st.clearMerchant(widget.merchantId);
      if (!mounted) return;
      toast(context, t('order_sent'));
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${r['id']}')));
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) {
          final st = AppState.i;
          final lines = _lines;
          final addrs = asList(st.me['addresses']);
          final sel = _address ?? '${addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'] ?? ''}';
          final sub = lines.fold<double>(0, (a, l) => a + l.price * l.qty);
          final selAddr = addrs.where((a) => '${a['id']}' == sel).firstOrNull;
          return Scaffold(
            appBar: AppBar(title: Text(t('checkout'))),
            body: !st.signedIn
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (_changes.isNotEmpty)
                      Box(color: const Color(0xFFFFF3EC), children: [
                        Text(t('cart_updated'), style: const TextStyle(fontWeight: FontWeight.w900)),
                        for (final c in _changes) Text('• $c'),
                      ]),
                    // 1. Identité et téléphone vérifié
                    Box(children: [
                      Text(t('your_info'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(st.phoneVerified ? Icons.verified_user_rounded : Icons.phone_android_rounded, color: st.phoneVerified ? cGreen : cOrange),
                        title: Text('${st.account['full_name'] ?? '—'}'),
                        subtitle: Text(st.phoneVerified ? '${st.account['phone']} · ${t('phone_verified')}' : t('phone_not_verified')),
                        trailing: st.phoneVerified
                            ? null
                            : FilledButton(
                                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen())),
                                child: Text(t('verify_phone'))),
                      ),
                    ]),
                    // 2. Adresse
                    Box(children: [
                      Text(t('delivery_address'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      for (final a in addrs)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: '${a['id']}',
                          groupValue: sel,
                          onChanged: (v) => setState(() => _address = v),
                          title: Text('${a['label'] ?? a['city'] ?? ''}'.trim().isEmpty ? '${a['governorate']}' : '${a['label'] ?? a['city']}'),
                          subtitle: Text('${a['address']}, ${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                        ),
                      TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor())),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(t('add_address')),
                      ),
                    ]),
                    // 3. Récapitulatif
                    Box(children: [
                      for (final l in lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            Expanded(child: Text('${l.qty} × ${l.name}${l.variant != null ? ' (${l.variant})' : ''}')),
                            Text(money(l.price * l.qty)),
                          ]),
                        ),
                      const Divider(),
                      Row(children: [Text(t('subtotal')), const Spacer(), Text(money(sub))]),
                      FutureBuilder(
                        future: _fee(selAddr?['governorate'] as String?),
                        builder: (_, f) {
                          final disc = (_promo?['discount'] as num?) ?? 0;
                          final freeAbove = (asMap(st.settings['platform'])['free_delivery_above'] as num?) ?? 0;
                          final free = freeAbove > 0 && sub - disc >= freeAbove;
                          final fee = free ? 0 : (f.data as num?) ?? (asMap(st.settings['platform'])['default_delivery_fee'] as num?) ?? 7;
                          return Column(children: [
                            if (disc > 0) Row(children: [Text('${t('promo_code')} ${_promo!['code']}', style: const TextStyle(color: cGreen)), const Spacer(), Text('-${money(disc)}', style: const TextStyle(color: cGreen, fontWeight: FontWeight.w800))]),
                            Row(children: [Text(t('delivery_fee')), const Spacer(), Text(free ? t('free_delivery') : money(fee), style: TextStyle(color: free ? cGreen : null, fontWeight: free ? FontWeight.w900 : null))]),
                            if (!free && freeAbove > 0)
                              Padding(padding: const EdgeInsets.only(top: 2), child: Text(tf('free_delivery_hint', {'m': money(freeAbove - (sub - disc))}), style: const TextStyle(color: cOrange, fontSize: 12.5, fontWeight: FontWeight.w700))),
                            const SizedBox(height: 4),
                            Row(children: [
                              Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                              const Spacer(),
                              Text(money(sub - disc + fee), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: cBlue)),
                            ]),
                          ]);
                        },
                      ),
                    ]),
                    FutureBuilder(
                      future: _covered(selAddr?['governorate'] as String?),
                      builder: (_, c) => c.data == false
                          ? Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: cOrange.withValues(alpha: .10), borderRadius: BorderRadius.circular(20), border: Border.all(color: cOrange.withValues(alpha: .35))),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Icon(Icons.local_shipping_outlined, color: cOrange),
                                const SizedBox(width: 10),
                                Expanded(child: Text(tf('no_coverage_warn', {'gov': '${selAddr?['governorate'] ?? ''}'}), style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3))),
                              ]),
                            )
                          : const SizedBox.shrink(),
                    ),
                    PromoField(merchantId: widget.merchantId, subtotal: sub, onChanged: (v) => setState(() => _promo = v)),
                    // 4. Paiement
                    Box(children: [
                      Text(t('payment'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'cod', groupValue: 'cod', onChanged: (_) {}, title: Text(t('cod'))),
                      RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'online', groupValue: 'cod', onChanged: null, title: Text(t('online_soon'))),
                    ]),
                    CheckboxListTile(
                      value: _accept,
                      onChanged: (v) => setState(() => _accept = v == true),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(t('accept_conditions')),
                    ),
                    const SizedBox(height: 8),
                    MainButton(t('place_order'), busy: _busy, color: cOrange, onPressed: lines.isEmpty ? null : _place),
                  ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Adresses
class AddressEditor extends StatefulWidget {
  final Map<String, dynamic>? address;
  const AddressEditor({super.key, this.address});
  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: '${widget.address?['label'] ?? ''}');
  late final _addr = TextEditingController(text: '${widget.address?['address'] ?? ''}');
  late final _city = TextEditingController(text: '${widget.address?['city'] ?? ''}');
  late final _instr = TextEditingController(text: '${widget.address?['instructions'] ?? ''}');
  late String? _gov = widget.address?['governorate'] as String?;
  late bool _def = widget.address?['is_default'] == true || asList(AppState.i.me['addresses']).isEmpty;
  bool _busy = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await run(context, () async {
      await sb.rpc('mk_save_address', params: {
        'p_id': widget.address?['id'], 'p_label': _label.text.trim(), 'p_address': _addr.text.trim(), 'p_city': _city.text.trim(),
        'p_governorate': _gov, 'p_instructions': _instr.text.trim(), 'p_default': _def,
      });
      await AppState.i.refresh();
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('address'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(controller: _label, decoration: const InputDecoration(labelText: 'Maison / Travail…')),
            const SizedBox(height: 12),
            TextFormField(controller: _addr, decoration: InputDecoration(labelText: t('address')), validator: vReq, maxLines: 2),
            const SizedBox(height: 12),
            TextFormField(controller: _city, decoration: InputDecoration(labelText: t('city')), validator: vReq),
            const SizedBox(height: 12),
            GovernorateField(value: _gov, onChanged: (v) => setState(() => _gov = v)),
            const SizedBox(height: 12),
            TextFormField(controller: _instr, decoration: InputDecoration(labelText: t('instructions'))),
            SwitchListTile(value: _def, onChanged: (v) => setState(() => _def = v), title: const Text('★')),
            const SizedBox(height: 8),
            MainButton(t('save'), busy: _busy, onPressed: _save),
          ]),
        ),
      );
}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) {
          final addrs = asList(AppState.i.me['addresses']);
          return Scaffold(
            appBar: AppBar(title: Text(t('addresses'))),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor())),
              icon: const Icon(Icons.add),
              label: Text(t('add_address')),
            ),
            body: addrs.isEmpty
                ? EmptyState(t('empty'), icon: Icons.location_off_outlined)
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (final a in addrs)
                      Box(padding: const EdgeInsets.all(6), children: [
                        ListTile(
                          leading: Icon(a['is_default'] == true ? Icons.star_rounded : Icons.place_outlined, color: cBlue),
                          title: Text('${a['address']}'),
                          subtitle: Text('${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddressEditor(address: a))),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => run(context, () async {
                              await sb.rpc('mk_delete_address', params: {'p_id': a['id']});
                              await AppState.i.refresh();
                            }),
                          ),
                        ),
                      ]),
                  ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Mes commandes
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) {
    if (n['kind'] == 'mk_order_status') setState(_load);
  }

  Future<List<Map<String, dynamic>>>? _f;
  String _filter = 'current';
  bool? _wasIn;

  void _load() => _f = AppState.i.signedIn ? sb.rpc('mk_my_orders').then(asList) : Future.value(const []);

  bool _match(String s) => switch (_filter) {
        'done' => s == 'delivered',
        'cancelled' => const ['rejected', 'cancelled', 'refused', 'failed'].contains(s),
        'returns' => const ['return_requested', 'returning', 'returned', 'disputed'].contains(s),
        _ => !const ['delivered', 'rejected', 'cancelled', 'refused', 'failed', 'return_requested', 'returning', 'returned', 'disputed'].contains(s),
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    if (_wasIn != AppState.i.signedIn) {
      _wasIn = AppState.i.signedIn;
      _load();
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('my_orders'))),
      body: !AppState.i.signedIn
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(t('orders_guest'), title: t('my_orders'), icon: Icons.receipt_long_outlined, action: t('sign_in'),
                    onAction: () => ensureSignedIn(context)),
              ),
            )
          : RefreshIndicator(
              onRefresh: () async => setState(_load),
              child: FutureBuilder(
                future: _f,
                builder: (_, s) {
                  final all = s.data ?? [];
                  final l = all.where((o) => _match('${o['status']}')).toList();
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final f in const ['current', 'done', 'cancelled', 'returns'])
                        ChoiceChip(label: Text(t('f_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                    ]),
                    const SizedBox(height: 12),
                    if (s.connectionState != ConnectionState.done)
                      const Center(child: CircularProgressIndicator())
                    else if (l.isEmpty)
                      EmptyState(t('orders_empty_sub'), title: t('orders_empty'), icon: Icons.receipt_long_outlined)
                    else
                      for (final o in l)
                        Box(padding: const EdgeInsets.all(10), children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: NetImage(o['image'] as String?, width: 54, height: 54),
                            title: Text('${o['first'] ?? ''}${(o['items'] as num? ?? 1) > 1 ? ' +${(o['items'] as num) - 1}' : ''}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${o['merchant']} · ${o['number']}'),
                              const SizedBox(height: 4),
                              StatusPill('${o['status']}'),
                            ]),
                            trailing: Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900, color: cBlue)),
                            onTap: () async {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
                              setState(_load);
                            },
                          ),
                        ]),
                  ]);
                },
              ),
            ),
    );
  }
}

// ------------------------------------------------------------------ Profil et espaces
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final st = AppState.i;
    final me = st.me;
    final merchant = asMap(me['merchant']), company = asMap(me['company']), driver = asMap(me['driver']);
    void open(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_profile'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!st.signedIn)
          Box(children: [
            Text(t('guest_hello'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 4),
            Text(t('guest_sub'), style: const TextStyle(color: cMuted)),
            const SizedBox(height: 12),
            MainButton(t('sign_in'), icon: Icons.login_rounded, onPressed: () => ensureSignedIn(context)),
          ])
        else
          Box(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.person_rounded, color: cBlue)),
              title: Text('${st.account['full_name'] ?? accountLabel}', style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text(st.phoneVerified ? '${st.account['phone']} · ${t('phone_verified')}' : t('phone_not_verified')),
              trailing: st.phoneVerified ? const Icon(Icons.verified_user_rounded, color: cGreen) : null,
            ),
            if (!st.phoneVerified)
              OutlinedButton.icon(onPressed: () => open(const PhoneVerifyScreen()), icon: const Icon(Icons.sms_outlined), label: Text(t('verify_phone'))),
          ]),
        if (!st.signedIn)
          Box(padding: const EdgeInsets.all(6), children: [
            ListTile(leading: const Icon(Icons.storefront_rounded, color: cOrange), title: Text(t('become_merchant')), trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (await ensureSignedIn(context) && context.mounted) open(const MerchantHome());
                }),
            ListTile(leading: const Icon(Icons.compare_arrows_rounded, color: cBlue), title: Text(t('compare_title')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const CompareScreen())),
            ListTile(leading: const Icon(Icons.favorite_border_rounded, color: cOrange), title: Text(t('favorites')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const FavoritesScreen())),
          ]),
        if (st.signedIn) ...[
          SectionTitle(t('my_spaces')),
          Box(padding: const EdgeInsets.all(6), children: [
            _SpaceTile(Icons.storefront_rounded, merchant.isEmpty ? t('become_merchant') : t('space_merchant'),
                merchant.isEmpty ? null : '${merchant['name']} · ${t('st_${merchant['status']}')}', cOrange, () {
                  if (merchant.isEmpty) return open(const MerchantHome());
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  RoleState.i.set('merchant');
                }),
            if (company.isNotEmpty)
              _SpaceTile(Icons.local_shipping_rounded, t('space_company'), '${company['name']}', cBlue, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('company'); }),
            if (driver.isNotEmpty) _SpaceTile(Icons.two_wheeler_rounded, t('space_driver'), '${driver['company']}', cGreen, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('driver'); }),
            if (me['admin'] == true || (me['staff'] as List? ?? const []).isNotEmpty) _SpaceTile(Icons.admin_panel_settings_rounded, t('space_admin'), null, cNavy, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('admin'); }),
          ]),
          Box(padding: const EdgeInsets.all(6), children: [
            ListTile(leading: const Icon(Icons.shopping_bag_rounded, color: cBlue), title: Text(t('ju_purchases')), subtitle: Text(t('ju_purchases_sub')),
                trailing: const Icon(Icons.chevron_right), onTap: () => open(const MyPurchasesScreen())),
            ListTile(leading: const Icon(Icons.storefront_outlined), title: Text(t('followed_stores')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const FollowsScreen())),
            ListTile(leading: const Icon(Icons.favorite_border_rounded, color: cOrange), title: Text(t('favorites')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const FavoritesScreen())),
            ListTile(leading: const Icon(Icons.privacy_tip_outlined, color: cNavy), title: Text(t('pv_title')), subtitle: Text(t('pv_sub')), trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
            ListTile(leading: const Icon(Icons.support_agent_rounded, color: cOrange), title: Text(t('sp_title')), subtitle: Text(t('sp_sub')), trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportChatScreen()))),
            ListTile(leading: const Icon(Icons.manage_search_rounded, color: cOrange), title: Text(t('req_mine')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const MyRequestsScreen())),
            ListTile(leading: const Icon(Icons.card_giftcard_rounded, color: cOrange), title: Text(t('rf_title')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const ReferralScreen())),
            ListTile(leading: const Icon(Icons.verified_user_outlined), title: Text(t('reliability')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const ReliabilityScreen())),
            ListTile(leading: const Icon(Icons.compare_arrows_rounded), title: Text(t('compare_title')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const CompareScreen())),
            ListTile(leading: const Icon(Icons.place_outlined), title: Text(t('addresses')), trailing: const Icon(Icons.chevron_right), onTap: () => open(const AddressesScreen())),
            ListTile(leading: const Icon(Icons.notifications_none_rounded), title: Text(t('notifications')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const NotificationsScreen())),
          ]),
        ],
        Box(padding: const EdgeInsets.all(6), children: [
          ListTile(leading: const Icon(Icons.policy_outlined, color: cNavy), title: Text(t('lp_title')), subtitle: Text(t('lp_sub')),
              trailing: const Icon(Icons.chevron_right), onTap: () => LegalPagesScreen.open(context)),
        ]),
        Box(padding: const EdgeInsets.all(6), children: [
          if (st.signedIn) const PushTile(),
          SwitchListTile(
            secondary: Icon(st.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: cOrange),
            title: Text(t('dark_mode')),
            value: st.dark,
            onChanged: (v) => st.setDark(v),
          ),
        ]),
        Box(padding: const EdgeInsets.all(12), children: [
          Text(t('language'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('العربية')), ButtonSegment(value: 'en', label: Text('English'))],
            selected: {I18n.lang},
            onSelectionChanged: (s) => st.setLang(s.first),
          ),
        ]),
        if (st.signedIn)
          TextButton.icon(
            onPressed: () => signOut(context),
            icon: const Icon(Icons.logout_rounded, color: cRed),
            label: Text(t('sign_out'), style: const TextStyle(color: cRed)),
          ),
        const SizedBox(height: 16),
        Center(child: Text('LENA · ${t('preview_badge')} · v${const String.fromEnvironment('BUILD', defaultValue: 'dev').substring(0, 7)}', style: const TextStyle(color: cMuted, fontSize: 12))),
      ]),
    );
  }
}

class _SpaceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? sub;
  final Color color;
  final VoidCallback onTap;
  const _SpaceTile(this.icon, this.title, this.sub, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: sub == null ? null : Text(sub!),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

// ------------------------------------------------------------------ Notifications (uniquement celles de la nouvelle app)
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with AutoReload {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async {
    if (!AppState.i.signedIn) return const [];
    final r = asList(await sb
        .from('notifications')
        .select('id, kind, data, created_at, is_read')
        .eq('user_id', sb.auth.currentUser!.id)
        .like('kind', 'mk_%')
        .order('created_at', ascending: false)
        .limit(60));
    AppState.i.markRead();
    return r;
  }

  @override
  void onEvent(Map<String, dynamic> n) => setState(() => _f = _load());

  String _text(Map<String, dynamic> n) {
    final d = asMap(n['data']);
    final kind = '${n['kind']}';
    final vars = <String, Object?>{...d};
    if (d['status'] != null) {
      final s = '${d['status']}';
      vars['status'] = switch (kind) {
        'mk_order_status' => t('s_$s'),
        'mk_appeal_decided' => t('r_$s'),
        'mk_dispute_decided' => t('d_$s'),
        'mk_subscription_decided' => t('req_$s'),
        'mk_upgrade_decided' => t('up_st_$s'),
        _ => t('st_$s'),
      };
    }
    final text = tf('n_$kind', vars);
    final note = reasonText(d['note'] ?? d['reason'] ?? '');
    return note.isEmpty ? text : '$text — $note';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('notifications'))),
        body: !AppState.i.signedIn
            ? EmptyState(t('login_to_order'))
            : FutureBuilder(
                future: _f,
                builder: (_, s) {
                  if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  if (s.hasError) return EmptyState(t('error'));
                  final l = s.data ?? [];
                  if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.notifications_off_outlined);
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    for (final n in l)
                      Box(padding: const EdgeInsets.all(6), color: n['is_read'] == false ? const Color(0xFFFFF6F1) : null, children: [
                        ListTile(
                          leading: CircleAvatar(backgroundColor: n['is_read'] == false ? cOrange : cSoft,
                              child: Icon(Icons.notifications_rounded, color: n['is_read'] == false ? Colors.white : cBlue)),
                          title: Text(_text(n), style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(when(n['created_at'])),
                          onTap: asMap(n['data'])['order_id'] == null
                              ? null
                              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${asMap(n['data'])['order_id']}'))),
                        ),
                      ]),
                  ]);
                },
              ),
      );
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('favorites'))),
        body: ListenableBuilder(
          listenable: Saved.i,
          builder: (_, __) => Saved.i.favorites.isEmpty
              ? EmptyState(t('fav_empty'), icon: Icons.favorite_border_rounded)
              : ListView(padding: const EdgeInsets.all(16), children: [ProductGrid(Saved.i.favorites.values.toList())]),
        ),
      );
}

/// Bouton « + » des cartes produit : ajoute directement, ou ouvre la fiche s'il faut choisir une taille / couleur.
Future<void> quickAdd(BuildContext context, Map<String, dynamic> card) async {
  try {
    final p = asMap(await sb.rpc('mk_product', params: {'p_id': card['id']}));
    if (!context.mounted || p.isEmpty) return;
    if (asList(p['variants']).isNotEmpty) {
      toast(context, t('pick_variant'));
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}')));
      return;
    }
    final m = asMap(p['merchant']);
    final fl = p['flash'] == null ? null : asMap(p['flash'])['price'] as num?;
    final price = ((fl != null && fl < (p['price'] as num)) ? fl : p['price'] as num).toDouble();
    AppState.i.addToCart(CartLine(productId: '${p['id']}', merchantId: '${m['id']}', merchant: '${m['name']}', name: '${p['name']}',
        price: price, image: (p['images'] as List?)?.firstOrNull as String?));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('${p['name']} · ${t('added')}'),
        duration: const Duration(seconds: 2),
      ));
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

/// Écran de départ : l'espace du rôle choisi (client par défaut pour les visiteurs)
class RoleRoot extends StatelessWidget {
  const RoleRoot({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.i, RoleState.i]),
        builder: (_, __) => switch (RoleState.i.current) {
          'merchant' => const MerchantHome(),
          'company' => const CompanyHome(),
          'driver' => const DriverHome(),
          'admin' => const AdminHome(),
          _ => const ClientShell(),
        },
      );
}
