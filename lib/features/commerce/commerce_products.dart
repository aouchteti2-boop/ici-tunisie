import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../../core/acting_shop.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'commerce_orders.dart';
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart';
import '../../core/cart.dart';
import 'cart_screen.dart' show AddToCartControl;
import '../plus/saves.dart' show SaveButton;
import 'deals.dart' show StockAlertButton, openCompareSheet;
import '../plus/quartier_plus.dart' show PriceAlertButton, applyHappyHour, happyHourPercent;
import '../../core/art.dart';
import '../../core/glass.dart';
import 'quick_products.dart';

class CommerceProductsScreen extends StatefulWidget {
  const CommerceProductsScreen({super.key});
  @override
  State<CommerceProductsScreen> createState() => _CommerceProductsScreenState();
}

class _CommerceProductsScreenState extends State<CommerceProductsScreen> {
  List<DbRow>? _products;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // Seulement MES produits (sans ce filtre, on voyait aussi le catalogue public des autres boutiques)
      final rows = await supabase
          .from('commerce_products')
          .select()
          .eq('commerce_id', myUid)
          .isFilter('deleted_at', null)
          .order('title');
      if (mounted) {
        setState(() {
          _products = List<DbRow>.from(rows);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _products = null;
        });
      }
    }
  }

  /// Ajout rapide : plusieurs produits d'un coup (photos en lot, liste collée, lignes)
  Future<void> _quickAdd() async {
    final n = await Navigator.push<int>(context, LenaRoute(builder: (_) => const QuickAddProductsScreen()));
    if (n != null && n > 0) await _load();
  }

  /// Copie d'un produit (autre taille, autre parfum…) puis ouverture de la fiche pour changer ce qui diffère
  Future<void> _duplicate(DbRow p) async {
    setState(() => _busy = true);
    try {
      final copy = await supabase.from('commerce_products').insert({
        'commerce_id': myUid,
        'title': '${p['title']} (${tr('qa_copy')})'.characters.take(120).toString(),
        'description': p['description'],
        'price': p['price'],
        'stock': p['stock'],
        'image_path': p['image_path'],
        'is_basket': p['is_basket'] ?? false,
        'basket_contents': p['basket_contents'],
        'tags': p['tags'] ?? const [],
        'section': p['section'],
      }).select().single();
      await _load();
      if (mounted) {
        setState(() => _busy = false);
        await _edit(Map<String, dynamic>.from(copy));
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([DbRow? product]) async {
    final title =
        TextEditingController(text: (product?['title'] as String?) ?? '');
    final description =
        TextEditingController(text: (product?['description'] as String?) ?? '');
    final price = TextEditingController(
        text: (product?['price'] as num?)?.toString() ?? '');
    // Stock : par défaut « illimité » (9999) ; on ne compte que si le commerçant le demande
    final oldStock = (product?['stock'] as num?)?.toInt();
    var manageStock = oldStock != null && oldStock < 9999;
    final stock = TextEditingController(text: manageStock ? '$oldStock' : '10');
    final originalImage = product?['image_path'] as String?;
    var imagePath = originalImage;
    var isBasket = product?['is_basket'] == true;
    final basketContents = TextEditingController(text: (product?['basket_contents'] as String?) ?? '');
    final tags = <String>{...((product?['tags'] as List?) ?? const []).map((e) => '$e')};
    var imageBusy = false;
    // Rayon (Boissons, Gâteaux…) : les rayons déjà utilisés dans ma boutique en un geste
    final section = TextEditingController(text: (product?['section'] as String?) ?? '');
    final sections = <String>{
      for (final p in _products ?? const <DbRow>[])
        if (((p['section'] as String?) ?? '').trim().isNotEmpty) (p['section'] as String).trim()
    }.toList()
      ..sort();
    // Nouveau produit : la photo d'abord (puis juste le nom et le prix)
    if (product == null) {
      final first = await pickAndUploadProPhoto(context, 'products');
      if (!mounted) {
        if (first != null) await removeProPhotoQuietly(first);
        return;
      }
      if (first != null) imagePath = first;
    }
    final formKey = GlobalKey<FormState>();
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
                child: Form(
                  key: formKey,
                  child: ListView(shrinkWrap: true, children: [
                    Text(product == null ? tr('product_add') : tr('product_edit'),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(tr('pf_simple_hint'), style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(height: 14),
                    // 1) La photo : une grande case
                    GestureDetector(
                      onTap: imageBusy
                          ? null
                          : () async {
                              setDialogState(() => imageBusy = true);
                              final path = await pickAndUploadProPhoto(ctx, 'products');
                              if (path != null && ctx.mounted) {
                                if (imagePath != originalImage && imagePath != null) {
                                  await removeProPhotoQuietly(imagePath);
                                }
                                setDialogState(() => imagePath = path);
                              }
                              if (ctx.mounted) setDialogState(() => imageBusy = false);
                            },
                      child: Container(
                        height: 150,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1565D8).withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: const Color(0xFF1565D8).withValues(alpha: 0.35), width: 1.5),
                          image: imagePath == null
                              ? null
                              : DecorationImage(image: NetworkImage(publicPhotoUrl(imagePath!)), fit: BoxFit.cover),
                        ),
                        alignment: Alignment.center,
                        child: imageBusy
                            ? const CircularProgressIndicator()
                            : imagePath != null
                                ? Align(
                                    alignment: AlignmentDirectional.bottomEnd,
                                    child: Container(
                                      margin: const EdgeInsets.all(8),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(12)),
                                      child: Text(tr('change'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                                    ),
                                  )
                                : Column(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.add_a_photo_rounded, color: Color(0xFF1565D8), size: 34),
                                    const SizedBox(height: 6),
                                    Text(tr('product_photo'),
                                        style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF1565D8))),
                                  ]),
                      ),
                    ),
                    const SizedBox(height: 14),
                    // 2) Nom et prix
                    TextFormField(
                      controller: title,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: tr('product_name'), counterText: ''),
                      validator: (value) => (value == null || value.trim().isEmpty) ? tr('required') : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: price,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      decoration: InputDecoration(labelText: tr('product_price'), suffixText: tr('tnd')),
                      validator: (value) {
                        final normalized = (value ?? '').trim().replaceAll(',', '.');
                        final parsed = double.tryParse(normalized);
                        return parsed == null || parsed < 0 || !RegExp(r'^\d+(\.\d{1,3})?$').hasMatch(normalized)
                            ? tr('invalid_price')
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    // Rayon : puces des rayons existants + saisie libre
                    TextFormField(
                      controller: section,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: tr('pf_section'), hintText: tr('pf_section_hint'), counterText: ''),
                    ),
                    if (sections.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final s in sections)
                            ChoiceChip(
                              label: Text(s),
                              selected: section.text.trim() == s,
                              onSelected: (_) => setDialogState(() => section.text = s),
                            ),
                        ]),
                      ),
                    // 3) Le reste, rangé
                    Theme(
                      data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(tr('pf_more'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        children: [
                          TextFormField(
                            controller: description,
                            maxLength: 1000,
                            decoration: InputDecoration(labelText: tr('product_description')),
                            minLines: 1,
                            maxLines: 3,
                          ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: manageStock,
                            onChanged: (v) => setDialogState(() => manageStock = v),
                            title: Text(tr('pf_manage_stock'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(tr('pf_manage_stock_sub'), style: const TextStyle(fontSize: 12)),
                          ),
                          if (manageStock)
                            TextFormField(
                              controller: stock,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(labelText: tr('product_stock')),
                              validator: (value) {
                                if (!manageStock) return null;
                                final parsed = int.tryParse(value ?? '');
                                return parsed == null || parsed < 0 || parsed > 1000000 ? tr('invalid_stock') : null;
                              },
                            ),
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: isBasket,
                            onChanged: (v) => setDialogState(() => isBasket = v),
                            title: Text(tr('bk_is_basket'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(tr('bk_is_basket_sub'), style: const TextStyle(fontSize: 12)),
                          ),
                          if (isBasket)
                            TextFormField(
                              controller: basketContents,
                              maxLength: 600,
                              maxLines: 3,
                              decoration: InputDecoration(labelText: tr('bk_contents'), hintText: tr('bk_contents_hint')),
                            ),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Wrap(spacing: 6, children: [
                              for (final t in const ['ramadan', 'aid'])
                                FilterChip(
                                  label: Text(tr('tag_$t')),
                                  selected: tags.contains(t),
                                  onSelected: (v) => setDialogState(() => v ? tags.add(t) : tags.remove(t)),
                                ),
                            ]),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 54,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1565D8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                        ),
                        onPressed: () {
                          if (!formKey.currentState!.validate()) return;
                          Navigator.pop(ctx, {
                            'title': title.text.trim(),
                            'description': description.text.trim().isEmpty ? null : description.text.trim(),
                            'price': double.parse(price.text.replaceAll(',', '.')),
                            'stock': manageStock ? int.parse(stock.text) : 9999,
                            'image_path': imagePath,
                            'is_basket': isBasket,
                            'basket_contents':
                                isBasket && basketContents.text.trim().isNotEmpty ? basketContents.text.trim() : null,
                            'tags': tags.toList(),
                            'section': section.text.trim().isEmpty ? null : section.text.trim(),
                          });
                        },
                        child: Text(tr('save')),
                      ),
                    ),
                  ]),
                ),
              )),
    );
    title.dispose();
    description.dispose();
    price.dispose();
    stock.dispose();
    section.dispose();
    if (result == null) {
      if (imagePath != originalImage && imagePath != null) {
        await removeProPhotoQuietly(imagePath);
      }
      return;
    }
    setState(() => _busy = true);
    try {
      if (product == null) {
        await supabase.from('commerce_products').insert({
          ...result,
          'commerce_id': myUid,
        });
      } else {
        await supabase.from('commerce_products').update({
          ...result,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', product['id']);
      }
      // Photo partagée avec un produit dupliqué : on ne la supprime pas
      final shared = (_products ?? const <DbRow>[])
          .any((x) => x['id'] != product?['id'] && x['image_path'] == originalImage);
      if (originalImage != null && originalImage != imagePath && !shared) {
        await removeProPhotoQuietly(originalImage);
      }
      await _load();
    } catch (e) {
      if (imagePath != originalImage && imagePath != null) {
        await removeProPhotoQuietly(imagePath);
      }
      if (mounted) {
        showMsg(context, proErrMsg(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setAvailability(DbRow product, String state) async {
    final old = product['availability'];
    setState(() => product['availability'] = state);
    try {
      await supabase.rpc('set_product_availability',
          params: {'p_product': product['id'], 'p_state': state});
    } catch (e) {
      if (mounted) {
        setState(() => product['availability'] = old);
        showMsg(context, tr('error_generic'), error: true);
      }
    }
  }

  bool _isDaily(DbRow p) {
    final d = DateTime.tryParse('${p['daily_until']}');
    if (d == null) return false;
    final now = DateTime.now();
    return !d.isBefore(DateTime(now.year, now.month, now.day));
  }

  Future<void> _toggleDaily(DbRow product) async {
    final on = !_isDaily(product);
    try {
      await supabase.rpc('set_product_of_day', params: {'p_product': product['id'], 'p_on': on});
      if (!mounted) return;
      final now = DateTime.now();
      setState(() => product['daily_until'] =
          on ? '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}' : null);
      showMsg(context, tr(on ? 'pod_on' : 'pod_off'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _delete(DbRow product) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('product_delete')),
        content: Text('« ${product['title']} » — ${tr('product_delete_hint')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('delete_commerce_product', params: {'p_product': product['id']});
      await _load();
      if (mounted) showMsg(context, tr('product_deleted'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  // Réactiver un ancien produit mis de côté (avant la suppression simple)
  Future<void> _reactivate(DbRow product) async {
    try {
      await supabase.from('commerce_products').update({'is_active': true}).eq('id', product['id']);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _products;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('products_title')), actions: [
        TextButton.icon(
          onPressed: _busy ? null : _quickAdd,
          icon: const Icon(Icons.playlist_add_rounded),
          label: Text(tr('qa_title')),
        ),
      ]),
      floatingActionButton: Row(mainAxisSize: MainAxisSize.min, children: [
        FloatingActionButton.extended(
          heroTag: 'qa',
          onPressed: _busy ? null : _quickAdd,
          icon: const Icon(Icons.playlist_add_rounded),
          label: Text(tr('qa_short')),
        ),
        const SizedBox(width: 10),
        FloatingActionButton.extended(
          heroTag: 'one',
          onPressed: _busy ? null : () => _edit(),
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('product_add')),
        ),
      ]),
      body: _failed
          ? Center(
              child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : products == null
              ? const Center(child: CircularProgressIndicator())
              : products.isEmpty
                  ? Center(
                      child: Text(tr('no_products'),
                          style:
                              TextStyle(color: AppColors.textSecondary)))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
                      itemCount: products.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final item = products[i];
                        final image = item['image_path'] as String?;
                        final active = item['is_active'] == true;
                        return Card(
                          child: Column(children: [ListTile(
                            leading: image == null
                                ? const CircleAvatar(
                                    child: Icon(Icons.inventory_2_outlined))
                                : CircleAvatar(
                                    backgroundImage:
                                        NetworkImage(publicPhotoUrl(image))),
                            title: Text(item['title'] as String,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${_isDaily(item) ? '☀️ ${tr('pod_badge')} · ' : ''}${_money(item['price'] as num)} ${((item['stock'] as num?) ?? 0) >= 9999 ? '' : ' · ${tr('product_stock')}: ${item['stock']}'}${active ? '' : ' · ${tr('product_archived')}'}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'edit') _edit(item);
                                if (action == 'duplicate') _duplicate(item);
                                if (action == 'delete') _delete(item);
                                if (action == 'reactivate') _reactivate(item);
                                if (action == 'daily') _toggleDaily(item);
                              },
                              itemBuilder: (_) => [
                                if (active)
                                  PopupMenuItem(
                                      value: 'daily',
                                      child: Text(_isDaily(item) ? tr('pod_remove') : tr('pod_set'))),
                                PopupMenuItem(
                                    value: 'edit',
                                    child: Text(tr('product_edit'))),
                                PopupMenuItem(
                                    value: 'duplicate',
                                    child: Text(tr('qa_duplicate'))),
                                if (!active)
                                  PopupMenuItem(
                                      value: 'reactivate',
                                      child: Text(tr('product_reactivate'))),
                                PopupMenuItem(
                                    value: 'delete',
                                    child: Text(tr('product_delete'),
                                        style: TextStyle(color: AppColors.error))),
                              ],
                            ),
                          ),
                          // Houmti Tawa : l'état du produit en un geste
                          if (active)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                              child: Row(children: [
                                for (final s in const ['available', 'limited', 'unknown', 'out'])
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 3),
                                      child: _AvailabilityButton(
                                        state: s,
                                        selected: (item['availability'] ?? 'available') == s,
                                        onTap: () => _setAvailability(item, s),
                                      ),
                                    ),
                                  ),
                              ]),
                            ),
                          ]),
                        );
                      },
                    ),
    );
  }
}

class CommercePublicProducts extends StatefulWidget {
  final String commerceId;
  final String commerceName;

  /// Défilement de la page boutique : la barre des rayons reste en haut quand on descend
  final ScrollController? scroll;
  const CommercePublicProducts({super.key, required this.commerceId, this.commerceName = '', this.scroll});

  /// Barre des rayons « collée » en haut de la page (affichée par la page boutique)
  static final pinnedBar = ValueNotifier<Widget?>(null);

  @override
  State<CommercePublicProducts> createState() => _CommercePublicProductsState();
}

class _CommercePublicProductsState extends State<CommercePublicProducts> {
  late final Future<List<Map<String, dynamic>>> _products = _loadProducts();
  final _barKey = GlobalKey();
  final _endKey = GlobalKey();
  final Map<String, GlobalKey> _sectionKeys = {};
  List<String> _sections = [];
  String? _activeSection;

  @override
  void initState() {
    super.initState();
    widget.scroll?.addListener(_onScroll);
  }

  @override
  void dispose() {
    widget.scroll?.removeListener(_onScroll);
    CommercePublicProducts.pinnedBar.value = null;
    super.dispose();
  }

  double? _topOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  void _onScroll() {
    if (_sections.length < 2) return;
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    final bar = _topOf(_barKey), end = _topOf(_endKey);
    final pin = bar != null && bar < top && (end == null || end > top + 60);
    // Rayon visible en ce moment
    String? active;
    for (final s in _sections) {
      final y = _topOf(_sectionKeys[s]!);
      if (y != null && y < top + 70) active = s;
    }
    if (active != _activeSection) setState(() => _activeSection = active);
    final want = pin ? _bar(pinned: true) : null;
    if ((want == null) != (CommercePublicProducts.pinnedBar.value == null) || pin) {
      CommercePublicProducts.pinnedBar.value = want;
    }
  }

  void _jump(String s) {
    final c = _sectionKeys[s]?.currentContext;
    if (c == null) return;
    setState(() => _activeSection = s);
    Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic, alignment: 0.02);
  }

  Widget _bar({bool pinned = false}) => Container(
        key: pinned ? null : _barKey,
        height: 50,
        color: pinned ? AppColors.card : null,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.symmetric(horizontal: pinned ? 16 : 0), children: [
          for (final s in _sections)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(s == '' ? tr('sec_other') : s, style: const TextStyle(fontWeight: FontWeight.w800)),
                selected: _activeSection == s,
                selectedColor: const Color(0xFF1565D8),
                labelStyle: TextStyle(color: _activeSection == s ? Colors.white : null),
                showCheckmark: false,
                onSelected: (_) => _jump(s),
              ),
            ),
        ]),
      );
  late final Future<dynamic> _reviewSummary = supabase.rpc(
      'commerce_review_summary',
      params: {'p_commerce': widget.commerceId});

  Future<List<Map<String, dynamic>>> _loadProducts() async {
    final rows = await supabase
        .from('commerce_products')
        .select('id, title, description, price, stock, image_path, availability, section')
        .eq('commerce_id', widget.commerceId)
        .eq('is_active', true)
        .order('title');
    final products = List<Map<String, dynamic>>.from(rows)
      ..removeWhere((p) => (p['stock'] as num) <= 0);
    if (products.isEmpty) return products;
    // Ventes flash en cours : prix barré + prix flash
    try {
      final flash = await supabase
          .from('flash_offers')
          .select('product_id, flash_price, ends_at')
          .eq('owner_id', widget.commerceId)
          .gt('ends_at', DateTime.now().toUtc().toIso8601String())
          .not('product_id', 'is', null);
      for (final f in List<Map<String, dynamic>>.from(flash)) {
        for (final p in products) {
          if (p['id'] == f['product_id'] && f['flash_price'] != null) {
            p['normal_price'] = p['price'];
            p['price'] = f['flash_price'];
            p['flash_ends_at'] = f['ends_at'];
          }
        }
      }
    } catch (_) {}
    // Happy hour en cours : remise automatique
    applyHappyHour(products, await happyHourPercent(widget.commerceId));
    // Les produits en vente flash d'abord
    products.sort((a, b) => (b['normal_price'] != null ? 1 : 0) - (a['normal_price'] != null ? 1 : 0));
    return products;
  }

  CartItem _item(Map<String, dynamic> p) => CartItem(
        commerceId: widget.commerceId,
        commerceName: widget.commerceName,
        productId: p['id'] as String,
        title: p['title'] as String,
        price: p['price'] as num,
        normalPrice: p['normal_price'] as num?,
        image: p['image_path'] as String?,
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _products,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Text(tr('catalog_unavailable'),
                    style: TextStyle(color: AppColors.textSecondary)));
          }
          final products = snapshot.data ?? const [];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 8),
              child: Row(children: [
                Expanded(
                  child: Text(tr('store_products'),
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w900, color: AppColors.dark)),
                ),
                FutureBuilder<dynamic>(
                    future: _reviewSummary,
                    builder: (context, summary) {
                      final data = summary.data;
                      final count = data is Map ? (data['shop_count'] as num? ?? 0) : 0;
                      if (count == 0) return const SizedBox.shrink();
                      return Row(children: [
                        const Icon(Icons.star_rounded, color: AppColors.gold, size: 18),
                        Text(' ${data['shop_rating']} ($count)',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]);
                    }),
              ]),
            ),
            if (products.isEmpty)
              Text(tr('no_products_public'), style: TextStyle(color: AppColors.textSecondary))
            else ...(() {
              // Rayons : dans l'ordre d'apparition, « Autres » à la fin
              final groups = <String, List<Map<String, dynamic>>>{};
              for (final p in products) {
                final s = ((p['section'] as String?) ?? '').trim();
                (groups[s] ??= []).add(p);
              }
              final order = groups.keys.where((k) => k.isNotEmpty).toList()..sort();
              if (groups.containsKey('')) order.add('');
              _sections = order;
              for (final s in order) {
                _sectionKeys.putIfAbsent(s, () => GlobalKey());
              }
              if (order.length < 2) {
                return [for (final p in products) _PublicProductTile(product: p, item: _item(p))];
              }
              return [
                _bar(),
                for (final s in order) ...[
                  Padding(
                    key: _sectionKeys[s],
                    padding: const EdgeInsets.only(top: 14, bottom: 6),
                    child: Text(s == '' ? tr('sec_other') : s,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5, color: AppColors.dark)),
                  ),
                  for (final p in groups[s]!) _PublicProductTile(product: p, item: _item(p)),
                ],
              ];
            })(),
            SizedBox(key: _endKey, height: 8),
          ]);
        },
      );
}

