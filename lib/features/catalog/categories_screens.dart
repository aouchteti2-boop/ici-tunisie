import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../core/category_visual.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../map/map_screen.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart';
import 'catalog_repo.dart';

// C11 — Catégories (avec recherche)
class CategoriesTab extends StatefulWidget {
  const CategoriesTab({super.key});
  @override
  State<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<CategoriesTab> {
  List<DbRow>? _all;
  bool _failed = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final c = await CatalogRepo.categories();
      if (mounted) setState(() => _all = c);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('error_generic')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _load, child: Text(tr('retry'))),
      ]));
    }
    final all = _all;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? all
        : all.where((c) => '${c['name_fr']} ${c['name_ar']}'.toLowerCase().contains(q)).toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(prefixIcon: const Icon(CupertinoIcons.search), hintText: tr('search_category')),
        ),
      ),
      Expanded(
        child: list.isEmpty
            ? EmptyState(icon: Icons.search_off, message: tr('no_results'))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) => CategoryCard(category: list[i]),
              ),
      ),
    ]);
  }
}

class CategoryCard extends StatelessWidget {
  final DbRow category;
  const CategoryCard({super.key, required this.category});
  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          leading: CategoryVisual(category: category, size: 60, radius: 12),
          title: Text(nameOf(category), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          trailing: const Icon(CupertinoIcons.chevron_forward),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ExploreScreen(filters: SearchFilters.withLocation(categoryId: category['id'] as String), title: nameOf(category)))),
        ),
      );
}

// C12 — Détail d'une catégorie (sous-catégories ; les professionnels arrivent avec M04)
class CategoryDetailScreen extends StatefulWidget {
  final DbRow category;
  const CategoryDetailScreen({super.key, required this.category});
  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  List<DbRow>? _subs;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await CatalogRepo.subcategories(widget.category['id'] as String);
      if (mounted) setState(() => _subs = s);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    final desc = nameOf(c, base: 'description');
    return Scaffold(
      appBar: AppBar(title: Text(nameOf(c))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (categoryPhotoUrl(c) != null) ...[
          LayoutBuilder(builder: (_, box) => CategoryVisual(category: c, size: box.maxWidth, radius: 18)),
          const SizedBox(height: 14),
          Text(nameOf(c), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.dark)),
        ] else
          Row(children: [
            CategoryVisual(category: c, size: 64, radius: 16),
            const SizedBox(width: 14),
            Expanded(child: Text(nameOf(c), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AppColors.dark))),
          ]),
        if (desc.isNotEmpty) ...[const SizedBox(height: 12), Text(desc)],
        const SizedBox(height: 20),
        Text(tr('subcategories'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_failed) Text(tr('error_generic'), style: const TextStyle(color: AppColors.error))
        else if (_subs == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in _subs!)
            ActionChip(
              label: Text(nameOf(s)),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ResultsScreen(filters: SearchFilters.withLocation(categoryId: c['id'] as String, subcategoryId: s['id'] as String)))),
            ),
        ]),
        const SizedBox(height: 24),
        AppButton(
          label: tr('see_pros'),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ResultsScreen(filters: SearchFilters.withLocation(categoryId: c['id'] as String)))),
        ),
      ]),
    );
  }
}
