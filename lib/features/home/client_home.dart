import '../protection/protection.dart' show ReturnOffersStrip;
import '../social/social_screens.dart' show SocialEntryCard, SocialOrdersSection;
import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/home_hero.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_picker.dart';
import '../geo/location_controller.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../search/pro_profile_screen.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart';
import '../search/lena_search_bar.dart';
import '../../core/profile_completion.dart';
import '../addresses/addresses_screens.dart' show AddressesScreen;
import '../drivers/drivers.dart' show DeliveryRequestScreen;

/// Accueil client, version la plus simple : bonjour + zone, une recherche, 8 catégories en ronds, « Près de toi ».
class ClientHome extends StatefulWidget {
  final String firstName;
  final VoidCallback onOpenAll;
  final VoidCallback? onOpenProfile;
  const ClientHome({super.key, required this.firstName, required this.onOpenAll, this.onOpenProfile});
  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  // Les catégories les plus utiles au quotidien (le reste est dans « Tout »)
  // 8 ronds seulement (2 lignes), aux couleurs Lena. Les icônes sont dans une liste const à part :
  // dans un « record » Flutter web les retirait de la police (icônes vides).
  static const _slugs = ['epiceries', 'restaurants', 'boulangeries', 'pharmacies', 'coiffure', 'plomberie', 'transport-livraison'];
  static const _labels = ['ch_c_epicerie', 'ch_c_resto', 'ch_c_pain', 'ch_c_pharma', 'ch_c_coiffure', 'ch_c_plombier', 'ch_c_livraison', 'ch_all'];
  static const _icons = <IconData>[
    Icons.shopping_basket_rounded,
    Icons.restaurant_rounded,
    Icons.bakery_dining_rounded,
    Icons.local_pharmacy_rounded,
    Icons.content_cut_rounded,
    Icons.plumbing_rounded,
    Icons.two_wheeler_rounded,
    Icons.apps_rounded,
  ];
  static const _blue = Color(0xFF1565D8), _orange = Color(0xFFF2551D), _black = Color(0xFF0B1F3A);
  static const _colors = [_blue, _orange, _black, _blue, _orange, _black, _blue, _orange];
  Map<String, DbRow> _cats = {};
  List<DbRow>? _near;
  bool _far = false;
  bool _showAll = false;
  // « À la une » : boutiques et pros mis en avant par l'admin (sponsorisés)
  List<DbRow> _featured = const [];

  static bool _hasPic(DbRow p) => ((p['photo_path'] ?? p['cover_path']) as String?)?.isNotEmpty == true;

