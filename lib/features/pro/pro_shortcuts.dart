import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/art.dart';
import '../../core/commerce_caps.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../commerce/commerce_bookings.dart' show BookingSettingsScreen;
import '../commerce/commerce_orders.dart' show CommerceDeliverySettingsScreen, CommerceInsightsScreen;
import '../commerce/commerce_products.dart' show CommerceProductsScreen, CommerceInvoiceScreen;
import '../commerce/product_asks.dart' show ShopProductAsksScreen;
import '../commerce/rewards.dart' show MerchantRewardsScreen;
import '../map/position_picker.dart' show PositionPickerScreen;
import '../promos/promos.dart' show MyPromosTab;
import '../reviews/review_screens.dart' show ProReviewsScreen;
import '../subscription/payments_screens.dart' show PaymentsScreen;
import '../subscription/subscription_screens.dart' show SubscriptionScreen;
import 'pro_activity.dart' show AvailabilityScreen, ServicesScreen;
import 'pro_extras.dart' show PortfolioScreen, ZonesScreen, PublicProfileScreen;
import 'pro_screens.dart' show DossierScreen, CommercePoliciesScreen;
import '../../core/glass.dart';
import '../plus/quartier_plus.dart'
    show HappyHoursScreen, CreditBookScreen, BundlesScreen, MyEventsScreen, MaintenanceScreen;

/// Un raccourci possible : où il mène et pour quels comptes.
class _Shortcut {
  final String id;
  final IconData icon;
  final String label;
  final Widget Function() page;

  /// null = tous ; 'commerce' / 'service' = seulement ce type de compte
  final String? only;
  const _Shortcut(this.id, this.icon, this.label, this.page, {this.only});
}

Widget _titled(String title, Widget body) => Scaffold(appBar: GlassAppBar(title: Text(title)), body: body);

List<_Shortcut> _catalog() => [
      _Shortcut('delivery', Icons.local_shipping_outlined, tr('delivery_settings'),
          () => const CommerceDeliverySettingsScreen(), only: 'commerce'),
      _Shortcut('products', Icons.add_shopping_cart_rounded, tr('products_title'),
          () => const CommerceProductsScreen(), only: 'commerce'),
      _Shortcut('asks', Icons.manage_search_rounded, tr('pa_shop_title'), () => const ShopProductAsksScreen(),
          only: 'commerce'),
      _Shortcut('rewards', Icons.card_giftcard_rounded, tr('rw_merchant_title'), () => const MerchantRewardsScreen(),
          only: 'commerce'),
      _Shortcut('invoices', Icons.receipt_long_outlined, tr('sales_invoices'), () => const CommerceInvoiceScreen(),
          only: 'commerce'),
      _Shortcut('insights', Icons.track_changes_rounded, tr('commerce_insights'), () => const CommerceInsightsScreen(),
          only: 'commerce'),
      _Shortcut('booking_settings', Icons.event_available_outlined, tr('cb_settings'),
          () => const BookingSettingsScreen(), only: 'commerce'),
      _Shortcut('policies', Icons.rule_outlined, tr('merchant_policies'), () => const CommercePoliciesScreen(),
          only: 'commerce'),
      _Shortcut('services', Icons.content_cut_outlined, tr('my_prestations'), () => const ServicesScreen()),
      _Shortcut('hours', Icons.schedule_outlined, tr('my_hours'), () => const AvailabilityScreen()),
      _Shortcut('promos', Icons.local_offer_outlined, tr('my_promos'), () => _titled(tr('my_promos'), const MyPromosTab())),
      _Shortcut('photos', Icons.photo_library_outlined, tr('my_photos'), () => const PortfolioScreen()),
      _Shortcut('position', Icons.place_outlined, tr('my_position'), () => const PositionPickerScreen()),
      _Shortcut('zones', Icons.map_outlined, tr('areas_section'), () => const ZonesScreen(), only: 'service'),
      _Shortcut('profile', Icons.badge_outlined, tr('public_profile'), () => const PublicProfileScreen()),
      _Shortcut('reviews', Icons.star_outline, tr('reviews'), () => const ProReviewsScreen()),
      _Shortcut('revenue', Icons.payments_outlined, tr('revenue'), () => const PaymentsScreen(asPro: true)),
      _Shortcut('subscription', Icons.workspace_premium_outlined, tr('subscription'), () => const SubscriptionScreen()),
      _Shortcut('dossier', Icons.folder_open_outlined, tr('pro_dossier'), () => const DossierScreen()),
      _Shortcut('happy', Icons.local_fire_department_outlined, tr('hh_title'), () => const HappyHoursScreen(),
          only: 'commerce'),
      _Shortcut('kridi', Icons.menu_book_outlined, tr('kr_title'), () => const CreditBookScreen(), only: 'commerce'),
      _Shortcut('bundles', Icons.handshake_outlined, tr('qp_bundles'), () => const BundlesScreen(), only: 'commerce'),
      _Shortcut('events', Icons.event_outlined, tr('ev_mine'), () => const MyEventsScreen()),
      _Shortcut('maintenance', Icons.build_circle_outlined, tr('qp_maintenance'), () => const MaintenanceScreen(),
          only: 'service'),
    ];

