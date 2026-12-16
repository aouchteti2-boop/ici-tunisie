import '../guest/visitor.dart' show requireAccount;
import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/commerce_caps.dart';
import '../../core/brand.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/config.dart';
import '../../core/contact.dart';
import '../commerce/commerce_bookings.dart';
import '../commerce/deals.dart' show TrustBadges;
import '../commerce/rewards.dart' show ShopRewardsSection;
import '../commerce/commerce_products.dart' show CommercePublicProducts, ShopCartBar;
import '../calls/calls.dart' show FreeCallButton, InAppMessageButton;
import '../chat/chat_repo.dart';
import '../commerce/commerce_orders.dart' show CommerceChatScreen;
import '../../core/acting_shop.dart' show myUidOrNull;
import '../map/base_map.dart';
import '../promos/promos.dart' show OwnerPromos;
import '../../core/motion.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/weekdays.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_repo.dart';
import '../pro/price.dart';
import '../pro/pro_extras.dart';
import '../requests/request_wizard.dart';
import '../reviews/reviews_common.dart';
import 'favorites_controller.dart';
import 'search_repo.dart';
import '../../core/glass.dart';
import '../plus/quartier_plus.dart'
    show HappyHourBanner, ShopEventsSection, bookFixedService, requestMaintenance, showBeforeAfter;

// C17 — Profil d'un professionnel : présentation, services et tarifs, zones, horaires, galerie, avis
class ProProfileScreen extends StatefulWidget {
  final String proId;
  const ProProfileScreen({super.key, required this.proId});
  @override
  State<ProProfileScreen> createState() => _ProProfileScreenState();
}