  /// Ordre « vitrine » : commerces avec photo, puis pros avec photo, puis ceux sans photo (derrière « Voir plus »).
  /// À l'intérieur de chaque groupe on garde l'ordre de distance. Ça pousse chacun à compléter sa fiche.
  (List<DbRow>, List<DbRow>) _ranked(List<DbRow> rows) {
    final shopsPic = <DbRow>[], prosPic = <DbRow>[], rest = <DbRow>[];
    for (final p in rows) {
      if (!_hasPic(p)) {
        rest.add(p);
      } else if (p['account_kind'] == 'commerce') {
        shopsPic.add(p);
      } else {
        prosPic.add(p);
      }
    }
    final top = [...shopsPic, ...prosPic];
    // Personne n'a de photo : on montre quand même les 5 premiers pour ne pas avoir une page vide
    if (top.isEmpty) return (rest.take(5).toList(), rest.skip(5).toList());
    return (top, rest);
  }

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
    SearchRepo.featured(LocationController.i.governorateId).then((f) {
      if (mounted) setState(() => _featured = f);
    });
    try {
      final all = await CatalogRepo.categories();
      if (mounted) setState(() => _cats = {for (final c in all) '${c['slug']}': c});
    } catch (_) {}
    try {
      final c = await LocationController.i.center();
      final f = SearchFilters.withLocation()
        ..lat = c?.latitude
        ..lng = c?.longitude
        ..sort = c == null ? 'recommended' : 'distance';
      var rows = await SearchRepo.search(f, limit: 40);
      var far = false;
      // Rien dans la zone choisie : on montre les plus proches ailleurs, en le disant
      if (rows.isEmpty) {
        f
          ..governorateId = null
          ..delegationId = null;
        rows = await SearchRepo.search(f, limit: 40);
        far = rows.isNotEmpty;
      }
      if (mounted) setState(() {
        _near = rows;
        _far = far;
        _showAll = false;
      });
    } catch (_) {
      if (mounted) setState(() => _near = const []);
    }
  }

  void _openCat(DbRow c) {
    tapFeedback();
    Navigator.push(context, LenaRoute(
        builder: (_) => ResultsScreen(filters: SearchFilters.withLocation(categoryId: c['id'] as String), title: nameOf(c))));
  }

  Widget _sendCard(IconData icon, String title, String sub, Color c, bool errand) => Pressable(
        child: Material(
          color: c,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              tapFeedback();
              Navigator.push(context, LenaRoute(builder: (_) => DeliveryRequestScreen(errand: errand)));
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(13)),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const SizedBox(height: 10),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12)),
              ]),
            ),
          ),
        ),
      );

  /// Titre de section : même style partout, avec « Voir tout » si utile
  Widget _title(String text, {(String, VoidCallback)? action, String? trailing, double bottom = 10}) => Padding(
        padding: EdgeInsets.only(bottom: bottom, left: 2, right: 2),
        child: Row(children: [
          Expanded(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: -.2, color: AppColors.text)),
          ),
          if (trailing != null)
            Text(trailing, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          if (action != null)
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: action.$2,
              child: Text(action.$1, style: const TextStyle(fontWeight: FontWeight.w800, color: _blue)),
            ),
        ]),
      );

  Widget _bordered(Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );

  Widget _circle(int i) {
    final slug = i < _slugs.length ? _slugs[i] : null;
    final cat = slug == null ? null : _cats[slug];
    final onTap = slug == null ? widget.onOpenAll : (cat == null ? null : () => _openCat(cat));
    final c = _colors[i];
    return Expanded(
      child: Pressable(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: c.withValues(alpha: 0.30), blurRadius: 12, offset: const Offset(0, 5))],
              ),
              child: Icon(_icons[i], color: Colors.white, size: 28),
            ),
            const SizedBox(height: 7),
            Text(tr(_labels[i]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.text)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppTheme.dark ? AppColors.bg : const Color(0xFFEAF1FB),
      child: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: (const EdgeInsets.fromLTRB(20, 8, 20, 28))
            .add(EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: MediaQuery.paddingOf(context).bottom)),
        children: [
          // 1) Zone + bonjour
          const Align(alignment: AlignmentDirectional.centerStart, child: LocationChip()),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: helloWord()),
              if (widget.firstName.isNotEmpty) ...[
                const TextSpan(text: ', '),
                TextSpan(text: widget.firstName, style: const TextStyle(color: _blue)),
              ],
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.5, color: AppColors.text),
          ),
          const SizedBox(height: 14),
          // Le cœur de Lena : acheter ce qu'on a vu sur Instagram, Facebook, TikTok ou un site
          const SocialEntryCard(),
          // Mes achats depuis un post en cours (rien s'il n'y en a pas)
          const SocialOrdersSection(),
          // Offres flash (colis retournés remis en vente) : rien s'il n'y en a pas
          const ReturnOffersStrip(),
          // 2) Une seule grande recherche
          KeyedSubtree(
            key: HomeTourKeys.offers,
            child: const LenaSearchBar(),
          ),
          const SizedBox(height: 22),
          // 3) Catégories, dans une carte
          _title(tr('ch_sec_cats'), action: (tr('ch_see_all'), widget.onOpenAll)),
          KeyedSubtree(
            key: HomeTourKeys.choices,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 0; i < 4; i++) _circle(i)]),
                const SizedBox(height: 16),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (var i = 4; i < 8; i++) _circle(i)]),
              ]),
            ),
          ),
          const SizedBox(height: 22),
          // 4) Un livreur pour moi : envoyer un objet ou faire acheter quelque chose
          _title(tr('ch_sec_driver')),
          Row(children: [
            Expanded(child: _sendCard(Icons.send_rounded, tr('ch_send'), tr('ch_send_sub'), _orange, false)),
            const SizedBox(width: 10),
            Expanded(child: _sendCard(Icons.shopping_cart_rounded, tr('ch_errand'), tr('ch_errand_sub'), _blue, true)),
          ]),
          const SizedBox(height: 18),
          // Profil à compléter (disparaît une fois complet)
          ProfileCompletionCard(
            onlyRole: 'client',
            hideWhenFull: true,
            actions: {
              'client_name': () async => widget.onOpenProfile?.call(),
              'phone': () async => widget.onOpenProfile?.call(),
              'client_zone': () => askZoneOnce(context, force: true),
              'client_address': () => Navigator.push(context, LenaRoute(builder: (_) => const AddressesScreen())),
            },
          ),
          const SizedBox(height: 6),
          // À la une (sponsorisé)
          if (_featured.isNotEmpty) ...[
            const SizedBox(height: 4),
            _title(tr('featured_title'), trailing: tr('sponsored')),
            SizedBox(
              height: 178,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _featured.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => _FeaturedCard(pro: _featured[i]),
              ),
            ),
            const SizedBox(height: 20),
          ],
          // 5) Près de toi
          _title(_far ? tr('ch_near_far') : tr('ch_near'), bottom: 0),
          if (_far)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(tr('ch_near_far_sub'), style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            ),
          const SizedBox(height: 6),
          KeyedSubtree(
            key: HomeTourKeys.map,
            child: _near == null
                ? const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                : _near!.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 30),
                        child: Text(tr('ch_none'),
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                      )
                    : Builder(builder: (context) {
                        final (top, rest) = _ranked(_near!);
                        return Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 16, offset: Offset(0, 6))],
                          ),
                          child: Column(children: [
                          for (final p in top) ShopRow(pro: p),
                          if (_showAll) for (final p in rest) ShopRow(pro: p),
                          if (rest.isNotEmpty && !_showAll)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: OutlinedButton(
                                  onPressed: () {
                                    tapFeedback();
                                    setState(() => _showAll = true);
                                  },
                                  style: OutlinedButton.styleFrom(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                    side: const BorderSide(color: _blue, width: 1.5),
                                  ),
                                  child: Text('${tr('ch_more')} (${rest.length})',
                                      style: const TextStyle(fontWeight: FontWeight.w800, color: _blue)),
                                ),
                              ),
                            ),
                        ]));
                      }),
          ),
        ],
      ),
    ));
  }
}

