import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/cart.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../search/pro_profile_screen.dart';
import 'commerce_orders.dart' show CommerceCheckoutScreen;
import 'group_recurring.dart' show startGroupOrder, joinGroupDialog;
import '../plus/saves.dart' show SaveButton;
import '../../core/contact.dart' show shareText;
import 'deals.dart' show ComparePricesBox;
import '../../core/glass.dart';

String _dt(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';

/// Bouton « panier » en haut de l'app (à côté des messages et notifications).
class CartButton extends StatelessWidget {
  const CartButton({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cart.i,
        builder: (context, _) => RoundAction(
          tooltip: tr('cart_title'),
          icon: Icons.shopping_bag_rounded,
          badge: Cart.i.count,
          onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const CartScreen())),
        ),
      );
}

/// « Ajouter » puis − 2 + : le même réglage partout (fiche boutique, vente flash).
class AddToCartControl extends StatelessWidget {
  final CartItem item;
  final int stock;
  const AddToCartControl({super.key, required this.item, this.stock = 999});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Cart.i,
        builder: (context, _) {
          final q = Cart.i.quantityOf(item.productId);
          if (q == 0) {
            return FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: stock <= 0
                  ? null
                  : () {
                      tapFeedback();
                      Cart.i.add(item);
                      showMsg(context, tr('cart_added'));
                    },
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
              label: Text(tr('cart_add'), style: const TextStyle(fontWeight: FontWeight.w900)),
            );
          }
          return Container(
            decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(30)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: () => Cart.i.setQuantity(item.productId, q - 1),
                icon: Icon(q == 1 ? Icons.delete_outline_rounded : Icons.remove_rounded),
              ),
              Text('$q', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: q >= stock ? null : () => Cart.i.setQuantity(item.productId, q + 1),
                icon: const Icon(Icons.add_rounded),
              ),
            ]),
          );
        },
      );
}

/// Le panier : les articles de chaque boutique, puis « Commander chez … ».
class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(
          title: Text(tr('cart_title')),
          actions: [
            ListenableBuilder(
              listenable: Cart.i,
              builder: (context, _) => Cart.i.isEmpty
                  ? const SizedBox.shrink()
                  : TextButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(tr('cart_clear')),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('delete'))),
                            ],
                          ),
                        );
                        if (ok == true) Cart.i.clear();
                      },
                      child: Text(tr('cart_clear')),
                    ),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: Cart.i,
          builder: (context, _) {
            final groups = Cart.i.byCommerce;
            if (groups.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.shopping_bag_outlined, size: 64, color: AppColors.textSecondary),
                    const SizedBox(height: 12),
                    Text(tr('cart_empty_title'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text(tr('cart_empty_hint'),
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: () => joinGroupDialog(context),
                      icon: const Icon(Icons.vpn_key_rounded),
                      label: Text(tr('go_join')),
                    ),
                  ]),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                for (final entry in groups.entries) _CommerceGroup(commerceId: entry.key, items: entry.value),
              ],
            );
          },
        ),
      );
}

class _CommerceGroup extends StatelessWidget {
  final String commerceId;
  final List<CartItem> items;
  const _CommerceGroup({required this.commerceId, required this.items});

