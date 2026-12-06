import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/acting_shop.dart';
import '../../core/brand.dart';
import '../../core/commerce_caps.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../commerce/commerce_orders.dart' show CommerceCheckoutScreen;
import '../commerce/commerce_products.dart' show availabilityColor;
import '../commerce/cart_screen.dart' show openFlashOffer;
import '../pro/pro_extras.dart' show publicPhotoUrl, pickAndUploadProPhoto;
import '../promos/promos.dart' show PromoRepo, zoneOrGps;
import '../geo/location_controller.dart';
import '../search/pro_profile_screen.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart' show ResultsScreen, SearchScreen;
import '../catalog/catalog_repo.dart';
import '../../core/search_words.dart';
import '../../core/art.dart';
import '../../core/glass.dart';

// =====================================================================
// Houmti Now · Houmti Flash · Mes pros de confiance · Houmti Find
// Tout est « silencieux » : si le serveur ne répond pas, la section se cache.
// =====================================================================

/// Petit texte quand une rubrique du panneau est vide.
Widget panelEmpty(String text, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: AppColors.textSecondary, size: 20),
        const SizedBox(width: 8),
        Flexible(child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary))),
      ]),
    );

/// « encore 2 h » / « encore 35 min »
String timeLeft(String? iso) {
  if (iso == null) return '';
  final end = DateTime.tryParse(iso)?.toLocal();
  if (end == null) return '';
  final d = end.difference(DateTime.now());
  if (d.inMinutes <= 0) return tr('flash_ended');
  if (d.inMinutes < 60) return '${tr('flash_left')} ${d.inMinutes} min';
  return '${tr('flash_left')} ${d.inHours} h${d.inMinutes % 60 >= 10 ? ' ${d.inMinutes % 60}' : ''}';
}

void _openPro(BuildContext context, String id) {
  tapFeedback();
  Navigator.push(context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: id)));
}

class PlusRepo {
  static Future<List<DbRow>> flashNear() async {
    try {
      final at = await zoneOrGps();
      final loc = LocationController.i;
      final data = await supabase.rpc('flash_offers_near', params: {
        'p_lat': at?.latitude,
        'p_lng': at?.longitude,
        'p_limit': 12,
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
      });
      return List<DbRow>.from((data as List?) ?? const []);
    } catch (_) {
      return const [];
    }
  }

  static Future<List<String>> availableIds() async {
    try {
      final data = await supabase.rpc('available_now_ids');
      return List<String>.from((data as List?) ?? const []);
    } catch (_) {
      return const [];
    }
  }

