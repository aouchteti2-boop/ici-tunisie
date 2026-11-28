import 'dart:typed_data';

import 'package:flutter/material.dart';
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
import '../community/community_repo.dart';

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
          .eq('commerce_id', supabase.auth.currentUser!.id)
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

  Future<void> _edit([DbRow? product]) async {
    final title =
        TextEditingController(text: (product?['title'] as String?) ?? '');
    final description =
        TextEditingController(text: (product?['description'] as String?) ?? '');
    final price = TextEditingController(
        text: (product?['price'] as num?)?.toString() ?? '');
    final stock = TextEditingController(
        text: (product?['stock'] as num?)?.toInt().toString() ?? '0');
    final originalImage = product?['image_path'] as String?;
    var imagePath = originalImage;
    var imageBusy = false;
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
                title: Text(
                    product == null ? tr('product_add') : tr('product_edit')),
                content: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (imagePath != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(publicPhotoUrl(imagePath!),
                              height: 140,
                              width: double.infinity,
                              fit: BoxFit.cover),
                        ),
                      TextButton.icon(
                        onPressed: imageBusy
                            ? null
                            : () async {
                                setDialogState(() => imageBusy = true);
                                final path = await pickAndUploadProPhoto(
                                    ctx, 'products');
                                if (path != null && ctx.mounted) {
                                  if (imagePath != originalImage &&
                                      imagePath != null) {
                                    await removeProPhotoQuietly(imagePath);
                                  }
                                  setDialogState(() => imagePath = path);
                                }
                                if (ctx.mounted) {
                                  setDialogState(() => imageBusy = false);
                                }
                              },
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(
                            imageBusy ? tr('loading') : tr('product_photo')),
                      ),
                      TextFormField(
                        controller: title,
                        maxLength: 120,
                        decoration:
                            InputDecoration(labelText: tr('product_name')),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                                ? tr('required')
                                : null,
                      ),
                      TextFormField(
                        controller: description,
                        maxLength: 1000,
                        decoration: InputDecoration(
                            labelText: tr('product_description')),
                        minLines: 1,
                        maxLines: 3,
                      ),
                      TextFormField(
                        controller: price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            InputDecoration(labelText: tr('product_price')),
                        validator: (value) {
                          final normalized =
                              (value ?? '').trim().replaceAll(',', '.');
                          final parsed = double.tryParse(normalized);
                          return parsed == null ||
                                  parsed < 0 ||
                                  !RegExp(r'^\d+(\.\d{1,3})?$')
                                      .hasMatch(normalized)
                              ? tr('invalid_price')
                              : null;
                        },
                      ),
                      TextFormField(
                        controller: stock,
                        keyboardType: TextInputType.number,
                        decoration:
                            InputDecoration(labelText: tr('product_stock')),
                        validator: (value) {
                          final parsed = int.tryParse(value ?? '');
                          return parsed == null ||
                                  parsed < 0 ||
                                  parsed > 1000000
                              ? tr('invalid_stock')
                              : null;
                        },
                      ),
                    ]),
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(tr('cancel'))),
                  FilledButton(
                    onPressed: () {
                      if (!formKey.currentState!.validate()) return;
                      Navigator.pop(ctx, {
                        'title': title.text.trim(),
                        'description': description.text.trim().isEmpty
                            ? null
                            : description.text.trim(),
                        'price': double.parse(price.text.replaceAll(',', '.')),
                        'stock': int.parse(stock.text),
                        'image_path': imagePath,
                      });
                    },
                    child: Text(tr('save')),
                  ),
                ],
              )),
    );
    title.dispose();
    description.dispose();
    price.dispose();
    stock.dispose();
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
          'commerce_id': supabase.auth.currentUser!.id,
        });
      } else {
        await supabase.from('commerce_products').update({
          ...result,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', product['id']);
      }
      if (originalImage != null && originalImage != imagePath) {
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

  Future<void> _archive(DbRow product) async {
    try {
      await supabase
          .from('commerce_products')
          .update({'is_active': false}).eq('id', product['id']);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = _products;
    return Scaffold(
      appBar: AppBar(title: Text(tr('products_title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr('product_add')),
      ),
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
                                '${_money(item['price'] as num)} · ${tr('product_stock')}: ${item['stock']}${active ? '' : ' · ${tr('product_archived')}'}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (action) {
                                if (action == 'edit') _edit(item);
                                if (action == 'archive') _archive(item);
                                if (action == 'variants') {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) =>
                                              CommerceProductVariantsScreen(
                                                  product: item)));
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'edit',
                                    child: Text(tr('product_edit'))),
                                PopupMenuItem(
                                    value: 'variants',
                                    child: Text(tr('product_variants'))),
                                if (active)
                                  PopupMenuItem(
                                      value: 'archive',
                                      child: Text(tr('archive_product'))),
                              ],
                            ),
                          ),
                          // Houmti Tawa : l'état du produit en un geste
                          if (active)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                              child: Row(children: [
                                for (final s in const ['available', 'limited', 'out'])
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

class CommerceProductVariantsScreen extends StatefulWidget {
  final DbRow product;
  const CommerceProductVariantsScreen({super.key, required this.product});

  @override
  State<CommerceProductVariantsScreen> createState() =>
      _CommerceProductVariantsScreenState();
}

class _CommerceProductVariantsScreenState
    extends State<CommerceProductVariantsScreen> {
  List<DbRow>? _variants;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('commerce_product_variants')
          .select()
          .eq('product_id', widget.product['id'])
          .order('name');
      if (mounted) {
        setState(() {
          _variants = List<DbRow>.from(rows);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _edit([DbRow? variant]) async {
    final name = TextEditingController(text: variant?['name'] as String? ?? '');
    final price = TextEditingController(
        text: variant?['price']?.toString() ??
            widget.product['price']?.toString() ??
            '');
    final stock =
        TextEditingController(text: variant?['stock']?.toString() ?? '0');
    final key = GlobalKey<FormState>();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(variant == null ? tr('variant_add') : tr('variant_edit')),
        content: Form(
          key: key,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
                controller: name,
                maxLength: 80,
                decoration: InputDecoration(labelText: tr('variant_name')),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? tr('required') : null),
            TextFormField(
                controller: price,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('product_price')),
                validator: (v) {
                  final amount = num.tryParse((v ?? '').replaceAll(',', '.'));
                  return amount == null || amount < 0
                      ? tr('invalid_price')
                      : null;
                }),
            TextFormField(
                controller: stock,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('product_stock')),
                validator: (v) {
                  final amount = int.tryParse(v ?? '');
                  return amount == null || amount < 0 || amount > 1000000
                      ? tr('invalid_stock')
                      : null;
                }),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () {
                if (!key.currentState!.validate()) return;
                Navigator.pop(ctx, {
                  'name': name.text.trim(),
                  'price': num.parse(price.text.replaceAll(',', '.')),
                  'stock': int.parse(stock.text),
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                });
              },
              child: Text(tr('save'))),
        ],
      ),
    );
    name.dispose();
    price.dispose();
    stock.dispose();
    if (data == null) return;
    setState(() => _busy = true);
    try {
      if (variant == null) {
        await supabase.from('commerce_product_variants').insert({
          ...data,
          'product_id': widget.product['id'],
        });
      } else {
        await supabase
            .from('commerce_product_variants')
            .update(data)
            .eq('id', variant['id']);
      }
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive(DbRow variant) async {
    try {
      await supabase
          .from('commerce_product_variants')
          .update({'is_active': false}).eq('id', variant['id']);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title:
                Text('${tr('product_variants')} · ${widget.product['title']}')),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _busy ? null : () => _edit(),
            icon: const Icon(Icons.add),
            label: Text(tr('variant_add'))),
        body: _failed
            ? Center(
                child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
            : _variants == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(tr('variant_inventory_hint'),
                          style:
                              TextStyle(color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      for (final variant in _variants!)
                        Card(
                          child: ListTile(
                            title: Text(variant['name'] as String),
                            subtitle: Text(
                                '${_money(variant['price'] as num)} · ${tr('product_stock')}: ${variant['stock']}${variant['is_active'] == true ? '' : ' · ${tr('product_archived')}'}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') _edit(variant);
                                if (value == 'archive') _archive(variant);
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: 'edit',
                                    child: Text(tr('variant_edit'))),
                                if (variant['is_active'] == true)
                                  PopupMenuItem(
                                      value: 'archive',
                                      child: Text(tr('archive_product'))),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
      );
}

class CommercePublicProducts extends StatefulWidget {
  final String commerceId;
  const CommercePublicProducts({super.key, required this.commerceId});

  @override
  State<CommercePublicProducts> createState() => _CommercePublicProductsState();
}

class _CommercePublicProductsState extends State<CommercePublicProducts> {
  late final Future<List<dynamic>> _products = _loadProducts();
  late final Future<dynamic> _reviewSummary = supabase.rpc(
      'commerce_review_summary',
      params: {'p_commerce': widget.commerceId});

  Future<List<dynamic>> _loadProducts() async {
    final rows = await supabase
        .from('commerce_products')
        .select('id, title, description, price, stock, image_path')
        .eq('commerce_id', widget.commerceId)
        .eq('is_active', true)
        .order('title');
    final products = List<Map<String, dynamic>>.from(rows);
    if (products.isEmpty) return products;
    final variants = await supabase
        .from('commerce_product_variants')
        .select('id, product_id, name, price, stock')
        .inFilter('product_id', products.map((p) => p['id'] as String).toList())
        .eq('is_active', true)
        .order('name');
    for (final product in products) {
      product['variants'] = List<Map<String, dynamic>>.from(variants)
          .where((v) => v['product_id'] == product['id'])
          .toList();
    }
    products.removeWhere((p) {
      final options = List<Map<String, dynamic>>.from(p['variants'] as List);
      return options.isEmpty
          ? (p['stock'] as num) <= 0
          : !options.any((option) => (option['stock'] as num) > 0);
    });
    return products;
  }

  Future<void> _askCommerce(String question) async {
    try {
      final result =
          await CommunityRepo.askAssistant(widget.commerceId, question);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('assistant')),
          content: Text(result['answer'] as String? ?? ''),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('close'))),
          ],
        ),
      );
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _showAssistant() async {
    final question = TextEditingController();
    final form = GlobalKey<FormState>();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('assistant')),
        content: Form(
          key: form,
          child: TextFormField(
            controller: question,
            maxLength: 1000,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(labelText: tr('assistant_question')),
            validator: (value) =>
                (value?.trim().length ?? 0) < 2 ? tr('required') : null,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, question.text.trim());
              }
            },
            child: Text(tr('send')),
          ),
        ],
      ),
    );
    question.dispose();
    if (value == null || value.length < 2) return;
    await _askCommerce(value);
  }

  Future<void> _reserveProduct(
      Map<String, dynamic> product, List<Map<String, dynamic>> variants) async {
    final form = GlobalKey<FormState>();
    final quantity = TextEditingController(text: '1');
    String? variantId;
    final availableVariants =
        variants.where((variant) => (variant['stock'] as num) > 0).toList();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(tr('product_reservation')),
          content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (availableVariants.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: variantId,
                  decoration:
                      InputDecoration(labelText: tr('product_variants')),
                  items: [
                    for (final variant in availableVariants)
                      DropdownMenuItem<String>(
                        value: variant['id'] as String,
                        child: Text(
                            '${variant['name']}'),
                      ),
                  ],
                  onChanged: (value) => setDialogState(() => variantId = value),
                  validator: (value) => value == null ? tr('required') : null,
                ),
              TextFormField(
                controller: quantity,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('invoice_quantity')),
                validator: (value) {
                  final parsed = int.tryParse(value ?? '');
                  return parsed == null || parsed < 1
                      ? tr('invalid_stock')
                      : null;
                },
              ),
              Text(tr('reservation_hold_hint'),
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                Navigator.pop(ctx, {
                  'variant': variantId,
                  'quantity': int.parse(quantity.text),
                });
              },
              child: Text(tr('save')),
            ),
          ],
        ),
      ),
    );
    quantity.dispose();
    if (data == null) return;
    try {
      await CommunityRepo.reserveProduct(
        commerceId: widget.commerceId,
        productId: product['id'] as String,
        variantId: data['variant'] as String?,
        quantity: data['quantity'] as int,
        hours: 2,
      );
      if (mounted) showMsg(context, tr('reservation_created'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        future: _products,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.hasError) {
            return Padding(
                padding: const EdgeInsets.only(top: 20),
                child: Text(tr('catalog_unavailable'),
                    style: TextStyle(color: AppColors.textSecondary)));
          }
          final products = snapshot.data ?? const [];
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 24, bottom: 8),
                  child: Text(tr('store_products'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700, color: AppColors.dark)),
                ),
                FutureBuilder<dynamic>(
                    future: _reviewSummary,
                    builder: (context, summary) {
                      final data = summary.data;
                      if (data is! Map) {
                        return const SizedBox.shrink();
                      }
                      final count = data['shop_count'] as num? ?? 0;
                      final latest = List<Map<String, dynamic>>.from(
                          data['latest'] as List? ?? const []);
                      if (count == 0 && latest.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (count > 0)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(children: [
                                  const Icon(Icons.star_rounded,
                                      color: AppColors.gold, size: 20),
                                  Text(
                                      '${data['shop_rating']} ($count ${tr('reviews_word')})',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                ]),
                              ),
                            for (final review in latest.take(3))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                    '★ ${review['rating']}/5 · ${review['product_name'] ?? tr('rate_shop')}${((review['comment'] as String?) ?? '').isEmpty ? '' : ' — ${review['comment']}'}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12)),
                              ),
                          ]);
                    }),
                if (products.isEmpty)
                  Text(tr('no_products_public'),
                      style: TextStyle(color: AppColors.textSecondary))
                else
                  for (final raw in products)
                    Builder(builder: (context) {
                      final variants = List<Map<String, dynamic>>.from(
                          raw['variants'] as List);
                      final summary = _reviewSummary;
                      return Card(
                        elevation: 0,
                        color: AppColors.card,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: AppColors.border)),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(children: [
                            if (raw['image_path'] != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(
                                    publicPhotoUrl(raw['image_path'] as String),
                                    width: 72,
                                    height: 72,
                                    fit: BoxFit.cover),
                              )
                            else
                              SizedBox(
                                  width: 72,
                                  height: 72,
                                  child: Icon(Icons.inventory_2_outlined,
                                      color: AppColors.textSecondary)),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(raw['title'] as String,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700)),
                                  if (((raw['description'] as String?) ?? '')
                                      .isNotEmpty)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 3),
                                        child: Text(
                                            raw['description'] as String,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: AppColors.textSecondary,
                                                fontSize: 13))),
                                  Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Text(
                                          variants.isEmpty
                                              ? _money(raw['price'] as num)
                                              : '${tr('product_variants')}: ${variants.map((v) => '${v['name']} ${_money(v['price'] as num)}').join(' · ')}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: AppColors.green,
                                              fontWeight: FontWeight.w800))),
                                  FutureBuilder<dynamic>(
                                      future: summary,
                                      builder: (context, ratingSnapshot) {
                                        final data = ratingSnapshot.data;
                                        if (data is! Map) {
                                          return const SizedBox.shrink();
                                        }
                                        final ratings =
                                            List<Map<String, dynamic>>.from(
                                                data['products'] as List? ??
                                                    []);
                                        final matches = ratings
                                            .where((r) =>
                                                r['product_id'] == raw['id'])
                                            .toList();
                                        if (matches.isEmpty) {
                                          return const SizedBox.shrink();
                                        }
                                        final rating = matches.first;
                                        return Text(
                                            '★ ${rating['rating']} (${rating['count']})',
                                            style: const TextStyle(
                                                color: AppColors.gold,
                                                fontSize: 12));
                                      }),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _showAssistant,
                                        icon: const Icon(Icons.chat_outlined),
                                        label: Text(tr('assistant')),
                                      ),
                                      FilledButton.tonalIcon(
                                        onPressed: () => _reserveProduct(
                                          raw,
                                          List<Map<String, dynamic>>.from(
                                              variants),
                                        ),
                                        icon: const Icon(
                                            Icons.bookmark_add_outlined),
                                        label: Text(tr('product_reservation')),
                                      ),
                                    ],
                                  ),
                                ])),
                          ]),
                        ),
                      );
                    }),
                if (products.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppButton(
                      label: tr('cart_checkout'),
                      icon: Icons.shopping_bag_outlined,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CommerceCheckoutScreen(
                            commerceId: widget.commerceId,
                          ),
                        ),
                      ),
                    ),
                  ),
              ]);
        },
      );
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
            .eq('commerce_id', supabase.auth.currentUser!.id)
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
          MaterialPageRoute(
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
          appBar: AppBar(title: Text(tr('sales_invoices'))),
          body: const Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('sales_invoices'))),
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
                        leading: Icon(Icons.receipt_long_outlined,
                            color: AppColors.primary),
                        title: Text(
                            '${invoice['number']} · ${invoice['customer_name']}'),
                        subtitle: Text(
                            '${(invoice['created_at'] as String).substring(0, 10)} · ${_money(invoice['total'] as num)}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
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
                  icon: const Icon(Icons.remove_circle_outline),
                  tooltip: tr('decrease')),
              Text('${quantities[option['id'] as String] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(
                  onPressed: (quantities[option['id'] as String] ?? 0) <
                          (option['stock'] as num).toInt()
                      ? () => onChanged(option['id'] as String,
                          (quantities[option['id'] as String] ?? 0) + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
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
              pw.Text('Houmti - ${tr('invoice_title')}',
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
        name: 'Houmti-${invoice['number']}.pdf',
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
          filename: 'Houmti-${invoice['number']}.pdf');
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
      appBar: AppBar(title: Text(tr('invoice_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
              child: Text('Houmti',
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


/// Bouton d'état d'un produit : 🟢 Disponible · 🟠 Stock limité · 🔴 Non disponible.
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
      'limited' => const Color(0xFFF59E0B),
      'out' => const Color(0xFFE5484D),
      _ => const Color(0xFF22B455),
    };