class _PublicProductTile extends StatelessWidget {
  final Map<String, dynamic> product;
  final CartItem item;
  const _PublicProductTile({required this.product, required this.item});

  @override
  Widget build(BuildContext context) {
    final image = product['image_path'] as String?;
    final normal = product['normal_price'] as num?;
    final state = (product['availability'] as String?) ?? 'available';
    final desc = (product['description'] as String?) ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: normal != null ? AppColors.accent : AppColors.border, width: normal != null ? 1.6 : 1),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 84,
            height: 84,
            child: image == null
                ? ColoredBox(
                    color: AppColors.soft,
                    child: Icon(Icons.inventory_2_outlined, color: AppColors.textSecondary))
                : Image.network(publicPhotoUrl(image),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => ColoredBox(
                        color: AppColors.soft,
                        child: Icon(Icons.inventory_2_outlined, color: AppColors.textSecondary))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (normal != null)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8)),
                  child: Text(product['happy'] == true ? '🔥 ${tr('hh_short')}' : '⚡ ${tr('flash_word')}',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: AppColors.onAccent)),
                ),
              Expanded(
                child: Text(product['title'] as String,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              SaveButton(kind: 'product', refId: product['id'] as String, size: 20),
            ]),
            if (desc.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ),
            const SizedBox(height: 6),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
              Text(_money(product['price'] as num),
                  style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w900, fontSize: 15)),
              if (normal != null)
                Text(_money(normal),
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 12, decoration: TextDecoration.lineThrough)),
              if (state != 'available')
                Text(tr('avail_$state'),
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: availabilityColor(state))),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              TextButton.icon(
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), visualDensity: VisualDensity.compact),
                onPressed: () => openCompareSheet(context, product['id'] as String, product['title'] as String,
                    product['price'] as num),
                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                label: Text(tr('compare_btn'), style: const TextStyle(fontSize: 12.5)),
              ),
              PriceAlertButton(productId: product['id'] as String, price: (normal ?? product['price']) as num),
              const Spacer(),
              state == 'out' || (product['stock'] as num) <= 0
                  ? StockAlertButton(productId: product['id'] as String)
                  : AddToCartControl(item: item, stock: (product['stock'] as num).toInt()),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class CommerceInvoiceScreen extends StatefulWidget {
  const CommerceInvoiceScreen({super.key});
  @override
  State<CommerceInvoiceScreen> createState() => _CommerceInvoiceScreenState();
}