  /// Pros de confiance (déjà servi / favoris) avec leur fiche complète.
  static Future<List<DbRow>> trusted() async {
    try {
      final rows = List<DbRow>.from((await supabase.rpc('my_trusted_pros') as List?) ?? const []);
      if (rows.isEmpty) return const [];
      final ids = rows.map((r) => r['professional_id'] as String).toList();
      final cards = await SearchRepo.search(SearchFilters.withLocation(), ids: ids, limit: 30);
      final byId = {for (final c in cards) c['user_id'] as String: c};
      return [
        for (final r in rows)
          if (byId[r['professional_id']] != null) {...byId[r['professional_id']]!, 'times': r['times'], 'is_favorite': r['is_favorite']}
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<DbRow>> findProducts(String q) async {
    if (q.trim().length < 2) return const [];
    try {
      final at = await zoneOrGps();
      final loc = LocationController.i;
      final data = await supabase.rpc('find_products', params: {
        'p_q': q.trim(),
        'p_lat': at?.latitude,
        'p_lng': at?.longitude,
        'p_limit': 12,
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
      });
      return List<DbRow>.from((data as List?) ?? const []);
    } catch (_) {
      return const [];
    }
  }
}

// ---------------------------------------------------------------------
// Bannière d'offres de l'accueil (comme « Special Offer ») : offres flash puis promos
// ---------------------------------------------------------------------
class HomeOfferBanner extends StatefulWidget {
  final VoidCallback onOpenPromos;
  const HomeOfferBanner({super.key, required this.onOpenPromos});
  @override
  State<HomeOfferBanner> createState() => _HomeOfferBannerState();
}

class _HomeOfferBannerState extends State<HomeOfferBanner> {
  List<DbRow> _items = const [];
  final _page = PageController(viewportFraction: 0.92);
  int _index = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    LocationController.i.addListener(_load);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final flash = await PlusRepo.flashNear();
    List<DbRow> promos = const [];
    try {
      final at = await zoneOrGps();
      final loc = LocationController.i;
      promos = await PromoRepo.near(at: at, governorateId: loc.governorateId, delegationId: loc.delegationId);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _items = [
          for (final f in flash) {...f, '_flash': true},
          for (final p in promos.take(6)) {...p, '_flash': false},
        ]);
    _timer?.cancel();
    if (_items.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_page.hasClients) return;
        final next = (_index + 1) % _items.length;
        _page.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items.isEmpty) return _WelcomeOffer(onTap: widget.onOpenPromos);
    return Column(children: [
      SizedBox(
        height: 156,
        child: PageView.builder(
          controller: _page,
          padEnds: false,
          itemCount: items.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (_, i) => Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: _OfferSlide(offer: items[i]),
          ),
        ),
      ),
      if (items.length > 1) ...[
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < items.length && i < 8; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == _index ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == _index ? AppColors.primary : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ]),
      ],
    ]);
  }
}

class _OfferSlide extends StatelessWidget {
  final DbRow offer;
  const _OfferSlide({required this.offer});
  @override
  Widget build(BuildContext context) {
    final flash = offer['_flash'] == true;
    // Offre flash : vert citron + texte noir ; promo : bloc « encre » (noir en mode blanc, blanc en mode noir)
    // Carte bleu nuit pour toutes les offres ; l'offre flash se reconnaît à son étiquette orange
    const bg = AppColors.ink;
    const fg = Colors.white;
    const logoColor = Colors.white;
    final img = (offer['image_path'] as String?) ?? (offer['cover_path'] as String?) ?? (offer['photo_path'] as String?);
    final details = (flash ? offer['details'] : offer['body']) as String?;
    return Pressable(
      scale: 0.98,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => flash ? openFlashOffer(context, offer) : _openPro(context, offer['owner_id'] as String),
          child: Row(children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: flash ? AppColors.red : Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                        flash ? '⚡ ${tr('flash_word')} · ${timeLeft(offer['ends_at'] as String?)}' : '🔥 ${tr('promo_word')}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 11)),
                  ),
                  const Spacer(),
                  Text((offer['title'] as String?) ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontSize: 19, fontWeight: FontWeight.w900, height: 1.15)),
                  const SizedBox(height: 4),
                  Text(
                      [
                        (offer['business_name'] as String?) ?? '',
                        if (details != null && details.isNotEmpty) details,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg.withValues(alpha: 0.75), fontSize: 12.5, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            SizedBox(
              width: 112,
              height: double.infinity,
              child: img == null
                  ? Center(child: IciMark(size: 64, color: logoColor))
                  : Image.network(publicPhotoUrl(img),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Center(child: IciMark(size: 64, color: logoColor))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Quand il n'y a encore aucune offre : une carte d'accueil utile.
class _WelcomeOffer extends StatelessWidget {
  final VoidCallback onTap;
  const _WelcomeOffer({required this.onTap});
  @override
  Widget build(BuildContext context) => Pressable(
        scale: 0.98,
        child: Material(
          color: AppColors.ink,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              tapFeedback();
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));
            },
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('banner_welcome_title'),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.onAccent, height: 1.15)),
                    const SizedBox(height: 6),
                    Text(tr('banner_welcome_sub'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onAccent)),
                  ]),
                ),
                const SizedBox(width: 10),
                IciMark(size: 70, color: AppColors.primary),
              ]),
            ),
          ),
        ),
      );
}