class _ProProfileScreenState extends State<ProProfileScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  DbRow? _pro;
  List<DbRow> _services = [];
  List<DbRow> _areas = [];
  List<DbRow> _rules = [];
  List<DbRow> _photos = [];
  List<DbRow> _cats = [];
  List<DbRow> _reviews = [];
  Map<String, dynamic>? _trust;
  String _place = '';
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final found = await SearchRepo.search(SearchFilters(),
          ids: [widget.proId], limit: 1);
      if (found.isEmpty) {
        if (mounted)
          setState(() {
            _failed = true;
            _loading = false;
          });
        return;
      }
      final pro = Map<String, dynamic>.from(found.first);
      try {
        pro['nationwide'] = await supabase.rpc('pro_nationwide', params: {'p_user': widget.proId}) == true;
      } catch (_) {}
      final trust = pro['account_kind'] == 'commerce'
          ? Map<String, dynamic>.from(await supabase
              .rpc('commerce_public_trust',
                  params: {'p_commerce': widget.proId}) as Map)
          : null;
      final services = await supabase
          .from('services')
          .select()
          .eq('user_id', widget.proId)
          .eq('is_active', true)
          .order('created_at');
      final areas = await supabase
          .from('professional_areas')
          .select(
              '*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
          .eq('user_id', widget.proId);
      final rules = await supabase
          .from('availability_rules')
          .select()
          .eq('user_id', widget.proId)
          .order('weekday')
          .order('start_time');
      final photos = await supabase
          .from('portfolio_items')
          .select()
          .eq('user_id', widget.proId)
          .order('created_at', ascending: false);
      final reviews = await supabase
          .from('reviews')
          .select('rating, comment, reply, created_at, photo_path')
          .eq('professional_id', widget.proId)
          .eq('is_hidden', false)
          .order('created_at', ascending: false)
          .limit(10);
      final sel = await supabase
          .from('professional_categories')
          .select('category_id')
          .eq('user_id', widget.proId);
      final ids = {for (final r in sel) r['category_id'] as String};
      final cats = (await CatalogRepo.categories())
          .where((c) => ids.contains(c['id']))
          .toList();
      final place = await GeoRepo.placeLabel(
          pro['governorate_id'] as int?, pro['delegation_id'] as int?);
      await FavoritesController.i.ensureLoaded();
      if (!mounted) return;
      setState(() {
        _pro = pro;
        _services = List<DbRow>.from(services);
        _areas = List<DbRow>.from(areas);
        _rules = List<DbRow>.from(rules);
        _photos = List<DbRow>.from(photos);
        _cats = cats;
        _reviews = List<DbRow>.from(reviews);
        _trust = trust;
        _place = place;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _failed = true;
          _loading = false;
        });
    }
  }

  String _areaLabel(DbRow a) {
    final gov = nameOf(Map<String, dynamic>.from(a['governorates'] as Map));
    if (a['delegations'] == null) return '$gov (${tr('whole_governorate')})';
    return '${nameOf(Map<String, dynamic>.from(a['delegations'] as Map))}, $gov';
  }

  String _hm(String t) => t.length >= 5 ? t.substring(0, 5) : t;

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
      );

  void _showPhoto(DbRow p) {
    if (p['before_path'] != null) {
      showBeforeAfter(context, p);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.network(publicPhotoUrl(p['storage_path'] as String),
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(Icons.image_outlined, size: 64))),
          if (((p['caption'] as String?) ?? '').isNotEmpty)
            Padding(
                padding: const EdgeInsets.all(12),
                child: Text(p['caption'] as String)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar();
    if (_loading)
      return Scaffold(
          appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final pro = _pro;
    if (_failed || pro == null) {
      return Scaffold(
          appBar: bar,
          body: Center(
              child: FilledButton(
                  onPressed: () {
                    setState(() {
                      _loading = true;
                      _failed = false;
                    });
                    _load();
                  },
                  child: Text(tr('retry')))));
    }
    final photo = pro['photo_path'] as String?;
    final desc = (pro['description'] as String?) ?? '';
    return Scaffold(
      appBar: GlassAppBar(
        actions: [
          IconButton(
              tooltip: tr('share'),
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => shareText(context,
                  '${pro['business_name'] ?? ''} ${tr('share_on_houmti')}${_place.isEmpty ? '' : ' · $_place'}')),
          IconButton(
              tooltip: tr('report'),
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showReportDialog(context,
                  type: 'professional', targetId: widget.proId)),
          AnimatedBuilder(
            animation: FavoritesController.i,
            builder: (_, __) {
              final fav = FavoritesController.i.isFav(widget.proId);
              return IconButton(
                icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: fav ? AppColors.error : null),
                onPressed: () async {
                  try {
                    await FavoritesController.i.toggle(widget.proId);
                  } catch (_) {
                    if (context.mounted)
                      showMsg(context, tr('error_generic'), error: true);
                  }
                },
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: pro['account_kind'] == 'commerce'
              ? FutureBuilder<dynamic>(
                  future: supabase.rpc('commerce_booking_info',
                      params: {'p_commerce': widget.proId}),
                  builder: (context, snap) {
                    final info = snap.data;
                    final accepts = info is Map && info['accepts'] == true;
                    return Column(mainAxisSize: MainAxisSize.min, children: [
                      ShopCartBar(commerceId: widget.proId),
                      if (accepts) ...[
                        AppButton(
                          label: tr('book_title'),
                          icon: Icons.event_available_rounded,
                          onPressed: () => Navigator.push(
                              context,
                              LenaRoute(
                                  builder: (_) =>
                                      CommerceBookingScreen(pro: pro))),
                        ),
                        const SizedBox(height: 8),
                      ],
                      CommerceActions(pro: pro),
                    ]);
                  },
                )
              : AppButton(
                  label: tr('request_quote'),
                  icon: Icons.send_rounded,
                  onPressed: () => Navigator.push(
                      context,
                      LenaRoute(
                          builder: (_) => NewRequestScreen(pros: [pro])))),
        ),
      ),
      body: SafeArea(
        child: Stack(children: [
        ListView(controller: _scroll, padding: const EdgeInsets.all(20), children: [
          FadeSlideIn(
            child: SizedBox(
              height: 230,
              child: Stack(clipBehavior: Clip.none, children: [
                // Couverture : la photo du local choisie par le pro, sinon la première photo du portfolio, sinon dégradé rouge
                Positioned.fill(
                  bottom: 50,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: pro['cover_path'] != null
                        ? Image.network(
                            publicPhotoUrl(pro['cover_path'] as String),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stack) =>
                                const _CoverFallback())
                        : _photos.isNotEmpty
                            ? Image.network(
                                publicPhotoUrl(
                                    _photos.first['storage_path'] as String),
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stack) =>
                                    const _CoverFallback())
                            : const _CoverFallback(),
                  ),
                ),
                PositionedDirectional(
                  start: 16,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                        color: AppColors.card,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: Color(0x22000000), blurRadius: 12)
                        ]),
                    child: CircleAvatar(
                      radius: 46,
                      backgroundColor: AppColors.soft,
                      backgroundImage: photo == null
                          ? null
                          : NetworkImage(publicPhotoUrl(photo)),
                      child: photo == null
                          ? Icon(Icons.person_rounded,
                              size: 44, color: AppColors.primary)
                          : null,
                    ),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Flexible(
              fit: FlexFit.loose,
              child: Text((pro['business_name'] as String?) ?? '',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 6),
            Tooltip(
                message: tr('verified'),
                child: const Icon(Icons.verified_rounded,
                    color: Color(0xFFF2551D), size: 24)),
            if (pro['account_kind'] == 'commerce') ...[
              const SizedBox(width: 8),
              OpenBadge(open: pro['open_now'] == true)
            ],
            const Spacer(),
            // Appel gratuit dans l'app (internet), sans montrer les numéros
            if (widget.proId != myUidOrNull) ...[
              if (pro['account_kind'] == 'commerce') ...[
                InAppMessageButton(onTap: () async {
                  if (!await requireAccount(context, 'acc_why_messages')) return;
                  try {
                    final id = await ChatRepo.openCommerce(widget.proId);
                    if (!context.mounted) return;
                    Navigator.push(
                        context,
                        LenaRoute(
                            builder: (_) => CommerceChatScreen(
                                conversationId: id, title: (pro['business_name'] as String?) ?? tr('commerce_chat'))));
                  } catch (e) {
                    if (context.mounted) showMsg(context, tr('error_generic'), error: true);
                  }
                }),
                const SizedBox(width: 8),
              ],
              FreeCallButton(userId: widget.proId, name: pro['business_name'] as String?),
            ],
          ]),
          if (_cats.isNotEmpty)
            Text(_cats.map(nameOf).join(' · '),
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 15)),
          if (_place.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Icon(Icons.location_on_outlined,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Expanded(
                    child: Text(_place,
                        style:
                            TextStyle(color: AppColors.textSecondary))),
              ]),
            ),
          if (((pro['rating_count'] as num?) ?? 0) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                const Icon(Icons.star_rounded, color: AppColors.gold, size: 22),
                const SizedBox(width: 4),
                Text('${pro['rating_avg']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(width: 4),
                Text('(${pro['rating_count']} ${tr('reviews_word')})',
                    style: TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
          TrustBadges(proId: widget.proId),
          if (pro['nationwide'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Icon(Icons.public_rounded, size: 18, color: Color(0xFFF2551D)),
                const SizedBox(width: 6),
                Text(tr('nw_badge'), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFF2551D))),
              ]),
            ),
          const SizedBox(height: 16),
          // D'abord ce qui fait commander : promos et produits
          if (pro['account_kind'] == 'commerce') HappyHourBanner(commerceId: widget.proId),
          OwnerPromos(ownerId: widget.proId),
          // Produits + panier seulement si la catégorie du commerce permet les commandes
          if (pro['account_kind'] == 'commerce')
            FutureBuilder<CommerceCaps>(
              future: CommerceCaps.of(widget.proId),
              builder: (_, caps) => (caps.data?.orders ?? false)
                  ? CommercePublicProducts(
                      commerceId: widget.proId, commerceName: (pro['business_name'] as String?) ?? '', scroll: _scroll)
                  : const SizedBox.shrink(),
            ),
          // Le reste est rangé dans « Infos » (boutiques) pour garder la page simple
          _InfoFold(fold: pro['account_kind'] == 'commerce', children: [
          if (pro['account_kind'] == 'commerce') ShopRewardsSection(commerceId: widget.proId),
          ShopEventsSection(proId: widget.proId),
          if (desc.isNotEmpty) ...[_section(tr('about')), Text(desc)],
          if (pro['is_exact'] == true && pro['latitude'] != null) ...[
            _section(tr('mini_map')),
            _MiniMap(
                lat: (pro['latitude'] as num).toDouble(),
                lng: (pro['longitude'] as num).toDouble()),
          ],
          _section(tr('services')),
          if (pro['account_kind'] != 'commerce')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                onPressed: () => requestMaintenance(context, pro),
                icon: const Icon(Icons.build_circle_outlined),
                label: Text(tr('mt_new')),
              ),
            ),
          if (_services.isEmpty)
            Text(tr('no_services_public'),
                style: TextStyle(color: AppColors.textSecondary)),
          for (final s in _services)
            Card(
              elevation: 0,
              color: AppColors.card,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: AppColors.border)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                            child: Text(s['title'] as String,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600))),
                        Text(
                            formatPrice(
                                s['price_type'] as String, s['price'] as num?),
                            style: const TextStyle(
                                color: AppColors.green,
                                fontWeight: FontWeight.w700)),
                      ]),
                      if (((s['description'] as String?) ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(s['description'] as String,
                            style: const TextStyle(fontSize: 13))
                      ],
                      if (s['travel_fee'] != null) ...[
                        const SizedBox(height: 4),
                        Text(
                            '${tr('travel_fee_short')} ${fmtNum(s['travel_fee'] as num)} ${tr('tnd')}',
                            style: TextStyle(
                                color: AppColors.textSecondary, fontSize: 12))
                      ],
                      if (((s['conditions'] as String?) ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(s['conditions'] as String,
                            style: TextStyle(
                                color: AppColors.textSecondary, fontSize: 12))
                      ],
                      // Prix fixe : réservation directe, sans devis
                      if (s['price_type'] == 'fixed' && s['price'] != null && pro['account_kind'] != 'commerce')
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: FilledButton.tonalIcon(
                            onPressed: () => bookFixedService(context, pro, s),
                            icon: const Icon(Icons.event_available_rounded, size: 18),
                            label: Text(tr('fx_book_short')),
                          ),
                        ),
                    ]),
              ),
            ),
          if (_trust != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      Chip(
                        avatar: const Icon(Icons.verified_rounded,
                            color: Color(0xFFF2551D), size: 18),
                        label: Text(tr('merchant_verified')),
                      ),
                      if (_trust!['response_hours'] != null)
                        Chip(
                          avatar: const Icon(Icons.timer_outlined, size: 18),
                          label: Text(
                              '${tr('average_response')}: ${_trust!['response_hours']} h'),
                        ),
                      if (_trust!['delivery_enabled'] == true)
                        Chip(
                          avatar: const Icon(Icons.delivery_dining, size: 18),
                          label: Text(tr('delivery_available')),
                        ),
                    ]),
                    for (final entry in [
                      ('returns_policy', 'returns_policy'),
                      ('delivery_policy', 'delivery_policy'),
                      ('cancellation_policy', 'cancellation_policy'),
                    ])
                      if (((_trust![entry.$1] as String?) ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              '${tr(entry.$2)}: ${_trust![entry.$1]}'),
                        ),
                  ],
                ),
              ),
            ),
          ],
          if (_areas.isNotEmpty) ...[
            _section(tr('areas_section')),
            for (final a in _areas)
              Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    const Icon(Icons.location_on_outlined, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_areaLabel(a)))
                  ])),
          ],
          if (_rules.isNotEmpty) ...[
            _section(tr('weekly_hours')),
            for (var w = 1; w <= 7; w++)
              if (_rules.any((r) => r['weekday'] == w))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                      '${weekdayName(w)} : ${_rules.where((r) => r['weekday'] == w).map((r) => '${_hm(r['start_time'] as String)}-${_hm(r['end_time'] as String)}').join(', ')}'),
                ),
          ],
          if (_photos.isNotEmpty) ...[
            _section(tr('gallery')),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: _photos.length,
              itemBuilder: (_, i) => InkWell(
                onTap: () => _showPhoto(_photos[i]),
                child: Stack(fit: StackFit.expand, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                        publicPhotoUrl(_photos[i]['storage_path'] as String),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => ColoredBox(
                            color: AppColors.border,
                            child: Icon(Icons.image_outlined))),
                  ),
                  if (_photos[i]['before_path'] != null)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(8)),
                        child: Text(tr('ba_badge'),
                            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                    ),
                ]),
              ),
            ),
          ],
          ]),
          _section(tr('reviews')),
          if (_reviews.isEmpty)
            Text(tr('no_reviews'),
                style: TextStyle(color: AppColors.textSecondary)),
          for (final r in _reviews)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Stars(value: (r['rating'] as num).toDouble(), size: 15),
                      const Spacer(),
                      Text((r['created_at'] as String).substring(0, 10),
                          style: TextStyle(
                              color: AppColors.textSecondary, fontSize: 12)),
                    ]),
                    if (((r['comment'] as String?) ?? '').isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(r['comment'] as String)),
                    if (r['photo_path'] is String)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(publicPhotoUrl(r['photo_path'] as String),
                              height: 140, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                        ),
                      ),
                    if (((r['reply'] as String?) ?? '').isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text('${tr('pro_reply')} : ${r['reply']}',
                              style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13))),
                  ]),
            ),
          const SizedBox(height: 24),
        ]),
        // Barre des rayons collée en haut quand on descend dans les produits
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<Widget?>(
            valueListenable: CommercePublicProducts.pinnedBar,
            builder: (_, bar, __) => bar == null
                ? const SizedBox.shrink()
                : Material(elevation: 3, color: AppColors.card, child: bar),
          ),
        ),
        ]),
      ),
    );
  }
}

