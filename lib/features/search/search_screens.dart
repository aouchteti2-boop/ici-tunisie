import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../geo/location_controller.dart';
import '../../core/category_visual.dart';
import '../../core/contact.dart';
import '../plus/saves.dart' show SavedItemsList;
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/search_words.dart';
import '../../core/art.dart';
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
import 'favorites_controller.dart';
import 'pro_profile_screen.dart';
import 'search_repo.dart';
import '../plus/houmti_plus.dart' show FoundProductsSection, PlusRepo;
import '../../core/glass.dart';

// C13 — Recherche : mot-clé, suggestions de catégories, historique
class SearchScreen extends StatefulWidget {
  /// Texte déjà tapé (facultatif)
  final String initial;
  const SearchScreen({super.key, this.initial = ''});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

/// Recherche « intelligente » : le client tape comme il parle (français, arabe, derja)
/// et voit tout de suite les catégories et la liste des commerces et des pros.
class _SearchScreenState extends State<SearchScreen> {
  late final _ctrl = TextEditingController(text: widget.initial);
  final _focus = FocusNode();
  List<String> _history = [];
  List<DbRow> _cats = [];
  List<DbRow>? _results;
  // Résultats hors de la zone choisie (quand la zone n'a rien ou peu)
  List<DbRow> _far = const [];
  bool _loading = false;
  bool _failed = false;
  Timer? _debounce;
  int _seq = 0;
  // Filtres rapides
  bool _openOnly = false;
  bool _topRated = false;
  bool _delivery = false;
  bool _availableNow = false;
  // Houmti Find : produits trouvés dans les commerces proches
  List<DbRow> _products = const [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    List<DbRow> cats = [];
    try {
      cats = await CatalogRepo.categories();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _history = prefs.getStringList('search_history') ?? [];
      _cats = cats;
    });
    if (_ctrl.text.trim().isNotEmpty) _changed(_ctrl.text);
  }

  String get _q => _ctrl.text.trim();

  List<DbRow> get _matched => matchCategories(_q, _cats).take(4).toList();

  Future<void> _remember(String q) async {
    if (q.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final h = [q, ..._history.where((e) => e != q)].take(8).toList();
    await prefs.setStringList('search_history', h);
    if (mounted) setState(() => _history = h);
  }

  Future<void> _clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('search_history');
    if (mounted) setState(() => _history = []);
  }

  SearchFilters _filters({String q = '', String? categoryId}) {
    final f = SearchFilters.withLocation(q: q, categoryId: categoryId);
    if (_topRated) f.minRating = 4;
    if (_delivery) f.deliveryOnly = true;
    if (_openOnly) f.sort = 'open_now';
    if (_availableNow) f.availableNow = true;
    return f;
  }