// ---------------------------------------------------------------------
// « Disponibles tawa » (Houmti Now) sur l'accueil client
// ---------------------------------------------------------------------
class AvailableNowStrip extends StatefulWidget {
  /// 'commerce' / 'service' / null (tous)
  final String? kind;
  /// true : affiché dans le panneau « Mon espace » (sans titre, message si vide)
  final bool inPanel;
  const AvailableNowStrip({super.key, this.kind, this.inPanel = false});
  @override
  State<AvailableNowStrip> createState() => _AvailableNowStripState();
}

class _AvailableNowStripState extends State<AvailableNowStrip> {
  List<DbRow> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
    LocationController.i.addListener(_load);
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final f = SearchFilters.withLocation()
        ..availableNow = true
        ..kind = widget.kind;
      final list = await SearchRepo.search(f, limit: 12);
      if (mounted) setState(() => _items = list);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inPanel) {
      if (_items.isEmpty) return panelEmpty(tr('panel_empty_now'), Icons.bolt_rounded);
      return SizedBox(
        height: 112,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _AvailableCard(pro: _items[i]),
        ),
      );
    }
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HomeSectionHeader(
          title: tr('available_now_title'),
          subtitle: tr('available_now_sub'),
          leading: const _LiveDot(),
          onSeeAll: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ResultsScreen(
                      filters: SearchFilters.withLocation()
                        ..availableNow = true
                        ..kind = widget.kind,
                      title: tr('available_now_title')))),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => _AvailableCard(pro: _items[i]),
          ),
        ),
      ]),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: Container(
          width: 12,
          height: 12,
          decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
        ),
      );
}

class _AvailableCard extends StatelessWidget {
  final DbRow pro;
  const _AvailableCard({required this.pro});
  @override
  Widget build(BuildContext context) {
    final photo = (pro['photo_path'] as String?) ?? (pro['cover_path'] as String?);
    final cat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    return SizedBox(
      width: 200,
      child: Pressable(
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _openPro(context, pro['user_id'] as String),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
              child: Row(children: [
                Stack(children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.soft,
                    backgroundImage: photo == null ? null : NetworkImage(publicPhotoUrl(photo)),
                    child: photo == null
                        ? Icon(pro['account_kind'] == 'commerce' ? Icons.storefront_rounded : Icons.handyman_rounded,
                            color: AppColors.primary)
                        : null,
                  ),
                  PositionedDirectional(
                    end: 0,
                    bottom: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                          color: AppColors.green, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                    ),
                  ),
                ]),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((pro['business_name'] as String?) ?? '',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (cat != null)
                      Text(nameOf(cat),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(tr('available_now_badge'),
                        style: const TextStyle(color: AppColors.green, fontSize: 12, fontWeight: FontWeight.w800)),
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

/// Titre de section de l'accueil, style épuré (titre + « Tout voir »).
class HomeSectionHeader extends StatelessWidget {
  final String title;
  /// Une phrase courte qui explique la section
  final String? subtitle;
  final Widget? leading;
  final VoidCallback? onSeeAll;
  const HomeSectionHeader({super.key, required this.title, this.subtitle, this.leading, this.onSeeAll});
  @override
  Widget build(BuildContext context) => Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            if (subtitle != null)
              Text(subtitle!, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
          ]),
        ),
        if (onSeeAll != null)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onSeeAll,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(tr('see_all'),
                  style: TextStyle(color: AppColors.accentDark, fontWeight: FontWeight.w800, fontSize: 13.5)),
            ),
          ),
      ]);
}

// ---------------------------------------------------------------------
// Mes pros de confiance (Rebook en 1 clic)
// ---------------------------------------------------------------------
class TrustedProsSection extends StatefulWidget {
  final bool inPanel;
  const TrustedProsSection({super.key, this.inPanel = false});
  @override
  State<TrustedProsSection> createState() => _TrustedProsSectionState();
}