/// « Mes raccourcis » sur l'accueil pro / commerçant : le bouton + ajoute ce qu'on veut (Livraison, Horaires…).
/// Appui long sur un raccourci pour le retirer. Enregistré sur le téléphone.
class ProShortcuts extends StatefulWidget {
  final bool commerce;
  final CommerceCaps caps;
  const ProShortcuts({super.key, required this.commerce, this.caps = const CommerceCaps()});
  @override
  State<ProShortcuts> createState() => _ProShortcutsState();
}

class _ProShortcutsState extends State<ProShortcuts> {
  static const _key = 'pro_shortcuts';
  List<String> _ids = const [];

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _ids = p.getStringList(_key) ?? const []);
    }).catchError((_) {});
  }

  Future<void> _save(List<String> ids) async {
    setState(() => _ids = ids);
    try {
      (await SharedPreferences.getInstance()).setStringList(_key, ids);
    } catch (_) {}
  }

  List<_Shortcut> get _available {
    final kind = widget.commerce ? 'commerce' : 'service';
    return _catalog().where((s) {
      if (s.only != null && s.only != kind) return false;
      if (s.id == 'delivery' && !widget.caps.delivery && !widget.caps.orders) return false;
      return true;
    }).toList();
  }

  Future<void> _add() async {
    tapFeedback();
    final free = _available.where((s) => !_ids.contains(s.id)).toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            Text(tr('sc_add_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 4),
            Text(tr('sc_add_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 8),
            if (free.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(tr('sc_all_added'))),
            for (final s in free)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ArtIcon(s.icon),
                title: Text(s.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Icon(Icons.add_circle_rounded, color: AppColors.accent),
                onTap: () => Navigator.pop(ctx, s.id),
              ),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) await _save([..._ids, picked]);
  }

  Future<void> _remove(_Shortcut s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sc_remove_q')),
        content: Text(s.label),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('sc_remove'))),
        ],
      ),
    );
    if (ok == true) await _save(_ids.where((i) => i != s.id).toList());
  }

  /// Même carte que « Mon activité » (même taille, même style)
  Widget _tile({required Widget art, required String label, required VoidCallback onTap, VoidCallback? onLong}) =>
      Expanded(
        child: Pressable(
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap,
              onLongPress: onLong,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(height: 34, child: Align(alignment: AlignmentDirectional.centerStart, child: art)),
                  const SizedBox(height: 8),
                  Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textSecondary, fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final byId = {for (final s in _available) s.id: s};
    final mine = [for (final id in _ids) if (byId[id] != null) byId[id]!];
    final tiles = <Widget>[
      for (final s in mine)
        _tile(
          art: ArtIcon(s.icon, size: 34),
          label: s.label,
          onTap: () {
            tapFeedback();
            Navigator.push(context, MaterialPageRoute(builder: (_) => s.page()));
          },
          onLong: () => _remove(s),
        ),
      // Petit « + » pour ajouter un raccourci
      _tile(
        art: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(9)),
          child: const Icon(Icons.add_rounded, color: AppColors.onAccent, size: 18),
        ),
        label: tr('sc_add'),
        onTap: _add,
      ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(
              child: Text(tr('sc_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
          if (mine.isNotEmpty)
            Text(tr('sc_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5)),
        ]),
      ),
      // 2 par ligne, comme « Mon activité »
      for (var i = 0; i < tiles.length; i += 2)
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < tiles.length ? 12 : 0),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              tiles[i],
              const SizedBox(width: 12),
              if (i + 1 < tiles.length) tiles[i + 1] else const Expanded(child: SizedBox()),
            ]),
          ),
        ),
    ]);
  }
}