  void _changed(String _) {
    setState(() {});
    _debounce?.cancel();
    if (_q.length < 2) {
      setState(() {
        _results = null;
        _far = const [];
        _products = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _run);
  }

  /// Cherche par mot (nom, produit, service) et par la catégorie reconnue, puis fusionne.
  Future<void> _run() async {
    final q = _q;
    if (q.length < 2) return;
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final best = _matched.isEmpty ? null : _matched.first;
      // Produits (Houmti Find) en parallèle, sans bloquer la recherche
      PlusRepo.findProducts(q).then((p) {
        if (mounted && seq == _seq) setState(() => _products = p);
      });
      final lists = await Future.wait([
        SearchRepo.search(_filters(q: q), limit: 12),
        if (best != null)
          SearchRepo.search(_filters(categoryId: best['id'] as String),
              limit: 12),
      ]);
      final seen = <String>{};
      final merged = <DbRow>[];
      for (final list in lists) {
        for (final r in list) {
          final id = r['user_id'] as String?;
          if (id == null || !seen.add(id)) continue;
          if (_openOnly && r['account_kind'] == 'commerce' && r['open_now'] != true) {
            continue;
          }
          merged.add(r);
        }
      }
      // Rien (ou presque) dans la zone : on cherche aussi dans toute la Tunisie, triés du plus proche au plus loin
      var far = <DbRow>[];
      if (merged.length < 3) {
        try {
          final c = await LocationController.i.center();
          final all = _filters(q: q)
            ..governorateId = null
            ..delegationId = null
            ..lat = c?.latitude
            ..lng = c?.longitude
            ..sort = c == null ? 'recommended' : 'distance';
          far = [for (final r in await SearchRepo.search(all, limit: 20)) if (seen.add(r['user_id'] as String? ?? '')) r];
        } catch (_) {}
      }
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = merged;
        _far = far;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _openAll() {
    if (_q.isEmpty) return;
    _remember(_q);
    final f = _filters(q: _q);
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => ResultsScreen(filters: f, title: _q)));
  }

  void _openCategory(DbRow c) {
    tapFeedback();
    _remember(_q.isEmpty ? nameOf(c) : _q);
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ResultsScreen(
                filters: _filters(categoryId: c['id'] as String),
                title: nameOf(c))));
  }

  void _openMap() => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ExploreScreen(
              filters: SearchFilters.withLocation(), title: tr('map'))));

  Widget _chip(String label, IconData icon, bool on, VoidCallback onTap) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: FilterChip(
          selected: on,
          showCheckmark: false,
          avatar: Icon(icon, size: 16, color: on ? Colors.white : AppColors.primary),
          label: Text(label),
          labelStyle: TextStyle(
              color: on ? Colors.white : AppColors.text,
              fontWeight: FontWeight.w700,
              fontSize: 13),
          selectedColor: AppColors.primary,
          backgroundColor: AppColors.card,
          side: BorderSide(color: on ? AppColors.primary : AppColors.border),
          shape: const StadiumBorder(),
          onSelected: (_) {
            tapFeedback();
            onTap();
            _run();
          },
        ),
      );

  Widget _title(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(children: [
          Expanded(
              child: Text(t,
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 17))),
          if (trailing != null) trailing,
        ]),
      );

  Widget _categoryGrid(List<DbRow> cats) => LayoutBuilder(builder: (_, box) {
        const columns = 4;
        const spacing = 10.0;
        final tile = (box.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(spacing: spacing, runSpacing: 12, children: [
          for (final c in cats)
            SizedBox(
              width: tile,
              child: Pressable(
                child: GestureDetector(
                  onTap: () => _openCategory(c),
                  child: Column(children: [
                    CategoryVisual(category: c, size: tile * 0.82, radius: 16),
                    const SizedBox(height: 5),
                    Text(nameOf(c),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            height: 1.15)),
                  ]),
                ),
              ),
            ),
        ]);
      });

  Widget _emptyBody() {
    final shops = _cats.where((c) => c['kind'] == 'commerce').take(8).toList();
    final services =
        _cats.where((c) => (c['kind'] ?? 'service') == 'service').take(8).toList();
    return ListView(padding: (const EdgeInsets.fromLTRB(16, 4, 16, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
      if (_history.isNotEmpty) ...[
        _title(tr('search_history'),
            trailing: TextButton(
                onPressed: _clearHistory, child: Text(tr('clear_history')))),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final h in _history)
            InputChip(
              avatar: const Icon(Icons.history_rounded, size: 16),
              label: Text(h),
              onPressed: () {
                _ctrl.text = h;
                _ctrl.selection = TextSelection.collapsed(offset: h.length);
                _changed(h);
              },
              // Effacer une seule recherche
              deleteIcon: const Icon(Icons.close_rounded, size: 16),
              onDeleted: () async {
                final prefs = await SharedPreferences.getInstance();
                final rest = _history.where((e) => e != h).toList();
                await prefs.setStringList('search_history', rest);
                if (mounted) setState(() => _history = rest);
              },
            ),
        ]),
      ],
      Pressable(
        scale: 0.98,
        child: Material(
          color: AppColors.soft,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: _openMap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                const ArtIcon(Icons.map_rounded, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('map_around_me'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(tr('map_around_me_sub'),
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.primary),
              ]),
            ),
          ),
        ),
      ).withTopPadding(_history.isEmpty ? 8 : 18),
      if (shops.isNotEmpty) ...[_title(tr('commerces_word')), _categoryGrid(shops)],
      if (services.isNotEmpty) ...[_title(tr('services_word')), _categoryGrid(services)],
    ]);
  }

  Widget _resultsBody() {
    final matched = _matched;
    final results = _results;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
      SizedBox(
        height: 46,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          _chip(tr('open_now'), Icons.schedule_rounded, _openOnly,
              () => setState(() => _openOnly = !_openOnly)),
          _chip(tr('top_rated'), Icons.star_rounded, _topRated,
              () => setState(() => _topRated = !_topRated)),
          _chip(tr('available_now_chip'), Icons.bolt_rounded, _availableNow,
              () => setState(() => _availableNow = !_availableNow)),
          _chip(tr('delivery_short'), Icons.delivery_dining_rounded, _delivery,
              () => setState(() => _delivery = !_delivery)),
        ]),
      ),
      FoundProductsSection(products: _products),
      if (matched.isNotEmpty) ...[
        _title(tr('categories')),
        Container(
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            for (var i = 0; i < matched.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 72),
              ListTile(
                leading: CategoryVisual(category: matched[i], size: 44, radius: 12),
                title: Text(nameOf(matched[i]),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(matched[i]['kind'] == 'commerce'
                    ? tr('commerces_word')
                    : tr('services_word')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openCategory(matched[i]),
              ),
            ]
          ]),
        ),
      ],
      _title(results == null ? tr('searching') : '${tr('results_near')} · ${results.length}'),
      if (_failed)
        Center(child: FilledButton(onPressed: _run, child: Text(tr('retry'))))
      else if (results == null || (_loading && results.isEmpty))
        const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()))
      else if (results.isEmpty && _far.isNotEmpty)
        const SizedBox.shrink()
      else if (results.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(children: [
            Icon(Icons.search_off_rounded, size: 48, color: AppColors.textSecondary),
            const SizedBox(height: 8),
            Text(tr('no_results_try'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: _openMap,
                icon: const ArtGlyph(Icons.map_rounded, size: 22),
                label: Text(tr('map_around_me'))),
          ]),
        )
      else ...[
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        for (final r in results)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ProCard(pro: r, categoryId: matched.isEmpty ? null : matched.first['id'] as String?),
          ),
        const SizedBox(height: 4),
        if (results.isNotEmpty)
        OutlinedButton.icon(
          onPressed: _openAll,
          icon: const Icon(Icons.list_rounded),
          label: Text(tr('see_all_results')),
        ),
      ],
      // Plus loin : trouvé ailleurs que dans la zone choisie
      if (_far.isNotEmpty) ...[
        _title('${tr('search_far')} · ${_far.length}'),
        for (final r in _far)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ProCard(pro: r, categoryId: matched.isEmpty ? null : matched.first['id'] as String?),
          ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GlassAppBar(
        titleSpacing: 0,
        title: Container(
          height: 46,
          margin: const EdgeInsetsDirectional.only(end: 12),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.primary, width: 1.5),
          ),
          child: Row(children: [
            Icon(Icons.search_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                autofocus: widget.initial.isEmpty,
                textInputAction: TextInputAction.search,
                onChanged: _changed,
                onSubmitted: (_) => _openAll(),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                    hintText: tr('search_hint_smart'),
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero),
              ),
            ),
            if (_ctrl.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _ctrl.clear();
                  _changed('');
                  _focus.requestFocus();
                },
                child: Icon(Icons.close_rounded, color: AppColors.textSecondary),
              ),
          ]),
        ),
      ),
      body: _q.length < 2 ? _emptyBody() : _resultsBody(),
    );
  }
}