  @override
  Widget build(BuildContext context) {
    final total = items.fold<num>(0, (s, e) => s + e.total);
    final name = items.first.commerceName;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => Navigator.push(
              context, LenaRoute(builder: (_) => ProProfileScreen(proId: commerceId))),
          child: Row(children: [
            const Text('🏪', style: TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(name.isEmpty ? tr('commerces_word') : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          ]),
        ),
        const Divider(height: 20),
        for (final it in items) _CartLine(item: it),
        const SizedBox(height: 6),
        Row(children: [
          Text(tr('cart_subtotal'), style: TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          Text(_dt(total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ]),
        const SizedBox(height: 10),
        AppButton(
          label: tr('cart_order_here'),
          icon: Icons.shopping_bag_outlined,
          onPressed: () => Navigator.push(
            context,
            LenaRoute(
              builder: (_) => CommerceCheckoutScreen(
                commerceId: commerceId,
                initialItems: Cart.i.orderItemsFor(commerceId),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          onPressed: () => startGroupOrder(context, commerceId, name),
          icon: const Icon(Icons.groups_rounded),
          label: Text(tr('go_btn'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

class _CartLine extends StatelessWidget {
  final CartItem item;
  const _CartLine({required this.item});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 56,
              child: item.image == null
                  ? ColoredBox(color: AppColors.soft, child: Icon(Icons.inventory_2_outlined, color: AppColors.textSecondary))
                  : Image.network(publicPhotoUrl(item.image!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          ColoredBox(color: AppColors.soft, child: Icon(Icons.inventory_2_outlined, color: AppColors.textSecondary))),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Wrap(spacing: 6, children: [
                Text(_dt(item.price), style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 13)),
                if (item.normalPrice != null)
                  Text(_dt(item.normalPrice!),
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12, decoration: TextDecoration.lineThrough)),
              ]),
            ]),
          ),
          AddToCartControl(item: item),
        ]),
      );
}

/// Ouvre une offre flash : le produit en promo directement (sinon la fiche du pro).
Future<void> openFlashOffer(BuildContext context, Map<String, dynamic> offer) async {
  final productId = offer['product_id'] as String?;
  if (productId == null || offer['flash_price'] == null) {
    final owner = offer['owner_id'] as String?;
    if (owner != null) {
      await Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: owner)));
    }
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => FlashProductSheet(offer: offer),
  );
}

/// Depuis une notification : on recharge l'offre (elle a pu se terminer).
Future<void> openFlashOfferById(BuildContext context, String? offerId, String? ownerId) async {
  Map<String, dynamic>? offer;
  if (offerId != null) {
    try {
      final f = await supabase
          .from('flash_offers')
          .select('id, owner_id, title, details, ends_at, product_id, flash_price, '
              'commerce_products(title, price, image_path), professional_profiles(business_name)')
          .eq('id', offerId)
          .maybeSingle();
      if (f != null) {
        final prod = f['commerce_products'] as Map?;
        final pro = f['professional_profiles'] as Map?;
        offer = {
          ...Map<String, dynamic>.from(f),
          'product_title': prod?['title'],
          'product_price': prod?['price'],
          'image_path': prod?['image_path'],
          'business_name': pro?['business_name'],
        };
        final ends = DateTime.tryParse('${f['ends_at']}');
        if (ends == null || ends.isBefore(DateTime.now())) offer['flash_price'] = null;
      }
    } catch (_) {}
  }
  if (!context.mounted) return;
  await openFlashOffer(context, offer ?? {'owner_id': ownerId});
}

class FlashProductSheet extends StatefulWidget {
  final Map<String, dynamic> offer;
  const FlashProductSheet({super.key, required this.offer});
  @override
  State<FlashProductSheet> createState() => _FlashProductSheetState();
}

class _FlashProductSheetState extends State<FlashProductSheet> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String _left() {
    final ends = DateTime.tryParse('${widget.offer['ends_at']}')?.toLocal();
    if (ends == null) return '';
    final d = ends.difference(DateTime.now());
    if (d.inMinutes <= 0) return tr('flash_ended');
    if (d.inMinutes < 60) return '${tr('flash_left')} ${d.inMinutes} min';
    return '${tr('flash_left')} ${d.inHours} h ${d.inMinutes % 60} min';
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final price = o['flash_price'] as num;
    final normal = o['product_price'] as num?;
    final img = (o['image_path'] as String?) ?? (o['cover_path'] as String?) ?? (o['photo_path'] as String?);
    final pct = normal == null || normal <= 0 ? null : ((1 - price / normal) * 100).round();
    final item = CartItem(
      commerceId: o['owner_id'] as String,
      commerceName: (o['business_name'] as String?) ?? '',
      productId: o['product_id'] as String,
      title: (o['product_title'] as String?) ?? (o['title'] as String? ?? ''),
      price: price,
      normalPrice: normal,
      image: o['image_path'] as String?,
    );
    final details = (o['details'] as String?) ?? '';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Stack(fit: StackFit.expand, children: [
                img == null
                    ? ColoredBox(color: AppColors.accent, child: const Center(child: Text('⚡', style: TextStyle(fontSize: 64))))
                    : Image.network(publicPhotoUrl(img),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            ColoredBox(color: AppColors.accent, child: const Center(child: Text('⚡', style: TextStyle(fontSize: 64))))),
                PositionedDirectional(
                  top: 12,
                  start: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(20)),
                    child: Text('⚡ ${pct == null ? tr('flash_word') : '-$pct %'} · ${_left()}',
                        style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.onAccent, fontSize: 12.5)),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(item.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900))),
            if (o['id'] is String) SaveButton(kind: 'flash', refId: o['id'] as String),
          ]),
          const SizedBox(height: 2),
          Text(item.commerceName, style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(details),
          ],
          if (o['left_count'] is num) ...[
            const SizedBox(height: 8),
            Text('🔥 ${tr('flash_only_left')} ${o['left_count']} ${tr('flash_pieces')}',
                style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.error)),
          ],
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_dt(price), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.green)),
            const SizedBox(width: 10),
            if (normal != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(_dt(normal),
                    style: TextStyle(
                        fontSize: 15, color: AppColors.textSecondary, decoration: TextDecoration.lineThrough)),
              ),
            const Spacer(),
            AddToCartControl(item: item),
          ]),
          const SizedBox(height: 16),
          AppButton(
            label: tr('cart_order_now'),
            icon: Icons.flash_on_rounded,
            onPressed: () {
              if (Cart.i.quantityOf(item.productId) == 0) Cart.i.add(item);
              final nav = Navigator.of(context);
              nav.pop();
              nav.push(
                LenaRoute(
                  builder: (_) => CommerceCheckoutScreen(
                    commerceId: item.commerceId,
                    initialItems: Cart.i.orderItemsFor(item.commerceId),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  nav.push(LenaRoute(builder: (_) => ProProfileScreen(proId: item.commerceId)));
                },
                icon: const Icon(Icons.storefront_rounded),
                label: Text(tr('flash_see_shop')),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: () => shareText(context,
                    '⚡ ${item.title} : ${_dt(price)}${normal == null ? '' : ' (${tr('flash_instead_of')} ${_dt(normal)})'} — ${item.commerceName}'),
                icon: const Icon(Icons.share_rounded),
                label: Text(tr('share')),
              ),
            ),
          ]),
          ComparePricesBox(productId: item.productId, refPrice: price),
        ]),
      ),
    );
  }
}
