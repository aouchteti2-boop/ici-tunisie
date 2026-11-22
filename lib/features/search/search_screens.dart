import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/category_visual.dart';
import '../../core/contact.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/weekdays.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_picker.dart';
import '../geo/geo_repo.dart';
import '../map/map_screen.dart';
import '../map/user_location.dart';
import '../pro/price.dart';
import '../pro/pro_extras.dart';
import '../requests/request_wizard.dart';
import '../reviews/reviews_common.dart';
import 'favorites_controller.dart';
import 'pro_profile_screen.dart';
import 'search_repo.dart';

// C13 — Recherche : mot-clé, suggestions de catégories, historique
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  List<String> _history = [];
  List<DbRow> _cats = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    List<DbRow> cats = [];
    try {
      cats = await CatalogRepo.categories();
    } catch (_) {}
    if (mounted) setState(() { _history = prefs.getStringList('search_history') ?? []; _cats = cats; });
  }

  Future<void> _submit(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final h = [q, ..._history.where((e) => e != q)].take(8).toList();
    await prefs.setStringList('search_history', h);
    if (!mounted) return;
    setState(() => _history = h);
    Navigator.push(context, MaterialPageRoute(builder: (_) => ResultsScreen(filters: SearchFilters.withLocation(q: q))));
  }

  @override
  Widget build(BuildContext context) {
    final q = _ctrl.text.trim().toLowerCase();
    final suggestions = q.isEmpty ? <DbRow>[] : _cats.where((c) => '${c['name_fr']} ${c['name_ar']}'.toLowerCase().contains(q)).take(6).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: false,
          textInputAction: TextInputAction.search,
          onChanged: (_) => setState(() {}),
          onSubmitted: _submit,
          decoration: InputDecoration(hintText: tr('search_category'), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
        ),
        actions: [IconButton(icon: const Icon(Icons.search), onPressed: () => _submit(_ctrl.text))],
      ),
      // Sans texte : carte gratuite avec les services et les professionnels autour (style Uber)
      body: q.isEmpty
          ? ExploreView(initial: SearchFilters.withLocation())
          : ListView(padding: const EdgeInsets.all(16), children: [
        if (suggestions.isEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(backgroundColor: AppColors.soft, child: Icon(Icons.search, color: AppColors.primary)),
            title: Text('${tr('search_for')} « ${_ctrl.text.trim()} »', style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => _submit(_ctrl.text),
          ),
        if (suggestions.isNotEmpty) ...[
          Text(tr('categories'), style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final c in suggestions)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CategoryVisual(category: c, size: 44, radius: 12),
              title: Text(nameOf(c), style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExploreScreen(filters: SearchFilters.withLocation(categoryId: c['id'] as String), title: nameOf(c)))),
            ),
          const SizedBox(height: 12),
        ],
        if (_history.isNotEmpty) ...[
          Text(tr('search_history'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final h in _history) ActionChip(label: Text(h), onPressed: () => _submit(h))]),
        ],
      ]),
    );
  }
}