/// Boutique : infos, horaires, photos… rangés dans un pli « Infos de la boutique » ; pro : affiché directement
class _InfoFold extends StatelessWidget {
  final bool fold;
  final List<Widget> children;
  const _InfoFold({required this.fold, required this.children});
  @override
  Widget build(BuildContext context) {
    final col = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    if (!fold) return col;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: const Icon(Icons.info_outline_rounded, color: Color(0xFF1565D8)),
          title: Text(tr('shop_infos'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(tr('shop_infos_sub'), style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [col],
        ),
      ),
    );
  }
}

/// Couverture quand le professionnel n'a pas encore de photo : dégradé rouge avec le symbole Houmti.
class _CoverFallback extends StatelessWidget {
  const _CoverFallback();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.ink,
        ),
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsetsDirectional.only(end: 24),
        child: Opacity(
            opacity: 0.25, child: IciMark(size: 120, color: Colors.white, badge: false)),
      );
}

/// Petite carte (gratuite) avec la position exacte ; un appui ouvre l'itinéraire.
class _MiniMap extends StatelessWidget {
  final double lat;
  final double lng;
  const _MiniMap({required this.lat, required this.lng});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 180,
          child: Stack(children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: LatLng(lat, lng),
                initialZoom: 15,
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.none),
                onTap: (_, __) => openDirections(context, lat, lng),
              ),
              children: [
                const BaseMapLayer(),
                MarkerLayer(markers: [
                  Marker(
                      point: LatLng(lat, lng),
                      width: 46,
                      height: 46,
                      child: const IciMark(size: 46)),
                ]),
                const MapCredit(alignment: Alignment.bottomRight),
              ],
            ),
            PositionedDirectional(
              end: 10,
              bottom: 10,
              child: Material(
                color: AppColors.card,
                elevation: 3,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => openDirections(context, lat, lng),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.directions_rounded,
                          size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(tr('directions'),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}