/// Une ligne « commerce / pro » simple : photo ronde-carrée, nom, activité, ouvert, distance, note.
class ShopRow extends StatelessWidget {
  final DbRow pro;
  const ShopRow({super.key, required this.pro});

  static const _palette = [Color(0xFF1565D8), Color(0xFFF2551D), Color(0xFF0B1F3A)];
  static Color colorFor(String name) => _palette[name.codeUnits.fold<int>(0, (a, b) => a + b) % _palette.length];

  @override
  Widget build(BuildContext context) {
    final name = (pro['business_name'] as String?)?.trim().isNotEmpty == true ? pro['business_name'] as String : '—';
    final photo = (pro['photo_path'] ?? pro['cover_path']) as String?;
    final cat = pro['main_category'] is Map ? nameOf(Map<String, dynamic>.from(pro['main_category'] as Map)) : '';
    final open = pro['open_now'] == true;
    final km = pro['distance_km'] as num?;
    final rating = pro['rating_avg'] as num?;
    return InkWell(
      onTap: () {
        tapFeedback();
        Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 72,
              height: 72,
              child: photo != null
                  ? Image.network(publicPhotoUrl(photo), fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _Initial(name: name))
                  : _Initial(name: name),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.text)),
              if (cat.isNotEmpty)
                Text(cat, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Wrap(spacing: 10, children: [
                if (pro['account_kind'] == 'commerce')
                  Text('● ${tr(open ? 'ch_open' : 'ch_closed')}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                          color: open ? const Color(0xFF16A34A) : AppColors.textSecondary)),
                if (km != null)
                  Text(km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km',
                      style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                if (rating != null)
                  Text('★ ${rating.toStringAsFixed(1)}', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              ]),
            ]),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
        ]),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  final String name;
  const _Initial({required this.name});
  @override
  Widget build(BuildContext context) => Container(
        color: ShopRow.colorFor(name),
        alignment: Alignment.center,
        child: Text(name.characters.first.toUpperCase(),
            style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
      );
}


/// Carte « À la une » : grande photo (ou initiale colorée), nom, activité, étiquette Sponsorisé
class _FeaturedCard extends StatelessWidget {
  final DbRow pro;
  const _FeaturedCard({required this.pro});
  @override
  Widget build(BuildContext context) {
    final name = (pro['business_name'] as String?)?.trim() ?? '';
    final photo = (pro['cover_path'] ?? pro['photo_path']) as String?;
    final cat = pro['main_category'] is Map ? nameOf(Map<String, dynamic>.from(pro['main_category'] as Map)) : '';
    final c = ShopRow.colorFor(name.isEmpty ? '?' : name);
    return GestureDetector(
      onTap: () {
        tapFeedback();
        Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
      },
      child: SizedBox(
        width: 150,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(children: [
              Container(
                width: 150,
                height: 118,
                color: c,
                alignment: Alignment.center,
                child: photo != null
                    ? Image.network(publicPhotoUrl(photo), width: 150, height: 118, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink())
                    : Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
              ),
              PositionedDirectional(
                start: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0xFFF2551D), borderRadius: BorderRadius.circular(10)),
                  child: Text('★ ${tr('sponsored')}',
                      style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: AppColors.text)),
          if (cat.isNotEmpty)
            Text(cat, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ]),
      ),
    );
  }
}