// C14 — Résultats (liste, filtres, pagination)
class ResultsScreen extends StatefulWidget {
  final SearchFilters filters;
  const ResultsScreen({super.key, required this.filters});
  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  static const _page = 20;
  late SearchFilters _f = widget.filters.copy();
  List<DbRow> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _failed = false;
  bool _select = false;
  final Map<String, DbRow> _picked = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toggle(DbRow pro) {
    final id = pro['user_id'] as String;
    setState(() {
      if (_picked.containsKey(id)) {
        _picked.remove(id);
      } else if (_picked.length < 5) {
        _picked[id] = pro;
      } else {
        showMsg(context, tr('max_5_pros'), error: true);
      }
    });
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _failed = false;
      }
    });
    try {
      final data = await SearchRepo.search(_f, offset: more ? _items.length : 0, limit: _page);
      if (!mounted) return;
      setState(() {
        _items = more ? [..._items, ...data] : data;
        _hasMore = data.length == _page;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; _loadingMore = false; });
    }
  }

  Future<void> _openFilters() async {
    final r = await showModalBottomSheet<SearchFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FiltersSheet(initial: _f),
    );
    if (r == null) return;
    setState(() => _f = r);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final n = _f.activeCount;
    return Scaffold(
      appBar: AppBar(
        title: Text(_f.q.isEmpty ? tr('professionals') : _f.q),
        actions: [
          IconButton(
            tooltip: tr('map'),
            icon: const Icon(Icons.map_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MapScreen(filters: _f))),
          ),
          IconButton(
            tooltip: tr('select_pros'),
            icon: Icon(_select ? Icons.close : Icons.checklist),
            onPressed: () => setState(() { _select = !_select; _picked.clear(); }),
          ),
          IconButton(
            tooltip: tr('filters'),
            onPressed: _openFilters,
            icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.tune)),
          ),
        ],
      ),
      bottomNavigationBar: _select && _picked.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: AppButton(
                  label: '${tr('quote_to_n')} ${_picked.length}',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewRequestScreen(pros: _picked.values.toList(), categoryId: _f.categoryId))),
                ),
              ),
            )
          : null,
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
                  ? EmptyState(icon: Icons.search_off, message: tr('no_pros'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _items.length + (_hasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        if (i == _items.length) {
                          return Center(
                            child: _loadingMore
                                ? const CircularProgressIndicator()
                                : TextButton(onPressed: () => _load(more: true), child: Text(tr('show_more'))),
                          );
                        }
                        final pro = _items[i];
                        return ProCard(pro: pro, selecting: _select, selected: _picked.containsKey(pro['user_id']), onToggle: () => _toggle(pro), categoryId: _f.categoryId);
                      },
                    ),
    );
  }
}

