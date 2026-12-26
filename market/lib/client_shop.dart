// LENA – client : page boutique et page produit.
part of 'client.dart';

// ------------------------------------------------------------------ Boutique
class StoreScreen extends StatelessWidget {
  final String id;
  const StoreScreen({super.key, required this.id});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Fetch(
          id: 'mk_store:${{'p_id': id}}',
          load: () => sb.rpc('mk_store', params: {'p_id': id}).then(asMap),          builder: (_, s) {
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
                          Text('${m['governorate'] ?? ''} · ${tProducts((m['products_total'] as num?)?.toInt() ?? asList(m['products']).length)}', style: const TextStyle(color: cMuted)),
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
                  // Le site que la boutique a créé avec LENA Studio (/b/<nom>), s'il est publié.
                  if ('${m['site_slug'] ?? ''}'.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Material(
                        color: const Color(0xFFFFF3EC),
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => openUrl(shopUrl('${m['site_slug']}')),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(children: [
                              Container(
                                width: 44, height: 44,
                                decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(12)),
                                child: const Icon(Icons.language_rounded, color: Colors.white),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(t('st_site_visit'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                                  Text(t('st_site_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                                ]),
                              ),
                              const Icon(Icons.open_in_new_rounded, color: cOrange),
                            ]),
                          ),
                        ),
                      ),
                    ),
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
                  if (asList(m['products']).isEmpty) EmptyState(t('empty'))
                  else
                    StorePagedProducts(id: id, first: asList(m['products']), total: (m['products_total'] as num?)?.toInt() ?? asList(m['products']).length),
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

  void _addLine(Map<String, dynamic> p, Map<String, dynamic> m) {
    final imgs = (p['images'] as List? ?? const []);
    AppState.i.addToCart(CartLine(
      productId: '${p['id']}', merchantId: '${m['id']}', merchant: '${m['name'] ?? ''}', name: '${p['name']}',
      price: _price(p), variant: _variant, image: imgs.isEmpty ? null : '${imgs.first}', qty: _qty));
  }

  double _price(Map<String, dynamic> p) {
    final v = asList(p['variants']).where((x) => x['label'] == _variant).firstOrNull;
    final base = ((v?['price'] as num?) ?? (p['price'] as num)).toDouble();
    final fl = p['flash'] == null ? null : asMap(p['flash'])['price'] as num?;
    return fl != null && fl < base ? fl.toDouble() : base;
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
          final level = selV != null && selV['stock'] != null ? stockLevel(selV) : stockLevel(p);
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
                // Achat direct dans l'app (panier LENA → commande LENA), comme sur le site de la boutique
                child: stock <= 0
                    ? FilledButton(onPressed: null, style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)), child: Text(t('out_of_stock')))
                    : Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: cBlue, side: const BorderSide(color: cBlue, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                            onPressed: vs.isNotEmpty && _variant == null ? () => toast(context, t('pc_pick_variant'), error: true) : () {
                              _addLine(p, m);
                              toast(context, t('pc_added'));
                            },
                            icon: const Icon(Icons.add_shopping_cart_rounded),
                            label: Text(t('pc_add'), style: const TextStyle(fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                            onPressed: vs.isNotEmpty && _variant == null ? () => toast(context, t('pc_pick_variant'), error: true) : () {
                              _addLine(p, m);
                              Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(merchantId: '${m['id']}')));
                            },
                            icon: const Icon(Icons.bolt_rounded),
                            label: Text(t('pc_buy'), style: const TextStyle(fontWeight: FontWeight.w900)),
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
                    : level == 'low'
                        ? Pill(t('stock_low'), fg: const Color(0xFFC2410C), bg: const Color(0xFFFEEDE6))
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
                    if (asMap(p['flash'])['few'] == true)
                      Text(t('flash_few'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))
                    else
                      SizedBox(
                        width: 64,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ((asMap(p['flash'])['progress'] as num?) ?? 0) / 100,
                            minHeight: 7, color: Colors.white, backgroundColor: const Color(0x55FFFFFF)),
                        ),
                      ),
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
                            '${v['stock'] != null && (v['stock'] as num) <= 0 ? ' · ${t('out_stock')}' : v['stock'] != null && stockLevel(asMap(v)) == 'low' ? ' · ${t('stock_low')}' : ''}'),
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
              // Vendeur sans nom ni lien : le client voit la confiance (vérifié, note, colis livrés), pas la boutique.
              Box(children: [
                Row(children: [
                  const Icon(Icons.verified_user_rounded, color: cGreen),
                  const SizedBox(width: 10),
                  Expanded(child: Text(m['verified'] == true ? t('lena_seller_verified') : t('lena_seller'), style: const TextStyle(fontWeight: FontWeight.w900))),
                ]),
                const SizedBox(height: 4),
                Text([
                  if ((m['ratings_count'] as num? ?? 0) > 0) '★ ${((m['rating'] as num?) ?? 0).toStringAsFixed(1)}',
                  if ((m['delivered'] as num? ?? 0) > 0) tf('perf_delivered', {'n': m['delivered_plus'] == true ? '+${m['delivered']}' : '${m['delivered']}'}),
                ].join(' · '), style: const TextStyle(color: cMuted)),
              ]),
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


/// Produits d'une boutique par pages de 60 (bouton « Voir plus »).
class StorePagedProducts extends StatefulWidget {
  final String id;
  final List<Map<String, dynamic>> first;
  final int total;
  const StorePagedProducts({super.key, required this.id, required this.first, required this.total});
  @override
  State<StorePagedProducts> createState() => _StorePagedProductsState();
}

class _StorePagedProductsState extends State<StorePagedProducts> {
  late final List<Map<String, dynamic>> _items = [...widget.first];
  bool _busy = false;

  Future<void> _more() async {
    setState(() => _busy = true);
    try {
      final l = asList(await sb.rpc('mk_store_products', params: {'p_id': widget.id, 'p_offset': _items.length, 'p_limit': 60}));
      if (mounted) setState(() => _items.addAll(l));
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProductGrid(_items),
        if (_items.length < widget.total)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _more,
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.expand_more_rounded),
                label: Text(tf('see_more_n', {'n': widget.total - _items.length})),
              ),
            ),
          ),
      ]);
}
