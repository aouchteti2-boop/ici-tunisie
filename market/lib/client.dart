// Espace client : accueil, recherche, boutique, produit, panier, commande, mes commandes, profil.
import 'pipo.dart' show showPipo, Pipo;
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
import 'site_editor.dart' show shopUrl;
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
      if (tab == 1) openSearch();
      if (tab == 2) openCart();
      if (tab == 3) go(1);
      if (tab == 4) go(2);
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
  void openSearch() => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(t('tab_search'))), body: const SearchTab())));
  void openCart() => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(t('tab_cart'))), body: CartTab(onShop: () => Navigator.pop(context)))));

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
          // Client : 3 onglets seulement. Recherche, panier et « acheter depuis un post » sont sur l'accueil.
          final pages = IndexedStack(index: _i, children: [
            HomeTab(onSearch: openSearch, onTab: go, onCart: openCart),
            const OrdersTab(),
            const ProfileTab(),
          ]);
          final dests = [
            (const Icon(Icons.home_outlined), const Icon(Icons.home_rounded, color: cBlue), t('tab_home')),
            (const Icon(Icons.receipt_long_outlined), const Icon(Icons.receipt_long_rounded, color: cBlue), t('tab_orders')),
            (const Icon(Icons.person_outline_rounded), const Icon(Icons.person_rounded, color: cBlue), t('pc_account')),
          ];
          if (wide) {
            return Scaffold(
              body: Row(children: [
                NavigationRail(
                  selectedIndex: _i,
                  onDestinationSelected: go,
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: Theme.of(context).colorScheme.surface,
                  indicatorColor: cSoft,
                  leading: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      width: 48, height: 48, alignment: Alignment.center,
                      decoration: BoxDecoration(color: cNavy, borderRadius: BorderRadius.circular(14)),
                      child: Image.asset('assets/brand/lena-mark-blanc.png', width: 34, height: 33),
                    ),
                  ),
                  destinations: [for (final d in dests) NavigationRailDestination(icon: d.$1, selectedIcon: d.$2, label: Text(d.$3))],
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
            selectedIndex: _i,
            onDestinationSelected: go,
            backgroundColor: Colors.transparent,
            indicatorColor: cSoft,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: [for (final d in dests) NavigationDestination(icon: d.$1, selectedIcon: d.$2, label: d.$3)],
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
  final VoidCallback? onCart;
  const HomeTab({super.key, required this.onSearch, this.onTab, this.onCart});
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
              SliverToBoxAdapter(child: _Hero(onSearch: widget.onSearch, onTab: widget.onTab, onCart: widget.onCart)),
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
                    // Accueil C2 : boutiques en cercles (logo), catégories en tuiles photo qui défilent, produits pleine photo
                    if (stores.isNotEmpty) ...[
                      SectionTitle(t('stores'), action: t('see_all'), onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StoresScreen()))),
                      SizedBox(height: 112, child: ListView(scrollDirection: Axis.horizontal, children: [for (final m in stores) StoreChip(m)])),
                    ],
                    SectionTitle(t('categories')),
                    SizedBox(
                      height: 112,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final c in cats)
                          _CatTile(c, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductListScreen(title: catName(c), category: c['id'] as int)))),
                      ]),
                    ),
                    if (latest.isEmpty && popular.isEmpty)
                      Box(children: [EmptyState(t('no_products_yet'), icon: Icons.storefront_outlined)]),
                    // Un seul fil de produits (populaires puis nouveautés), plus simple à parcourir
                    if (popular.isNotEmpty || latest.isNotEmpty) ...[
                      SectionTitle(t('pc_for_you')),
                      ProductGrid([...popular, ...latest.where((x) => !popular.any((y) => '${y['id']}' == '${x['id']}'))]),
                    ],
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
  final VoidCallback? onCart;
  const _Hero({required this.onSearch, this.onTab, this.onCart});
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
            Image.asset('assets/brand/lena-mark-blanc.png', width: 38, height: 37, errorBuilder: (_, __, ___) => const SizedBox(width: 38)),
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
            if (onCart != null)
              ListenableBuilder(
                listenable: AppState.i,
                builder: (_, __) => IconButton(
                  tooltip: t('tab_cart'),
                  onPressed: onCart,
                  icon: Badge(isLabelVisible: AppState.i.cartCount > 0, label: Text('${AppState.i.cartCount}'), backgroundColor: cOrange,
                      child: const Icon(Icons.shopping_bag_outlined, color: Colors.white)),
                ),
              ),
            const RoleSwitcher(light: true),
          ]),
          const SizedBox(height: 10),
          // Pipo accueille le client : une phrase, pas de jargon
          ListenableBuilder(
            listenable: AppState.i,
            builder: (_, __) {
              final first = '${AppState.i.account['full_name'] ?? ''}'.trim().split(' ').first;
              return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                const Pipo('salut', size: 76),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(first.isEmpty ? t('pc_hello') : tf('pc_hello_name', {'n': first}),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22, height: 1.2)),
                    const SizedBox(height: 3),
                    Text(t('pc_hello_sub'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 13.5)),
                  ]),
                ),
              ]);
            },
          ),
          const SizedBox(height: 12),
          _HeroSearch(onSearch: onSearch),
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
  Widget build(BuildContext context) {
    final cover = '${c['cover'] ?? ''}';
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10, bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            width: 150,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x220B1F3A), blurRadius: 16, offset: Offset(0, 6))]),
            clipBehavior: Clip.antiAlias,
            child: Stack(fit: StackFit.expand, children: [
              if (cover.isNotEmpty)
                NetImage(cover, radius: 0)
              else
                Container(
                  decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFFFB38A), Color(0xFFFFE4D4)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                  alignment: AlignmentDirectional.topEnd,
                  padding: const EdgeInsets.all(12),
                  child: Icon(catIcon('${c['icon']}'), size: 44, color: Colors.white.withValues(alpha: .9)),
                ),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xCCF2551D), Color(0x00F2551D)], begin: AlignmentDirectional.centerStart, end: Alignment(0.6, 0)))),
              PositionedDirectional(
                start: 12, bottom: 10, end: 8,
                child: Text(catName(c), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17, shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)])),
              ),
            ]),
          ),
        ),
      ),
    );
  }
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
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: .72),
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
    final flash = p['flash'] != null;
    const white = TextStyle(color: Colors.white, shadows: [Shadow(color: Color(0x66000000), blurRadius: 8)]);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}'))),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x1F0B1F3A), blurRadius: 18, offset: Offset(0, 8))]),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            NetImage(p['image'] as String?, radius: 0),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0x00000000), Color(0xCC000000)], begin: Alignment(0, -.1), end: Alignment.bottomCenter))),
            if (flash)
              PositionedDirectional(top: 10, start: 10, child: Pill('⚡ ${money(asMap(p['flash'])['price'])}', fg: Colors.white, bg: cOrange))
            else if (old != null && old > (p['price'] as num))
              PositionedDirectional(top: 10, start: 10, child: Pill('-${(100 - 100 * (p['price'] as num) / old).round()}%', fg: Colors.white, bg: cOrange)),
            if (stock > 0 && stockLevel(p) == 'low')
              PositionedDirectional(top: 10, end: 10, child: Pill(t('stock_low'), fg: Colors.white, bg: const Color(0xE6C2410C))),
            PositionedDirectional(
              start: 12, end: 10, bottom: 10,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Flexible(child: Text('${p['merchant'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: white.copyWith(color: const Color(0xFFB7F5CC), fontSize: 11.5, fontWeight: FontWeight.w800))),
                  if (p['verified'] == true) ...[const SizedBox(width: 3), const Icon(Icons.verified_rounded, size: 13, color: Color(0xFFB7F5CC))],
                ]),
                const SizedBox(height: 2),
                Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: white.copyWith(fontWeight: FontWeight.w800, fontSize: 14, height: 1.2)),
                const SizedBox(height: 6),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      if (old != null && !flash)
                        Text(money(old), maxLines: 1, style: white.copyWith(color: const Color(0xCCFFFFFF), fontSize: 11, decoration: TextDecoration.lineThrough)),
                      Text(money(flash ? asMap(p['flash'])['price'] : p['price']), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: white.copyWith(fontWeight: FontWeight.w900, fontSize: 17)),
                    ]),
                  ),
                  if (stock > 0)
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => quickAdd(context, p),
                        child: const SizedBox(width: 38, height: 38, child: Icon(Icons.add_rounded, color: cNavy, size: 24)),
                      ),
                    ),
                ]),
              ]),
            ),
            if (stock <= 0) Container(color: const Color(0x99FFFFFF), alignment: Alignment.center, child: Pill(t('out_stock'), fg: cRed, bg: Colors.white)),
          ]),
        ),
      ),
    );
  }
}