class _TrustedProsSectionState extends State<TrustedProsSection> {
  List<DbRow> _items = const [];

  @override
  void initState() {
    super.initState();
    PlusRepo.trusted().then((v) {
      if (mounted) setState(() => _items = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inPanel) {
      if (_items.isEmpty) return panelEmpty(tr('panel_empty_trusted'), Icons.verified_outlined);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final p in _items.take(5))
          Padding(padding: const EdgeInsets.only(bottom: 10), child: TrustedProTile(pro: p)),
        if (_items.length > 5)
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TrustedProsScreen(items: _items))),
            child: Text(tr('see_all')),
          ),
      ]);
    }
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HomeSectionHeader(
          title: tr('trusted_title'),
          subtitle: tr('trusted_sub'),
          leading: const ArtIcon(Icons.verified_rounded),
          onSeeAll: _items.length > 3
              ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => TrustedProsScreen(items: _items)))
              : null,
        ),
        const SizedBox(height: 10),
        for (final p in _items.take(3))
          Padding(padding: const EdgeInsets.only(bottom: 10), child: TrustedProTile(pro: p)),
      ]),
    );
  }
}

class TrustedProsScreen extends StatelessWidget {
  final List<DbRow> items;
  const TrustedProsScreen({super.key, required this.items});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('trusted_title'))),
        body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => TrustedProTile(pro: items[i]),
        ),
      );
}

/// Ligne « pro de confiance » : photo, nom, catégorie, note, nombre de fois + bouton « Refaire ».
class TrustedProTile extends StatelessWidget {
  final DbRow pro;
  const TrustedProTile({super.key, required this.pro});

  Future<void> _again(BuildContext context) async {
    tapFeedback();
    final id = pro['user_id'] as String;
    if (pro['account_kind'] == 'commerce') {
      final caps = await CommerceCaps.of(id);
      if (!context.mounted) return;
      if (caps.orders) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => CommerceCheckoutScreen(commerceId: id)));
        return;
      }
    }
    _openPro(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final photo = (pro['photo_path'] as String?) ?? (pro['cover_path'] as String?);
    final cat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    final times = (pro['times'] as num?)?.toInt() ?? 0;
    final rated = ((pro['rating_count'] as num?) ?? 0) > 0;
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openPro(context, pro['user_id'] as String),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 52,
                height: 52,
                child: photo == null
                    ? Container(
                        color: AppColors.soft,
                        child: Icon(pro['account_kind'] == 'commerce' ? Icons.storefront_rounded : Icons.handyman_rounded,
                            color: AppColors.primary))
                    : Image.network(publicPhotoUrl(photo),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: AppColors.soft)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((pro['business_name'] as String?) ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (cat != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(20)),
                      child: Text(nameOf(cat),
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
                    ),
                  if (rated)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.star_rounded, size: 15, color: AppColors.gold),
                      Text(' ${pro['rating_avg']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ]),
                  if (times > 0)
                    Text('$times× ${tr('trusted_times')}',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => _again(context),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 40),
              ),
              child: Text(times > 0 ? tr('rebook') : tr('see')),
            ),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Houmti Find : produits trouvés dans les commerces proches (dans la recherche)
// ---------------------------------------------------------------------
class FoundProductsSection extends StatelessWidget {
  final List<DbRow> products;
  const FoundProductsSection({super.key, required this.products});