// C16 — Filtres : catégorie, sous-catégorie, zone, prix, jour de disponibilité
class FiltersSheet extends StatefulWidget {
  final SearchFilters initial;
  const FiltersSheet({super.key, required this.initial});
  @override
  State<FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<FiltersSheet> {
  late SearchFilters _f = widget.initial.copy();
  late final _min = TextEditingController(text: _f.minPrice == null ? '' : fmtNum(_f.minPrice!));
  late final _max = TextEditingController(text: _f.maxPrice == null ? '' : fmtNum(_f.maxPrice!));
  List<DbRow> _cats = [];
  List<DbRow> _subs = [];
  Key _geoKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final cats = await CatalogRepo.categories();
      final subs = _f.categoryId == null ? <DbRow>[] : await CatalogRepo.subcategories(_f.categoryId!);
      if (mounted) setState(() { _cats = cats; _subs = subs; });
    } catch (_) {}
  }

  Future<void> _pickCat(String? c) async {
    setState(() { _f.categoryId = c; _f.subcategoryId = null; _subs = []; });
    if (c == null) return;
    try {
      final subs = await CatalogRepo.subcategories(c);
      if (mounted) setState(() => _subs = subs);
    } catch (_) {}
  }

  void _apply() {
    final minT = _min.text.trim();
    final maxT = _max.text.trim();
    final mn = minT.isEmpty ? null : parsePrice(minT);
    final mx = maxT.isEmpty ? null : parsePrice(maxT);
    if ((minT.isNotEmpty && mn == null) || (maxT.isNotEmpty && mx == null) || (mn != null && mx != null && mn > mx)) {
      showMsg(context, tr('invalid_price'), error: true);
      return;
    }
    _f.minPrice = mn;
    _f.maxPrice = mx;
    Navigator.pop(context, _f);
  }

  void _reset() {
    setState(() {
      _f = SearchFilters(q: _f.q);
      _subs = [];
      _min.clear();
      _max.clear();
      _geoKey = UniqueKey();
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(tr('filters'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              TextButton(onPressed: _reset, child: Text(tr('reset'))),
            ]),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey('cat-${_f.categoryId}'),
              initialValue: _f.categoryId,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('service_category')),
              items: [
                DropdownMenuItem<String>(value: null, child: Text(tr('all'))),
                for (final c in _cats) DropdownMenuItem(value: c['id'] as String, child: Text(nameOf(c))),
              ],
              onChanged: _pickCat,
            ),
            const SizedBox(height: 14),
            if (_subs.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: ValueKey('sub-${_f.categoryId}-${_f.subcategoryId}'),
                initialValue: _f.subcategoryId,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('service_subcategory')),
                items: [
                  DropdownMenuItem<String>(value: null, child: Text(tr('all'))),
                  for (final s in _subs) DropdownMenuItem(value: s['id'] as String, child: Text(nameOf(s))),
                ],
                onChanged: (v) => setState(() => _f.subcategoryId = v),
              ),
              const SizedBox(height: 14),
            ],
            GeoPicker(
              key: _geoKey,
              governorateId: _f.governorateId,
              delegationId: _f.delegationId,
              requireDelegation: false,
              onChanged: (g, d) { _f.governorateId = g; _f.delegationId = d; },
            ),
            Row(children: [
              Expanded(child: AppField(controller: _min, label: tr('price_min'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
              const SizedBox(width: 12),
              Expanded(child: AppField(controller: _max, label: tr('price_max'), keyboard: const TextInputType.numberWithOptions(decimal: true))),
            ]),
            DropdownButtonFormField<double>(
              key: ValueKey('km-${_f.maxKm}'),
              initialValue: _f.maxKm,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('max_distance')),
              items: [
                DropdownMenuItem<double>(value: null, child: Text(tr('all'))),
                for (final k in [5.0, 10.0, 25.0, 50.0, 100.0]) DropdownMenuItem(value: k, child: Text('${k.toInt()} ${tr('km')}')),
              ],
              onChanged: (v) async {
                if (v == null) {
                  setState(() => _f.maxKm = null);
                  return;
                }
                final p = await getUserLocation(context);
                if (p == null || !mounted) return;
                setState(() { _f.maxKm = v; _f.lat = p.latitude; _f.lng = p.longitude; });
              },
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<double>(
              key: ValueKey('rt-${_f.minRating}'),
              initialValue: _f.minRating,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('min_rating')),
              items: [
                DropdownMenuItem<double>(value: null, child: Text(tr('all'))),
                for (final r in [3.0, 4.0, 4.5]) DropdownMenuItem(value: r, child: Text('$r ★ ${tr('rating_and_up')}')),
              ],
              onChanged: (v) => setState(() => _f.minRating = v),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              key: ValueKey('wd-${_f.weekday}'),
              initialValue: _f.weekday,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('available_on')),
              items: [
                DropdownMenuItem<int>(value: null, child: Text(tr('all'))),
                for (var w = 1; w <= 7; w++) DropdownMenuItem(value: w, child: Text(weekdayName(w))),
              ],
              onChanged: (v) => setState(() => _f.weekday = v),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _f.sort,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('sort_results')),
              items: [
                for (final option in [
                  'recommended',
                  'rating',
                  'price_low',
                  'price_high',
                  'distance',
                  'open_now',
                ])
                  DropdownMenuItem(
                    value: option,
                    child: Text(tr('sort_$option')),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _f.sort = value ?? 'recommended'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('delivery_available_only')),
              value: _f.deliveryOnly,
              onChanged: (value) => setState(() => _f.deliveryOnly = value),
            ),
            const SizedBox(height: 20),
            AppButton(label: tr('apply'), onPressed: _apply),
          ]),
        ),
      );
}

// Carte d'un professionnel (style « service card ») : photo, nom, note, distance, prix, bouton devis
class ProCard extends StatelessWidget {
  final DbRow pro;
  final bool selecting;
  final bool selected;
  final VoidCallback? onToggle;
  /// Catégorie recherchée : la demande de devis s'ouvre directement sur ce service.
  final String? categoryId;
  const ProCard({super.key, required this.pro, this.selecting = false, this.selected = false, this.onToggle, this.categoryId});

