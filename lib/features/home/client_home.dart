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

/// Accueil client, version la plus simple : bonjour + zone, une recherche, 8 catégories en ronds, « Près de toi ».
class ClientHome extends StatefulWidget {
  final String firstName;
  final VoidCallback onOpenAll;
  const ClientHome({super.key, required this.firstName, required this.onOpenAll});
  @override
  State<ClientHome> createState() => _ClientHomeState();
}

class _ClientHomeState extends State<ClientHome> {
  // Les catégories les plus utiles au quotidien (le reste est dans « Tout »)
  static const _picks = [
    ('epiceries', Icons.shopping_basket_outlined, 'ch_c_epicerie'),
    ('boulangeries', Icons.bakery_dining_outlined, 'ch_c_pain'),
    ('restaurants', Icons.restaurant_outlined, 'ch_c_resto'),
    ('pharmacies', Icons.local_pharmacy_outlined, 'ch_c_pharma'),
    ('boucheries', Icons.set_meal_outlined, 'ch_c_boucherie'),
    ('fruits-legumes', Icons.eco_outlined, 'ch_c_fruits'),
    ('cafes', Icons.local_cafe_outlined, 'ch_c_cafe'),
    ('coiffure', Icons.content_cut_rounded, 'ch_c_coiffure'),
    ('plomberie', Icons.plumbing_rounded, 'ch_c_plombier'),
    ('electricite', Icons.electrical_services_rounded, 'ch_c_elec'),
    ('transport-livraison', Icons.two_wheeler_rounded, 'ch_c_livraison'),
  ];
  Map<String, DbRow> _cats = {};
  List<DbRow>? _near;
  bool _far = false;
  bool _showAll = false;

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
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => ResultsScreen(filters: SearchFilters.withLocation(categoryId: c['id'] as String), title: nameOf(c))));
  }

  Widget _circle(IconData icon, String label, VoidCallback? onTap) => Pressable(
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.text, size: 26),
            ),
            const SizedBox(height: 6),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.text)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Toujours 12 ronds (3 lignes complètes de 4), même avant que les catégories soient chargées
    final circles = <Widget>[
      for (final (slug, icon, label) in _picks)
        _circle(icon, tr(label), _cats[slug] == null ? null : () => _openCat(_cats[slug]!)),
      _circle(Icons.grid_view_rounded, tr('ch_all'), widget.onOpenAll),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: (const EdgeInsets.fromLTRB(20, 8, 20, 28))
            .add(EdgeInsets.only(top: MediaQuery.paddingOf(context).top, bottom: MediaQuery.paddingOf(context).bottom)),
        children: [
          // 1) Zone + bonjour
          const Align(alignment: AlignmentDirectional.centerStart, child: LocationChip()),
          const SizedBox(height: 2),
          Text('${helloWord()}${widget.firstName.isEmpty ? '' : ', ${widget.firstName}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.8, color: AppColors.text)),
          const SizedBox(height: 14),
          // 2) Une seule grande recherche
          KeyedSubtree(
            key: HomeTourKeys.offers,
            child: Pressable(
              scale: 0.98,
              child: GestureDetector(
                onTap: () {
                  tapFeedback();
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen(initial: '')));
                },
                child: Container(
                  height: 54,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(27)),
                  child: Row(children: [
                    Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('ch_search'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          // 3) Catégories en ronds
          KeyedSubtree(
            key: HomeTourKeys.choices,
            child: GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              mainAxisSpacing: 12,
              crossAxisSpacing: 6,
              childAspectRatio: 0.92,
              children: circles,
            ),
          ),
          const SizedBox(height: 24),
          // 4) Près de toi
          Text(_far ? tr('ch_near_far') : tr('ch_near'),
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.text)),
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
                        return Column(children: [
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
                                    side: BorderSide(color: AppColors.border),
                                  ),
                                  child: Text('${tr('ch_more')} (${rest.length})',
                                      style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.text)),
                                ),
                              ),
                            ),
                        ]);
                      }),
          ),
        ],
      ),
    );
  }
}

/// Une ligne « commerce / pro » simple : photo ronde-carrée, nom, activité, ouvert, distance, note.
class ShopRow extends StatelessWidget {
  final DbRow pro;
  const ShopRow({super.key, required this.pro});

  static const _palette = [Color(0xFFC68B4E), Color(0xFF2E7D5B), Color(0xFFD4483B), Color(0xFF3B5B8C), Color(0xFF8E5BB5), Color(0xFF0E7490)];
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
        Navigator.push(context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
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