  Future<void> _open(BuildContext context, DbRow p) async {
    tapFeedback();
    final id = p['commerce_id'] as String;
    final caps = await CommerceCaps.of(id);
    if (!context.mounted) return;
    if (caps.orders) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => CommerceCheckoutScreen(commerceId: id)));
    } else {
      _openPro(context, id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Row(children: [
          Icon(Icons.inventory_2_outlined, size: 20, color: AppColors.accentDark),
          const SizedBox(width: 8),
          Expanded(
              child: Text('${tr('find_title')} · ${products.length}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        ]),
      ),
      SizedBox(
        height: 196,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: products.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) {
            final p = products[i];
            final img = p['image_path'] as String?;
            final inStock = p['in_stock'] == true;
            final state = (p['availability'] as String?) ?? (inStock ? 'available' : 'out');
            final dist = p['distance_km'] as num?;
            return SizedBox(
              width: 150,
              child: Material(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _open(context, p),
                  child: Container(
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        height: 86,
                        width: double.infinity,
                        child: img == null
                            ? Container(
                                color: AppColors.soft,
                                child: Icon(Icons.inventory_2_outlined, color: AppColors.primary, size: 34))
                            : Image.network(publicPhotoUrl(img),
                                fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: AppColors.soft)),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text((p['title'] as String?) ?? '',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('${(p['price'] as num?)?.toStringAsFixed(3) ?? '-'} ${tr('tnd')}',
                              style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.accentDark)),
                          const SizedBox(height: 2),
                          Text((p['business_name'] as String?) ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          Text(
                              [
                                tr('avail_$state'),
                                if (dist != null) '$dist ${tr('km')}',
                              ].join(' · '),
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: availabilityColor(state))),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

// ---------------------------------------------------------------------
// Côté pro / commerçant : « Disponible tawa » + offres flash
// ---------------------------------------------------------------------
class ProNowFlashCard extends StatefulWidget {
  const ProNowFlashCard({super.key});
  @override
  State<ProNowFlashCard> createState() => _ProNowFlashCardState();
}

class _ProNowFlashCardState extends State<ProNowFlashCard> {
  DateTime? _until;
  List<DbRow> _flash = const [];
  bool _busy = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final u = await supabase.rpc('my_available_until');
      final rows = await supabase
          .from('flash_offers')
          .select('id, title, details, ends_at, quantity, sold')
          .eq('owner_id', myUid)
          .gt('ends_at', DateTime.now().toUtc().toIso8601String())
          .order('ends_at');
      if (!mounted) return;
      setState(() {
        _until = u is String ? DateTime.tryParse(u)?.toLocal() : null;
        _flash = List<DbRow>.from(rows);
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  Future<void> _setAvailable(int hours) async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('set_available_now', params: {'p_hours': hours});
      await _load();
      if (mounted) showMsg(context, hours > 0 ? tr('available_on_msg') : tr('available_off_msg'));
    } catch (e) {
      if (mounted) showMsg(context, e.toString().replaceFirst(RegExp(r'^.*?message: '), '').split(',').first, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickHours() async {
    final h = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('available_for'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final h in [1, 2, 4, 8, 12, 24])
                ActionChip(
                  label: Text(h == 24 ? tr('available_24h') : '$h h', style: const TextStyle(fontWeight: FontWeight.w800)),
                  onPressed: () => Navigator.pop(ctx, h),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (h != null) await _setAvailable(h);
  }

  Future<void> _newFlash() async {
    // Commerçant : la vente flash porte sur un de ses produits (le client l'ouvre directement)
    List<DbRow> products = const [];
    try {
      final rows = await supabase
          .from('commerce_products')
          .select('id, title, price, image_path')
          .eq('commerce_id', myUid)
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .order('title');
      products = List<DbRow>.from(rows);
    } catch (_) {}
    if (!mounted) return;
    final title = TextEditingController();
    final details = TextEditingController();
    final price = TextEditingController();
    final qty = TextEditingController();
    String? image;
    String? productId = products.isEmpty ? null : products.first['id'] as String;
    var hours = 3;
    String? error;
    DbRow? selected() => productId == null ? null : products.firstWhere((p) => p['id'] == productId);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final prod = selected();
          final normal = prod?['price'] as num?;
          final newPrice = double.tryParse(price.text.trim().replaceAll(',', '.'));
          final pct = (normal != null && newPrice != null && newPrice > 0 && newPrice < normal)
              ? ((1 - newPrice / normal) * 100).round()
              : null;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('⚡ ${tr('flash_new')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(products.isEmpty ? tr('flash_new_hint') : tr('flash_product_hint'),
                    style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                if (products.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    initialValue: productId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('flash_product')),
                    items: [
                      for (final p in products)
                        DropdownMenuItem(
                            value: p['id'] as String,
                            child: Text('${p['title']} · ${(p['price'] as num).toStringAsFixed(3)} ${tr('tnd')}',
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => set(() {
                      productId = v;
                      error = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => set(() => error = null),
                    decoration: InputDecoration(
                      labelText: tr('flash_price'),
                      helperText: normal == null
                          ? null
                          : '${tr('flash_price_normal')} ${normal.toStringAsFixed(3)} ${tr('tnd')}${pct == null ? '' : '  →  -$pct %'}',
                      errorText: error,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: qty,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: tr('flash_qty'), helperText: tr('flash_qty_hint')),
                  ),
                  const SizedBox(height: 6),
                ] else
                  TextField(
                      controller: title,
                      maxLength: 80,
                      decoration: InputDecoration(labelText: tr('flash_title_label'), hintText: tr('flash_title_hint'))),
                TextField(controller: details, maxLength: 200, decoration: InputDecoration(labelText: tr('flash_details_label'))),
                if (image != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Stack(children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(publicPhotoUrl(image!), height: 120, width: double.infinity, fit: BoxFit.cover),
                      ),
                      PositionedDirectional(
                        top: 4,
                        end: 4,
                        child: IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: Colors.black54),
                          onPressed: () => set(() => image = null),
                          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ]),
                  )
                else
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () async {
                        final path = await pickAndUploadProPhoto(ctx, 'flash');
                        if (path != null) set(() => image = path);
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(tr('flash_photo')),
                    ),
                  ),
                Text(tr('flash_duration'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final h in [1, 2, 3, 6, 12])
                    ChoiceChip(label: Text('$h h'), selected: hours == h, onSelected: (_) => set(() => hours = h)),
                ]),
                const SizedBox(height: 16),
                AppButton(
                  label: tr('flash_publish'),
                  onPressed: () {
                    if (products.isNotEmpty) {
                      if (newPrice == null || newPrice <= 0 || normal == null || newPrice >= normal) {
                        set(() => error = tr('flash_price_error'));
                        return;
                      }
                    } else if (title.text.trim().length < 3) {
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                ),
              ]),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await supabase.rpc('create_flash_offer', params: {
        'p_title': title.text.trim(),
        'p_details': details.text.trim(),
        'p_hours': hours,
        if (productId != null) 'p_product': productId,
        if (productId != null) 'p_price': double.tryParse(price.text.trim().replaceAll(',', '.')),
        if (productId != null && int.tryParse(qty.text.trim()) != null) 'p_quantity': int.tryParse(qty.text.trim()),
        if (image != null) 'p_image': image,
      });
      await _load();
      if (mounted) showMsg(context, tr('flash_published'));
    } catch (e) {
      final msg = e.toString();
      final m = RegExp(r'message: ([^,]+)').firstMatch(msg);
      if (mounted) showMsg(context, m?.group(1) ?? tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _endFlash(String id) async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('end_flash_offer', params: {'p_id': id});
      await _load();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const SizedBox.shrink();
    final on = _until != null && _until!.isAfter(DateTime.now());
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: on ? AppColors.green : AppColors.border, width: on ? 1.6 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: on ? AppColors.green : AppColors.border, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('online_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              Text(
                  on
                      ? '${tr('available_until')} ${_until!.hour.toString().padLeft(2, '0')}:${_until!.minute.toString().padLeft(2, '0')}'
                      : tr('available_off_hint'),
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ]),
          ),
          Switch(
            value: on,
            onChanged: _busy ? null : (v) => v ? _pickHours() : _setAvailable(0),
          ),
        ]),
        // Explication simple : à quoi sert « En ligne »
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('💡', style: TextStyle(fontSize: 16)),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('online_explain'), style: const TextStyle(fontSize: 12.5, height: 1.3))),
          ]),
        ),
        const Divider(height: 22),
        Row(children: [
          const Text('⚡', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('flash_mine'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          TextButton.icon(
            onPressed: _busy || _flash.length >= 3 ? null : _newFlash,
            icon: const Icon(Icons.add_rounded),
            label: Text(tr('flash_new_short')),
          ),
        ]),
        if (_flash.isEmpty)
          Text(tr('flash_none'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5))
        else
          for (final f in _flash)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text((f['title'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${timeLeft(f['ends_at'] as String?)}'
                  '${f['quantity'] == null ? '' : ' · ${f['sold']}/${f['quantity']} ${tr('flash_sold')}'}'),
              trailing: TextButton(
                onPressed: _busy ? null : () => _endFlash(f['id'] as String),
                child: Text(tr('flash_stop')),
              ),
            ),
      ]),
    );
  }
}


// ---------------------------------------------------------------------
// Houmti One Request : « Chnowa t7tej lyoum ? » — on écrit comme on parle, Houmti oriente.
// ---------------------------------------------------------------------
class OneRequestCard extends StatefulWidget {
  const OneRequestCard({super.key});
  @override
  State<OneRequestCard> createState() => _OneRequestCardState();
}

class _OneRequestCardState extends State<OneRequestCard> {
  final _ctrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final text = _ctrl.text.trim();
    if (text.length < 2) {
      showMsg(context, tr('one_req_empty'));
      return;
    }
    tapFeedback();
    setState(() => _busy = true);
    DbRow? best;
    try {
      final cats = await CatalogRepo.categories();
      final found = matchCategories(text, cats);
      if (found.isNotEmpty) best = found.first;
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    if (best != null && (best['kind'] ?? 'service') == 'service') {
      // Un service : on montre les pros de cette catégorie, prêts à être choisis pour un devis
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ResultsScreen(
                    filters: SearchFilters.withLocation(categoryId: best!['id'] as String),
                    title: nameOf(best),
                    selecting: true,
                    requestText: text,
                  )));
    } else {
      // Un produit ou un commerce : recherche (commerces + produits trouvés près de chez moi)
      Navigator.push(context, MaterialPageRoute(builder: (_) => SearchScreen(initial: text)));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('one_req_title'),
              style: const TextStyle(color: AppColors.accent, fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tr('one_req_sub'), style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            minLines: 1,
            maxLines: 3,
            maxLength: 300,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _go(),
            // Texte bleu nuit sur fond blanc (le blanc sur blanc rendait la saisie invisible)
            style: const TextStyle(color: AppColors.ink, fontSize: 15.5, fontWeight: FontWeight.w600),
            cursorColor: AppColors.ink,
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              hintText: tr('one_req_hint'),
              hintStyle: const TextStyle(color: Color(0xFF7A7A7A)),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: _busy ? null : _go,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.search_rounded),
              label: Text(tr('one_req_go')),
            ),
          ),
        ]),
      );
}