class _CommerceInvoiceScreenState extends State<CommerceInvoiceScreen> {
  final _customer = TextEditingController();
  final _phone = TextEditingController();
  List<DbRow> _products = [];
  List<DbRow> _invoices = [];
  final Map<String, int> _quantities = {};
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _customer.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        supabase
            .from('commerce_products')
            .select()
            .eq('commerce_id', myUid)
            .eq('is_active', true)
            .order('title'),
        supabase
            .from('commerce_invoices')
            .select()
            .order('created_at', ascending: false)
            .limit(50),
      ]);
      final products = List<DbRow>.from(results[0]);
      if (products.isNotEmpty) {
        final variants = await supabase
            .from('commerce_product_variants')
            .select('id, product_id, name, price, stock')
            .inFilter(
                'product_id', products.map((p) => p['id'] as String).toList())
            .eq('is_active', true)
            .order('name');
        for (final product in products) {
          product['variants'] = List<DbRow>.from(variants)
              .where((v) => v['product_id'] == product['id'])
              .toList();
        }
      } else {
        for (final product in products) {
          product['variants'] = <DbRow>[];
        }
      }
      if (!mounted) return;
      setState(() {
        _products = products;
        _invoices = List<DbRow>.from(results[1]);
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  num get _total => _products.fold<num>(0, (sum, product) {
        final variants = List<DbRow>.from(product['variants'] as List);
        if (variants.isEmpty) {
          return sum +
              (product['price'] as num) *
                  (_quantities[product['id'] as String] ?? 0);
        }
        return sum +
            variants.fold<num>(
                0,
                (variantSum, variant) =>
                    variantSum +
                    (variant['price'] as num) *
                        (_quantities[variant['id'] as String] ?? 0));
      });

  List<Map<String, dynamic>> get _invoiceItems => [
        for (final product in _products)
          if ((product['variants'] as List).isEmpty &&
              (_quantities[product['id'] as String] ?? 0) > 0)
            {
              'product_id': product['id'],
              'quantity': _quantities[product['id'] as String],
            }
          else
            for (final variant in List<DbRow>.from(product['variants'] as List))
              if ((_quantities[variant['id'] as String] ?? 0) > 0)
                {
                  'product_id': product['id'],
                  'variant_id': variant['id'],
                  'quantity': _quantities[variant['id'] as String],
                },
      ];

  Future<void> _createInvoice() async {
    if (_customer.text.trim().isEmpty) {
      showMsg(context, tr('invoice_customer_required'), error: true);
      return;
    }
    final items = _invoiceItems;
    if (items.isEmpty) {
      showMsg(context, tr('invoice_empty_cart'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await supabase.rpc('create_commerce_invoice', params: {
        'p_customer_name': _customer.text.trim(),
        'p_customer_phone':
            _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'p_items': items,
      });
      dynamic invoice;
      try {
        invoice = await supabase
            .from('commerce_invoices')
            .select()
            .eq('id', id)
            .single();
      } catch (_) {
        await _load();
        if (mounted) {
          showMsg(context, tr('invoice_saved_refresh'), error: true);
        }
        return;
      }
      await _load();
      if (!mounted) return;
      setState(() => _quantities.clear());
      await Navigator.push(
          context,
          LenaRoute(
              builder: (_) => InvoiceDocumentScreen(
                  invoice: Map<String, dynamic>.from(invoice))));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
          appBar: GlassAppBar(title: Text(tr('sales_invoices'))),
          body: const Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('sales_invoices'))),
      body: _failed
          ? Center(
              child: FilledButton(
                  onPressed: () {
                    setState(() => _loading = true);
                    _load();
                  },
                  child: Text(tr('retry'))))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Text(tr('invoice_new'),
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(
                    controller: _customer,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: tr('client_name'))),
                const SizedBox(height: 8),
                TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: tr('client_phone'))),
                const SizedBox(height: 16),
                if (_products.isEmpty)
                  Text(tr('no_products'),
                      style: TextStyle(color: AppColors.textSecondary))
                else
                  for (final product in _products)
                    _InvoiceProductRow(
                      product: product,
                      quantities: _quantities,
                      onChanged: (id, value) =>
                          setState(() => _quantities[id] = value),
                    ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: Text('${tr('invoice_total')} :',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 17))),
                  Text(_money(_total),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: AppColors.green)),
                ]),
                const SizedBox(height: 12),
                AppButton(
                    label: tr('invoice_create'),
                    icon: Icons.receipt_long_outlined,
                    loading: _saving,
                    onPressed: _createInvoice),
                const SizedBox(height: 28),
                Text(tr('invoice_history'),
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (_invoices.isEmpty)
                  Text(tr('invoice_none'),
                      style: TextStyle(color: AppColors.textSecondary))
                else
                  for (final invoice in _invoices)
                    Card(
                      child: ListTile(
                        leading: const ArtIcon(Icons.receipt_long_outlined),
                        title: Text(
                            '${invoice['number']} · ${invoice['customer_name']}'),
                        subtitle: Text(
                            '${(invoice['created_at'] as String).substring(0, 10)} · ${_money(invoice['total'] as num)}'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.push(
                            context,
                            LenaRoute(
                                builder: (_) =>
                                    InvoiceDocumentScreen(invoice: invoice))),
                      ),
                    ),
              ],
            ),
    );
  }
}