extension _TopPadding on Widget {
  Widget withTopPadding(double top) =>
      Padding(padding: EdgeInsets.only(top: top), child: this);
}

// C14 — Résultats (liste, filtres, pagination)
class ResultsScreen extends StatefulWidget {
  final SearchFilters filters;
  final String? title;
  /// true : s'ouvre directement en mode « choisir des pros pour un devis » (Houmti One Request)
  final bool selecting;
  /// Texte de la demande (repris dans le devis)
  final String? requestText;
  const ResultsScreen({super.key, required this.filters, this.title, this.selecting = false, this.requestText});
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
  late bool _select = widget.selecting;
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
      appBar: GlassAppBar(
        title: Text(widget.title ?? (_f.q.isEmpty ? tr('professionals') : _f.q)),
        actions: [
          IconButton(
            tooltip: tr('map'),
            icon: const ArtGlyph(Icons.map_outlined, size: 26),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MapScreen(filters: _f))),
          ),
          IconButton(
            tooltip: tr('select_pros'),
            icon: Icon(_select ? Icons.close_rounded : Icons.checklist),
            onPressed: () => setState(() { _select = !_select; _picked.clear(); }),
          ),
          IconButton(
            tooltip: tr('filters'),
            onPressed: _openFilters,
            icon: Badge(isLabelVisible: n > 0, label: Text('$n'), child: const Icon(Icons.tune_rounded)),
          ),
        ],
      ),
      bottomNavigationBar: _select && _picked.isNotEmpty
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: AppButton(
                  label: '${tr('quote_to_n')} ${_picked.length}',
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NewRequestScreen(pros: _picked.values.toList(), categoryId: _f.categoryId, initialDescription: widget.requestText))),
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
                      padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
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
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('filter_available_now')),
              value: _f.availableNow,
              onChanged: (value) => setState(() => _f.availableNow = value),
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
            color: AppColors.card,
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
                          ? Container(color: AppColors.soft, child: Icon(Icons.person_rounded, size: 44, color: AppColors.primary))
                          : Image.network(publicPhotoUrl(photo), fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) => Container(color: AppColors.soft, child: Icon(Icons.person_rounded, size: 44, color: AppColors.primary))),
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
                        const Icon(Icons.verified_rounded, size: 16, color: Color(0xFF1565D8)),
                      ]),
                      // Mise en avant payée : toujours signalée clairement
                      if (pro['sponsored'] == true)
                        Container(
                          margin: const EdgeInsets.only(top: 3),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(6)),
                          child: Text(tr('sponsored'),
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
                        ),
                      if (mainCat != null || commerce) ...[
                        const SizedBox(height: 3),
                        Row(children: [
                          if (mainCat != null)
                            Flexible(
                              child: Text(nameOf(mainCat), maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                            ),
                          if (commerce) ...[const SizedBox(width: 6), OpenBadge(open: pro['open_now'] == true)],
                        ]),
                      ],
                      const SizedBox(height: 3),
                      Row(children: [
                        if (rated) ...[
                          const Icon(Icons.star_rounded, size: 18, color: AppColors.gold),
                          Text(' ${pro['rating_avg']} ', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          Text('(${pro['rating_count']})', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          const SizedBox(width: 8),
                        ],
                        if (pro['distance_km'] != null) ...[
                          Icon(Icons.near_me_rounded, size: 14, color: AppColors.textSecondary),
                          Text(' ${pro['is_exact'] == true ? '' : '≈ '}${pro['distance_km']} ${tr('km')}',
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
                        ],
                      ]),
                      const SizedBox(height: 2),
                      FutureBuilder<String>(
                        future: GeoRepo.placeLabel(pro['governorate_id'] as int?, pro['delegation_id'] as int?),
                        builder: (context, s) => Text(s.data ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      ),
                      const SizedBox(height: 6),
                      // Appeler / itinéraire : seulement sur la page de la boutique
                      if (commerce)
                        Row(children: [
                          Expanded(
                            child: Text(minPrice != null ? formatPrice('from', minPrice) : tr('see_products'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                          Text(tr('see_shop'),
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: AppColors.green)),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.green),
                        ])
                      else
                      Row(children: [
                        Expanded(
                          child: Text(minPrice != null ? formatPrice('from', minPrice) : tr('price_quote'),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w800, fontSize: 13)),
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
                          icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: fav ? AppColors.primary : AppColors.textSecondary),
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

  int _section = 0;

  Widget _pros() {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return EmptyState(icon: Icons.favorite_border, message: tr('no_favorites'));
    return ListView.separated(
      padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => ProCard(pro: items[i]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(tr('fav_seg_shops'))),
                ButtonSegment(value: 1, label: Text(tr('fav_seg_items'))),
              ],
              selected: {_section},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _section = v.first),
            ),
          ),
        ),
        Expanded(child: _section == 0 ? _pros() : const SavedItemsList()),
      ]);
}
