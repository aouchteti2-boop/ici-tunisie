import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../search/pro_profile_screen.dart';
import '../community/live_screen.dart' show LivePostScreen;

/// Favoris étendus : produits, promos et ventes flash (les boutiques / pros restent dans les favoris classiques).
class SavesRepo extends ChangeNotifier {
  SavesRepo._();
  static final SavesRepo i = SavesRepo._();

  final Set<String> _keys = {};
  bool _loaded = false;
  String? _owner;

  bool isSaved(String kind, String ref) => _keys.contains('$kind:$ref');

  Future<void> ensureLoaded() async {
    final uid = myUidOrNull;
    if (_loaded && uid == _owner) return;
    _owner = uid;
    _keys.clear();
    try {
      final rows = await supabase.from('client_saves').select('kind, ref_id');
      for (final r in rows as List) {
        _keys.add('${r['kind']}:${r['ref_id']}');
      }
      _loaded = true;
    } catch (_) {}
    notifyListeners();
  }

  Future<bool?> toggle(String kind, String ref) async {
    try {
      final on = await supabase.rpc('toggle_save', params: {'p_kind': kind, 'p_ref': ref}) == true;
      on ? _keys.add('$kind:$ref') : _keys.remove('$kind:$ref');
      notifyListeners();
      return on;
    } catch (_) {
      return null;
    }
  }
}

/// Petit cœur « enregistrer » (produit, promo, vente flash).
class SaveButton extends StatefulWidget {
  final String kind;
  final String refId;
  final double size;
  final bool onImage;
  const SaveButton({super.key, required this.kind, required this.refId, this.size = 22, this.onImage = false});
  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> {
  @override
  void initState() {
    super.initState();
    SavesRepo.i.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: SavesRepo.i,
        builder: (context, _) {
          final on = SavesRepo.i.isSaved(widget.kind, widget.refId);
          final icon = Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              size: widget.size, color: on ? AppColors.error : (widget.onImage ? Colors.white : AppColors.textSecondary));
          return InkResponse(
            radius: widget.size,
            onTap: () async {
              tapFeedback();
              final r = await SavesRepo.i.toggle(widget.kind, widget.refId);
              if (!context.mounted) return;
              if (r == null) {
                showMsg(context, tr('error_generic'), error: true);
              } else {
                showMsg(context, r ? tr('saved_fav') : tr('removed_fav'));
              }
            },
            child: widget.onImage
                ? Container(
                    padding: const EdgeInsets.all(6),
                    decoration: const BoxDecoration(color: Colors.black38, shape: BoxShape.circle),
                    child: icon,
                  )
                : Padding(padding: const EdgeInsets.all(4), child: icon),
          );
        },
      );
}

/// Liste « Produits & offres » de l'onglet Favoris.
class SavedItemsList extends StatefulWidget {
  const SavedItemsList({super.key});
  @override
  State<SavedItemsList> createState() => _SavedItemsListState();
}

class _SavedItemsListState extends State<SavedItemsList> {
  List<Map<String, dynamic>>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    SavesRepo.i.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    SavesRepo.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.rpc('my_saves') as List;
      if (mounted) {
        setState(() {
          _items = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _dt(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return EmptyState(icon: Icons.favorite_border, message: tr('no_saves'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final s = items[i];
          final kind = s['kind'] as String;
          final active = s['still_active'] == true;
          final img = s['image_path'] as String?;
          final flash = s['flash_price'] as num?;
          final price = s['price'] as num?;
          final badge = switch (kind) {
            'product' => '🛍️ ${tr('fav_product')}',
            'flash' => '⚡ ${tr('flash_word')}',
            'post' => '📣 ${tr('fav_post')}',
            _ => '🔥 ${tr('promo_word')}',
          };
          return Opacity(
            opacity: active ? 1 : 0.55,
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.push(
                    context,
                    LenaRoute(
                        builder: (_) => kind == 'post'
                            ? LivePostScreen(postId: s['ref_id'] as String)
                            : ProProfileScreen(proId: s['owner_id'] as String))),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 72,
                        height: 72,
                        child: img == null
                            ? ColoredBox(
                                color: AppColors.soft,
                                child: Center(child: Text(badge.characters.first, style: const TextStyle(fontSize: 28))))
                            : Image.network(publicPhotoUrl(img),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => ColoredBox(color: AppColors.soft)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(badge, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
                        Text('${s['title'] ?? ''}',
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                        Text('${s['business_name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          if (flash != null)
                            Text(_dt(flash), style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w900)),
                          if (price != null)
                            Text(_dt(price),
                                style: TextStyle(
                                    fontWeight: flash == null ? FontWeight.w900 : FontWeight.w500,
                                    color: flash == null ? AppColors.green : AppColors.textSecondary,
                                    decoration: flash == null ? null : TextDecoration.lineThrough)),
                          if (!active)
                            Text(kind == 'product' || kind == 'post' ? tr('fav_unavailable') : tr('fav_ended'),
                                style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w800, fontSize: 12)),
                          if (active && flash != null && kind == 'product')
                            Text('⚡ ${tr('fav_on_flash')}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                        ]),
                      ]),
                    ),
                    kind == 'post'
                        ? IconButton(
                            onPressed: () => SavesRepo.i.toggle('post', s['ref_id'] as String),
                            icon: Icon(Icons.bookmark_rounded, color: AppColors.accentDark))
                        : SaveButton(kind: kind, refId: s['ref_id'] as String),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