class _InvoiceProductRow extends StatelessWidget {
  final DbRow product;
  final Map<String, int> quantities;
  final void Function(String, int) onChanged;
  const _InvoiceProductRow(
      {required this.product,
      required this.quantities,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final variants = List<DbRow>.from(product['variants'] as List);
    final options = variants.isEmpty
        ? [
            {
              'id': product['id'],
              'name': null,
              'price': product['price'],
              'stock': product['stock']
            }
          ]
        : variants;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product['title'] as String,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final option in options)
            Row(children: [
              Expanded(
                  child: Text(
                      '${option['name'] == null ? '' : '${option['name']} · '}${_money(option['price'] as num)} · ${tr('product_stock')}: ${option['stock']}',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 13))),
              IconButton(
                  onPressed: (quantities[option['id'] as String] ?? 0) > 0
                      ? () => onChanged(option['id'] as String,
                          (quantities[option['id'] as String] ?? 0) - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  tooltip: tr('decrease')),
              Text('${quantities[option['id'] as String] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(
                  onPressed: (quantities[option['id'] as String] ?? 0) <
                          (option['stock'] as num).toInt()
                      ? () => onChanged(option['id'] as String,
                          (quantities[option['id'] as String] ?? 0) + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  tooltip: tr('increase')),
            ]),
        ]),
      ),
    );
  }
}