// ---------------------------------------------------------------------
// Houmti Tawa : « Besoins du jour » (pain, lait, eau, gaz, œufs, pharmacie…)
// ---------------------------------------------------------------------
class DailyNeedsRow extends StatelessWidget {
  /// 'commerce' : besoins du jour ; 'service' : besoins fréquents (dépannages)
  final String kind;
  final bool inPanel;
  const DailyNeedsRow({super.key, this.kind = 'commerce', this.inPanel = false});
  @override
  Widget build(BuildContext context) {
    final shops = kind != 'service';
    final needs = shops
        ? [
            ('🥖', tr('need_bread')),
            ('🥛', tr('need_milk')),
            ('💧', tr('need_water')),
            ('🔥', tr('need_gas')),
            ('🥚', tr('need_eggs')),
            ('💊', tr('need_pharmacy')),
          ]
        : [
            ('🚰', tr('idea_plumber')),
            ('💡', tr('landing_ex_electric')),
            ('❄️', tr('need_ac')),
            ('🔑', tr('need_locksmith')),
            ('🧹', tr('landing_ex_cleaning')),
            ('🚗', tr('need_mechanic')),
          ];
    return Padding(
      padding: EdgeInsets.only(top: inPanel ? 0 : 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (!inPanel) ...[
          HomeSectionHeader(
              title: shops ? tr('needs_title') : tr('needs_services_title'),
              subtitle: shops ? tr('needs_sub') : tr('needs_services_sub')),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: needs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => Pressable(
              child: Material(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    tapFeedback();
                    Navigator.push(context, MaterialPageRoute(builder: (_) => SearchScreen(initial: needs[i].$2)));
                  },
                  child: Container(
                    width: 82,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(needs[i].$1, style: const TextStyle(fontSize: 28)),
                      const SizedBox(height: 4),
                      Text(needs[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}


// ---------------------------------------------------------------------
// Toutes les ventes flash autour de moi, avec un filtre par catégorie
// ---------------------------------------------------------------------
class AllFlashScreen extends StatefulWidget {
  const AllFlashScreen({super.key});
  @override
  State<AllFlashScreen> createState() => _AllFlashScreenState();
}

class _AllFlashScreenState extends State<AllFlashScreen> {
  List<DbRow>? _items;
  List<DbRow> _cats = const [];
  String? _cat;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final at = await zoneOrGps();
      final loc = LocationController.i;
      final data = await supabase.rpc('flash_offers_near', params: {
        'p_lat': at?.latitude,
        'p_lng': at?.longitude,
        'p_limit': 50,
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
      });
      final items = List<DbRow>.from((data as List?) ?? const []);
      final ids = items.map((e) => e['category_id']).whereType<String>().toSet();
      final cats = (await CatalogRepo.categories()).where((c) => ids.contains(c['id'])).toList();
      if (mounted) setState(() { _items = items; _cats = cats; });
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _items;
    final items = all == null ? null : (_cat == null ? all : all.where((e) => e['category_id'] == _cat).toList());
    return Scaffold(
      appBar: GlassAppBar(title: Text('⚡ ${tr('daily_flash')}')),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                if (_cats.length > 1)
                  SizedBox(
                    height: 46,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(label: Text(tr('live_all')), selected: _cat == null, onSelected: (_) => setState(() => _cat = null)),
                      ),
                      for (final c in _cats)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ChoiceChip(
                              label: Text(nameOf(c)),
                              selected: _cat == c['id'],
                              onSelected: (_) => setState(() => _cat = _cat == c['id'] ? null : c['id'] as String)),
                        ),
                    ]),
                  ),
                if (items.isEmpty) Padding(padding: const EdgeInsets.only(top: 40), child: EmptyState(icon: Icons.bolt_rounded, message: tr('flash_none'))),
                for (final f in items)
                  Card(
                    child: ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: f['image_path'] == null
                              ? ColoredBox(color: AppColors.accent, child: const Center(child: Text('⚡', style: TextStyle(fontSize: 24))))
                              : Image.network(publicPhotoUrl(f['image_path'] as String), fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => ColoredBox(color: AppColors.accent)),
                        ),
                      ),
                      title: Text('${f['product_title'] ?? f['title'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text([
                        '${f['business_name'] ?? ''}',
                        timeLeft(f['ends_at'] as String?),
                        if (f['left_count'] is num) '${tr('flash_only_left')} ${f['left_count']}',
                      ].join(' · ')),
                      trailing: f['flash_price'] is num
                          ? Text('${(f['flash_price'] as num).toStringAsFixed(3)} ${tr('tnd')}',
                              style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.green))
                          : null,
                      onTap: () => openFlashOffer(context, f),
                    ),
                  ),
              ]),
            ),
    );
  }
}