  @override
  Widget build(BuildContext context) {
    final id = pro['user_id'] as String;
    final photo = pro['photo_path'] as String?;
    final minPrice = pro['min_price'] as num?;
    final rated = ((pro['rating_count'] as num?) ?? 0) > 0;
    final commerce = pro['account_kind'] == 'commerce';
    final mainCat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    return AnimatedBuilder(
      animation: FavoritesController.i,
      builder: (context, _) {
        final fav = FavoritesController.i.isFav(id);
        return Pressable(
          scale: 0.98,
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: selecting
                  ? onToggle
                  : () {
                      tapFeedback();
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: id)));
                    },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 2 : 1),
                  boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 84,
                      height: 84,
                      child: photo == null
                          ? Container(color: AppColors.soft, child: const Icon(Icons.person_rounded, size: 44, color: AppColors.primary))
                          : Image.network(publicPhotoUrl(photo), fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) => Container(color: AppColors.soft, child: const Icon(Icons.person_rounded, size: 44, color: AppColors.primary))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(
                          child: Text((pro['business_name'] as String?) ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.verified, size: 16, color: Color(0xFF1D9BF0)),
                      ]),
                      if (mainCat != null || commerce) ...[
                        const SizedBox(height: 3),
                        Row(children: [
                          if (mainCat != null)
                            Flexible(
                              child: Text(nameOf(mainCat), maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                          if (commerce) ...[const SizedBox(width: 6), OpenBadge(open: pro['open_now'] == true)],
                        ]),
                      ],
                      const SizedBox(height: 3),
                      Row(children: [
                        if (rated) ...[
                          const Icon(Icons.star_rounded, size: 18, color: AppColors.gold),
                          Text(' ${pro['rating_avg']} ', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text('(${pro['rating_count']})', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          const SizedBox(width: 8),
                        ],
                        if (pro['distance_km'] != null) ...[
                          const Icon(Icons.near_me_rounded, size: 14, color: AppColors.textSecondary),
                          Text(' ${pro['is_exact'] == true ? '' : '≈ '}${pro['distance_km']} ${tr('km')}',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                        ],
                      ]),
                      const SizedBox(height: 2),
                      FutureBuilder<String>(
                        future: GeoRepo.placeLabel(pro['governorate_id'] as int?, pro['delegation_id'] as int?),
                        builder: (context, s) => Text(s.data ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      ),
                      const SizedBox(height: 6),
                      if (commerce)
                        CommerceActions(pro: pro, compact: true)
                      else
                      Row(children: [
                        Expanded(
                          child: Text(minPrice != null ? formatPrice('from', minPrice) : tr('price_quote'),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w800, fontSize: 13)),
                        ),
                        if (!selecting)
                          SizedBox(
                            height: 34,
                            child: FilledButton(
                              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14), textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                              onPressed: () {
                                tapFeedback();
                                Navigator.push(context, MaterialPageRoute(builder: (_) => NewRequestScreen(pros: [pro], categoryId: categoryId)));
                              },
                              child: Text(tr('quote_short')),
                            ),
                          ),
                      ]),
                    ]),
                  ),
                  selecting
                      ? Checkbox(value: selected, onChanged: (_) => onToggle?.call())
                      : IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? AppColors.primary : AppColors.textSecondary),
                          onPressed: () async {
                            try {
                              await FavoritesController.i.toggle(id);
                            } catch (_) {
                              if (context.mounted) showMsg(context, tr('error_generic'), error: true);
                            }
                          },
                        ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

// C37 — Favoris
class FavoritesTab extends StatefulWidget {
  const FavoritesTab({super.key});
  @override
  State<FavoritesTab> createState() => _FavoritesTabState();
}

class _FavoritesTabState extends State<FavoritesTab> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    FavoritesController.i.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    FavoritesController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await FavoritesController.i.ensureLoaded();
      final ids = FavoritesController.i.ids.toList();
      final items = ids.isEmpty ? <DbRow>[] : await SearchRepo.search(SearchFilters(), ids: ids, limit: 50);
      if (mounted) setState(() { _items = items; _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return EmptyState(icon: Icons.favorite_border, message: tr('no_favorites'));
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => ProCard(pro: items[i]),
    );
  }
}