class InvoiceDocumentScreen extends StatelessWidget {
  final Map<String, dynamic> invoice;
  const InvoiceDocumentScreen({super.key, required this.invoice});

  List<Map<String, dynamic>> get _items => (invoice['items'] as List)
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();

  Future<Uint8List> _pdfBytes() async {
    final items = _items;
    final font = await PdfGoogleFonts.notoSansArabicRegular();
    final boldFont = await PdfGoogleFonts.notoSansArabicBold();
    final doc = pw.Document();
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: font, bold: boldFont),
      build: (_) => pw.Directionality(
        textDirection: L10n.i.locale.languageCode == 'ar'
            ? pw.TextDirection.rtl
            : pw.TextDirection.ltr,
        child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(tr('invoice_title'),
                  style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#141414'))),
              pw.SizedBox(height: 18),
              pw.Text('${tr('seller_name')}: ${invoice['seller_name']}'),
              pw.Text('${tr('invoice_number')}: ${invoice['number']}'),
              pw.Text(
                  '${tr('invoice_date')}: ${(invoice['created_at'] as String).substring(0, 10)}'),
              pw.SizedBox(height: 12),
              pw.Text('${tr('client_name')}: ${invoice['customer_name']}'),
              if (((invoice['customer_phone'] as String?) ?? '').isNotEmpty)
                pw.Text('${tr('client_phone')}: ${invoice['customer_phone']}'),
              pw.SizedBox(height: 20),
              pw.TableHelper.fromTextArray(
                headers: [
                  tr('product_name'),
                  tr('invoice_quantity'),
                  tr('product_price'),
                  tr('invoice_total')
                ],
                data: [
                  for (final item in items)
                    [
                      '${item['title']}${item['variant_name'] == null ? '' : ' · ${item['variant_name']}'}',
                      item['quantity'].toString(),
                      _money(item['unit_price'] as num),
                      _money(item['total'] as num)
                    ],
                ],
              ),
              pw.SizedBox(height: 16),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Text(
                    '${tr('invoice_total')}: ${_money(invoice['total'] as num)}',
                    style: const pw.TextStyle(
                        fontSize: 17, fontWeight: pw.FontWeight.bold)),
              ),
            ]),
      ),
    ));
    return doc.save();
  }

  Future<void> _print(BuildContext context) async {
    try {
      await Printing.layoutPdf(
        onLayout: (_) => _pdfBytes(),
        name: 'facture-${invoice['number']}.pdf',
      );
    } catch (e) {
      if (context.mounted) {
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  Future<void> _share(BuildContext context) async {
    try {
      await Printing.sharePdf(
          bytes: await _pdfBytes(),
          filename: 'facture-${invoice['number']}.pdf');
    } catch (e) {
      if (context.mounted) {
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('invoice_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
              child: Text('${invoice['seller_name'] ?? tr('invoice_title')}',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.primary, fontWeight: FontWeight.w900))),
          const SizedBox(height: 12),
          Text('${tr('seller_name')}: ${invoice['seller_name']}'),
          Text('${tr('invoice_number')}: ${invoice['number']}',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
              '${tr('invoice_date')}: ${(invoice['created_at'] as String).substring(0, 10)}'),
          const Divider(height: 28),
          Text('${tr('client_name')}: ${invoice['customer_name']}'),
          if (((invoice['customer_phone'] as String?) ?? '').isNotEmpty)
            Text('${tr('client_phone')}: ${invoice['customer_phone']}'),
          const SizedBox(height: 16),
          for (final item in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item['title'] as String),
              subtitle: Text(
                  '${item['quantity']} × ${_money(item['unit_price'] as num)}'),
              trailing: Text(_money(item['total'] as num),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          const Divider(),
          Row(children: [
            Expanded(
                child: Text(tr('invoice_total'),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900))),
            Text(_money(invoice['total'] as num),
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.green)),
          ]),
          const SizedBox(height: 20),
          AppButton(
              label: tr('invoice_print'),
              icon: Icons.print_outlined,
              onPressed: () => _print(context)),
          const SizedBox(height: 8),
          AppButton(
              label: tr('invoice_share'),
              icon: Icons.share_outlined,
              secondary: true,
              onPressed: () => _share(context)),
        ],
      ),
    );
  }
}