class StoreChip extends StatelessWidget {
  final Map<String, dynamic> m;
  const StoreChip(this.m, {super.key});
  static const _tints = [cNavy, cOrange, cGreen, Color(0xFFDD2A7B), Color(0xFF7C3AED), cSky];
  @override
  Widget build(BuildContext context) {
    final name = '${m['name'] ?? ''}'.trim();
    final logo = '${m['logo'] ?? ''}';
    final tint = _tints[name.codeUnits.fold<int>(0, (a, b) => a + b) % _tints.length];
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 14),
      child: InkWell(
        onTap: () => openStore(context, '${m['id']}'),
        borderRadius: BorderRadius.circular(40),
        child: SizedBox(
          width: 76,
          child: Column(children: [
            Container(
              width: 72, height: 72, padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [cSky, cOrange], begin: Alignment.bottomLeft, end: Alignment.topRight)),
              child: Container(
                decoration: BoxDecoration(shape: BoxShape.circle, color: tint, border: Border.all(color: Colors.white, width: 3)),
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                child: logo.isNotEmpty
                    ? NetImage(logo, width: 66, height: 66, radius: 33)
                    : Text(name.isEmpty ? 'L' : name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 24)),
              ),
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
              if (m['verified'] == true) ...[const SizedBox(width: 2), const Icon(Icons.verified_rounded, color: cGreen, size: 13)],
            ]),
          ]),
        ),
      ),
    );
  }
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
  final u = Uri.parse(shopUrl(slug, product: product));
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