String _money(num value) => '${value.toStringAsFixed(3)} ${tr('tnd')}';


/// Bouton d'état d'un produit : 🔴 Disponible · 🟠 Stock limité · 🔴 Non disponible.
class _AvailabilityButton extends StatelessWidget {
  final String state;
  final bool selected;
  final VoidCallback onTap;
  const _AvailabilityButton({required this.state, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final color = availabilityColor(state);
    return Material(
      color: selected ? color.withValues(alpha: 0.16) : AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: selected ? null : onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : Colors.transparent, width: 1.5),
          ),
          alignment: Alignment.center,
          child: Text(tr('avail_$state'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: selected ? color : AppColors.textSecondary)),
        ),
      ),
    );
  }
}

/// Couleur de l'état d'un produit (Houmti Tawa).
Color availabilityColor(String? state) => switch (state) {
      'limited' => const Color(0xFFB3170E),
      'unknown' => const Color(0xFF6B7280),
      'out' => AppColors.error,
      _ => AppColors.green,
    };


/// Bouton panier toujours visible en bas de la page boutique
class ShopCartBar extends StatelessWidget {
  final String commerceId;
  const ShopCartBar({super.key, required this.commerceId});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cart.i,
        builder: (context, _) {
          final mine = Cart.i.items.where((e) => e.commerceId == commerceId).toList();
          if (mine.isEmpty) return const SizedBox.shrink();
          final n = mine.fold<int>(0, (s, e) => s + e.quantity);
          final total = mine.fold<num>(0, (s, e) => s + e.total);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFF2551D),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                ),
                onPressed: () => Navigator.push(
                  context,
                  LenaRoute(
                    builder: (_) => CommerceCheckoutScreen(
                      commerceId: commerceId,
                      initialItems: Cart.i.orderItemsFor(commerceId),
                    ),
                  ),
                ),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
                    child: Text('$n'),
                  ),
                  const SizedBox(width: 10),
                  Text(tr('cart_order_now')),
                  const Spacer(),
                  Text(_money(total)),
                ]),
              ),
            ),
          );
        },
      );
}
