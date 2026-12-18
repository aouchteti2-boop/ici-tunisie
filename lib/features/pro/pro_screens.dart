import 'package:ici_tunisie/core/lena_route.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'price.dart' show fmtNum;
import '../protection/protection.dart' show ReturnedParcelsScreen, CommerceTermsScreen, ProtectionFeature;
import '../commerce/team.dart' show TeamScreen;
import '../commerce/shop_growth.dart' show CounterSaleScreen, DailyReportScreen, ShopPageScreen, WinbackScreen;
import '../../core/doc_pick.dart';
import '../../core/home_hero.dart';
import '../../core/acting_shop.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../commerce/rewards.dart' show MerchantRewardsScreen;
import '../commerce/product_asks.dart' show ShopProductAsksScreen;
import '../../core/commerce_caps.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_picker.dart';
import '../subscription/subscription_screens.dart';
import '../commerce/commerce_bookings.dart'
    show BookingSettingsScreen;
import '../commerce/commerce_products.dart'
    show CommerceProductsScreen, CommerceInvoiceScreen;
import '../commerce/commerce_orders.dart'
    show
        CommerceDeliverySettingsScreen,
        CommerceInsightsScreen,
        CommerceOrderDetailScreen;
import '../map/position_picker.dart' show PositionPickerScreen;
import '../reviews/review_screens.dart' show ProReviewsScreen;
import '../subscription/payments_screens.dart' show PaymentsScreen;
import 'pro_activity.dart' show AvailabilityScreen, ServicesScreen;
import 'pro_extras.dart'
    show
        publicPhotoUrl,
        PortfolioScreen,
        ZonesScreen,
        PublicProfileScreen,
        pickAndUploadProPhoto,
        removeProPhotoQuietly;
import 'pro_errors.dart' show proErrMsg;
import '../../core/art.dart';
import 'pro_shortcuts.dart';
import '../../core/image_shrink.dart';
import '../../core/glass.dart';
import '../../core/client_mode.dart';
import '../../core/profile_completion.dart';
import '../promos/promos.dart' show MyPromosTab;
import '../../core/notif_prompt.dart';

Color proStatusColor(String s) {
  switch (s) {
    case 'approved':
      return AppColors.green;
    case 'pending':
    case 'correction_requested':
      return AppColors.warning;
    case 'rejected':
    case 'suspended':
      return AppColors.error;
    default:
      return AppColors.textSecondary;
  }
}

/// Récupère le dossier du professionnel, ou le crée (brouillon) la première fois.
Future<DbRow> ensureProRow() async {
  final uid = myUid;
  final existing = await supabase
      .from('professional_profiles')
      .select()
      .eq('user_id', uid)
      .maybeSingle();
  if (existing != null) return existing;
  final p = await supabase.from('profiles').select().eq('id', uid).single();
  final name = '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'.trim();
  return await supabase
      .from('professional_profiles')
      .insert({
        'user_id': uid,
        'manager_name': name.isEmpty ? null : name,
        'phone': p['phone'],
        'email': supabase.auth.currentUser!.email,
      })
      .select()
      .single();
}

// P09 / P11 — Accueil professionnel : photo, demandes à traiter en premier, dossier en bas
class ProHomeTab extends StatefulWidget {
  final Widget greeting;
  final VoidCallback? onOpenRequests;
  final VoidCallback? onOpenPromos;
  const ProHomeTab(
      {super.key,
      required this.greeting,
      this.onOpenRequests,
      this.onOpenPromos});
  @override
  State<ProHomeTab> createState() => _ProHomeTabState();
}

class _ProHomeTabState extends State<ProHomeTab> {
  bool _returnsOn = false, _protectionOn = false;
  DbRow? _pro;
  int _left = 0;
  int _newRequests = 0;
  int _toAnswer = 0;
  int _newOrders = 0;
  int _pendingBookings = 0;
  int _openAsks = 0;
  CommerceCaps _caps = const CommerceCaps();
  bool _failed = false;
  // Tableau de bord : chiffres du jour, commandes à traiter (boutique) ; demande la plus récente et agenda (pro)
  DbRow? _report;
  int? _productCount;
  List<DbRow> _queue = [];
  DbRow? _nextReq;
  List<DbRow> _agenda = [];

  @override
  void initState() {
    super.initState();
    ProtectionFeature.returns().then((v) {
      if (mounted) setState(() => _returnsOn = v);
    });
    ProtectionFeature.protection().then((v) {
      if (mounted) setState(() => _protectionOn = v);
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final pro = await ensureProRow();
      final missing = (await supabase.rpc('my_pro_missing_items')) as List;
      var pending = 0, accepted = 0;
      try {
        final rows = await supabase
            .from('request_assignments')
            .select('status')
            .eq('professional_id', myUid)
            .inFilter('status', ['pending', 'accepted']);
        for (final r in rows) {
          if (r['status'] == 'pending') pending++;
          if (r['status'] == 'accepted') accepted++;
        }
      } catch (_) {}
      // Commerçant : commandes et réservations qui attendent une réponse
      var newOrders = 0, pendingBookings = 0, openAsks = 0;
      var caps = const CommerceCaps();
      DbRow? report;
      int? productCount;
      var queue = <DbRow>[];
      DbRow? nextReq;
      var agenda = <DbRow>[];
      if (pro['account_kind'] == 'commerce') {
        caps = await CommerceCaps.mine();
        try {
          final orders = await supabase.rpc('my_commerce_orders',
              params: {'p_as': 'merchant'}) as List;
          newOrders = orders.where((o) => o['status'] == 'pending').length;
          queue = [
            for (final o in orders)
              if (const ['pending', 'accepted', 'preparing', 'ready'].contains(o['status']))
                Map<String, dynamic>.from(o as Map)
          ];
        } catch (_) {}
        try {
          report = Map<String, dynamic>.from(await supabase.rpc('commerce_daily_report') as Map);
        } catch (_) {}
        try {
          final rows = await supabase.from('commerce_products').select('id').eq('commerce_id', myUid).eq('is_active', true).limit(5);
          productCount = (rows as List).length;
        } catch (_) {}
        try {
          final rows = await supabase
              .from('commerce_bookings')
              .select('id')
              .eq('commerce_id', myUid)
              .eq('status', 'pending');
          pendingBookings = (rows as List).length;
        } catch (_) {}
        // Questions des clients sans réponse de ma part
        try {
          final asks = await supabase.rpc('shop_product_asks') as List;
          openAsks = asks.where((a) => a['my_reply'] == null).length;
        } catch (_) {}
      } else {
        // Pro (services) : la demande la plus récente qui attend, et les rendez-vous du jour
        try {
          final r = await supabase
              .from('request_assignments')
              .select('id, created_at, requests(id, description, locality, urgency, service_type)')
              .eq('professional_id', myUid)
              .eq('status', 'pending')
              .order('created_at', ascending: false)
              .limit(1);
          if ((r as List).isNotEmpty) nextReq = Map<String, dynamic>.from(r.first as Map);
        } catch (_) {}
        try {
          final now = DateTime.now();
          final start = DateTime(now.year, now.month, now.day);
          final rows = await supabase
              .from('bookings')
              .select('id, starts_at, status, price, requests(description, locality)')
              .eq('professional_id', myUid)
              .gte('starts_at', start.toUtc().toIso8601String())
              .lt('starts_at', start.add(const Duration(days: 1)).toUtc().toIso8601String())
              .neq('status', 'cancelled')
              .order('starts_at');
          agenda = [for (final b in rows as List) Map<String, dynamic>.from(b as Map)];
        } catch (_) {}
      }
      if (mounted)
        setState(() {
          _pro = pro;
          _left = missing.length;
          _newRequests = pending;
          _toAnswer = accepted;
          _newOrders = newOrders;
          _pendingBookings = pendingBookings;
          _openAsks = openAsks;
          _caps = caps;
          _report = report;
          _productCount = productCount;
          _queue = queue;
          _nextReq = nextReq;
          _agenda = agenda;
          _failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open() async {
    await Navigator.push(
        context, LenaRoute(builder: (_) => const DossierScreen()));
    _load();
  }

  bool _coverBusy = false;

  /// Photo de couverture : la photo du local (commerce) ou du travail (pro), en grand en haut.
  Future<void> _changeCover() async {
    final path = await pickAndUploadProPhoto(context, 'cover');
    if (path == null || !mounted) return;
    final old = _pro?['cover_path'] as String?;
    setState(() => _coverBusy = true);
    try {
      await supabase.from('professional_profiles').update(
          {'cover_path': path}).eq('user_id', myUid);
      await removeProPhotoQuietly(old);
      await _load();
    } catch (e) {
      await removeProPhotoQuietly(path);
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _coverBusy = false);
    }
  }

  Widget _hero(DbRow pro, String s) {
    final cover = pro['cover_path'] as String?;
    final photo = pro['photo_path'] as String?;
    final name = ((pro['business_name'] as String?) ?? '').trim();
    final commerce = pro['account_kind'] == 'commerce';
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 230,
        child: Stack(fit: StackFit.expand, children: [
          if (cover != null)
            Image.network(publicPhotoUrl(cover),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) =>
                    ColoredBox(color: AppColors.ink))
          else
            Container(
              decoration: const BoxDecoration(gradient: brandGradient),
              alignment: const Alignment(0, -0.35),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(commerce ? '🏪' : '🛠️',
                    style: const TextStyle(fontSize: 46)),
                const SizedBox(height: 6),
                Text(tr('cover_hint'),
                    style: const TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xB3000000)
                  ]),
            ),
          ),
          PositionedDirectional(
            top: 12,
            end: 12,
            child: Pressable(
              child: Material(
                color: AppColors.card,
                elevation: 3,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: _coverBusy ? null : _changeCover,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _coverBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.photo_camera_rounded,
                              size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(cover == null ? tr('cover_add') : tr('cover_change'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            end: 16,
            bottom: 16,
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                    color: AppColors.card, shape: BoxShape.circle),
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.soft,
                  backgroundImage: photo == null
                      ? null
                      : NetworkImage(publicPhotoUrl(photo)),
                  child: photo == null
                      ? Icon(Icons.person_rounded,
                          size: 32, color: AppColors.primary)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name.isEmpty ? tr('role_pro') : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: Colors.white)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(tr('status_$s'),
                            style: TextStyle(
                                color: proStatusColor(s),
                                fontWeight: FontWeight.w800,
                                fontSize: 12)),
                      ),
                    ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  // ---------------------------------------------------------------- Tableaux de bord
  EdgeInsetsGeometry _pad(BuildContext context) => (const EdgeInsets.fromLTRB(20, 4, 20, 28))
      .add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom));

  String _dt(Object? v) => fmtNum(((v as num?) ?? 0));

  Widget _box({required Widget child, EdgeInsets padding = const EdgeInsets.all(18), Color? color}) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: color == null ? Border.all(color: AppColors.border) : null,
        ),
        child: child,
      );

  Widget _head(String title, {int? count, String? action, VoidCallback? onAction}) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          if (count != null && count > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(8)),
              child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
            ),
          ],
          const Spacer(),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.primary))),
        ]),
      );

  Widget _kpi(String label, String value, {String? sub}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -0.6)),
          ),
          if (sub != null) Text(sub, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
        ]),
      );

  Widget _avatar(DbRow pro, {double r = 23}) {
    final photo = pro['photo_path'] as String?;
    return CircleAvatar(
      radius: r,
      backgroundColor: AppColors.ink,
      backgroundImage: photo == null ? null : NetworkImage(publicPhotoUrl(photo)),
      child: photo == null ? Icon(Icons.storefront_rounded, color: Colors.white, size: r) : null,
    );
  }

  /// Boutique : tableau de bord sobre (chiffres du jour, commandes à traiter, gestion)
  /// Ouvert / Fermé à la main (en plus des horaires) : fermer 1 h, jusqu'à demain matin, ou jusqu'à ce que je rouvre
  Widget _openSwitch(DbRow pro) {
    final until = DateTime.tryParse('${pro['closed_until'] ?? ''}')?.toLocal();
    final closed = until != null && until.isAfter(DateTime.now());
    return GestureDetector(
      onTap: () => _toggleClosed(pro, closed),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(tr(closed ? 'closed_now' : 'open_now'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(width: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 46,
          height: 26,
          padding: const EdgeInsets.all(3),
          alignment: closed ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
          decoration: BoxDecoration(
            color: closed ? Colors.white.withValues(alpha: 0.30) : Colors.white,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: closed ? Colors.white : const Color(0xFF16A34A),
            ),
          ),
        ),
      ]),
    );
  }

  Future<void> _toggleClosed(DbRow pro, bool closed) async {
    tapFeedback();
    DateTime? until;
    if (!closed) {
      final now = DateTime.now();
      final choice = await showModalBottomSheet<int>(
        context: context,
        backgroundColor: AppColors.card,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('cm_close_title'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.text)),
              const SizedBox(height: 4),
              Text(tr('cm_close_sub'), style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              for (final (i, k) in const [(1, 'cm_close_1h'), (2, 'cm_close_tomorrow'), (3, 'cm_close_until')].indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(i == 0 ? Icons.timer_outlined : (i == 1 ? Icons.wb_twilight_rounded : Icons.lock_clock_outlined),
                      color: const Color(0xFFF2551D)),
                  title: Text(tr(k.$2), style: const TextStyle(fontWeight: FontWeight.w800)),
                  onTap: () => Navigator.pop(ctx, k.$1),
                ),
            ]),
          ),
        ),
      );
      if (choice == null) return;
      until = switch (choice) {
        1 => now.add(const Duration(hours: 1)),
        2 => DateTime(now.year, now.month, now.day + 1, 8),
        _ => now.add(const Duration(days: 29)),
      };
    }
    try {
      await supabase.rpc('set_shop_closed', params: {'p_until': until?.toUtc().toIso8601String()});
      if (mounted) showMsg(context, tr(closed ? 'cm_reopened' : 'cm_closed_done'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Actions de la carte « Profil complété » (boutique et pro)
  Map<String, Future<void> Function()> get _completionActions => {
        'photo': () => _push(const PublicProfileScreen()),
        'description': () => _push(const PublicProfileScreen()),
        'cover': _changeCover,
        'hours': () => _push(const AvailabilityScreen()),
        'position': () => _push(const PositionPickerScreen()),
        'products': () => _push(const CommerceProductsScreen()),
        'product_photos': () => _push(const CommerceProductsScreen()),
        'phone': () => _push(const DossierScreen()),
        'services': () => _push(const ServicesScreen()),
        'zones': () => _push(const ZonesScreen()),
        'portfolio': () => _push(const PortfolioScreen()),
      };

  /// Accepter / refuser une commande directement depuis l'accueil
  Future<void> _orderAct(DbRow o, String action) async {
    tapFeedback();
    try {
      await supabase.rpc('commerce_order_action', params: {
        'p_order': o['id'],
        'p_action': action,
        'p_reason': null,
        'p_driver_name': null,
        'p_driver_phone': null,
      });
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Commerçant : le plus simple possible — un panneau bleu (ventes, commandes), « À traiter » avec
  /// Accepter / Refuser, et 3 gros boutons. Tout le reste est dans « Plus d'outils ».
  Widget _shopDashboard(DbRow pro) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D), ink = Color(0xFF0B1F3A);
    final name = ((pro['business_name'] as String?) ?? '').trim();
    final r = _report;
    final pending = _queue.where((o) => o['status'] == 'pending').toList();
    final going = _queue.where((o) => o['status'] != 'pending').toList();
    Widget kpi(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 2),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
            ]),
          ),
        );
    Widget bigAction(IconData icon, String title, String sub, Color c, VoidCallback onTap) => Expanded(
          child: Pressable(
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  tapFeedback();
                  onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Column(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
                      ),
                      child: Icon(icon, color: Colors.white, size: 24),
                    ),
                    const SizedBox(height: 8),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  ]),
                ),
              ),
            ),
          ),
        );
    Widget orderCard(DbRow o) {
      final isNew = o['status'] == 'pending';
      final st = o['status'] as String;
      return Container(
        margin: const EdgeInsets.only(top: 10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 3))],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _push(CommerceOrderDetailScreen(order: o, merchant: true)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text('${(o['customer_name'] as String?) ?? tr('client')}  #${o['number'] ?? ''}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.text)),
                ),
                Text('${_dt(o['total'])} ${tr('tnd')}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: blue)),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Text(tr(o['fulfillment'] == 'delivery' ? 'dash_delivery' : 'dash_pickup'),
                    style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                if (!isNew) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: blue.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(6)),
                    child: Text(tr('commerce_order_$st'),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: blue)),
                  ),
                ],
              ]),
              if (isNew) ...[
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => _orderAct(o, 'accept'),
                      child: Text(tr('cm_accept'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.surface,
                        foregroundColor: AppColors.text,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (d) => AlertDialog(
                            content: Text(tr('cm_reject_q')),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
                              FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('cm_reject'))),
                            ],
                          ),
                        );
                        if (ok == true) _orderAct(o, 'reject');
                      },
                      child: Text(tr('cm_reject'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ),
      );
    }

    return ListView(padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom), children: [
      // 1) Panneau bleu : mode client, nom, ventes et commandes du jour
      Container(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 8, 20, 22),
        decoration: const BoxDecoration(
          gradient: brandGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (!ActingShop.i.active) ClientModePill(dark: true, shopName: name, myName: ''),
            const Spacer(),
            _openSwitch(pro),
            IconButton(
              tooltip: tr('sg_page'),
              onPressed: () => _push(const ShopPageScreen()),
              icon: const Icon(Icons.qr_code_2_rounded, color: Colors.white),
            ),
          ]),
          const SizedBox(height: 10),
          Text(helloWord(), style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
          Text(name.isEmpty ? tr('role_pro') : name,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: Colors.white)),
          const SizedBox(height: 16),
          Row(children: [
            kpi(tr('cm_sales_today'), '${_dt(r?['revenue'])} ${tr('tnd')}'),
            const SizedBox(width: 10),
            kpi(tr('dash_orders'), '${((r?['orders'] as num?) ?? 0).toInt()}'),
            const SizedBox(width: 10),
            kpi(tr('dash_waiting'), '${pending.length}'),
          ]),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Peu de produits : rien à commander → on le dit, avec le bouton
          if (_caps.orders && _productCount != null && _productCount! < 5) ...[
            Material(
              color: AppColors.softRed,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _push(const CommerceProductsScreen()),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const Icon(Icons.inventory_2_outlined, color: orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_productCount == 0 ? tr('dash_no_products') : tr('dash_few_products').replaceAll('{n}', '$_productCount'),
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.text)),
                    ),
                    const Icon(Icons.add_circle_rounded, color: orange),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          ProfileCompletionCard(actions: _completionActions),
          // 2) À traiter
          KeyedSubtree(
            key: HomeTourKeys.proTodo,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Container(width: 4, height: 20, decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 8),
                Text(tr('dash_to_handle'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.text)),
                if (_queue.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(10)),
                    child: Text('${_queue.length}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                ],
                const Spacer(),
                if (_queue.isNotEmpty)
                  TextButton(onPressed: widget.onOpenRequests, child: Text(tr('dash_all_orders'))),
              ]),
              if (_queue.isEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded, color: blue),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tr('dash_queue_empty'), style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
                  ]),
                ),
              for (final o in [...pending, ...going].take(4)) orderCard(o),
              if (_pendingBookings > 0)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
                  child: ListTile(
                    onTap: widget.onOpenRequests,
                    leading: const Icon(Icons.event_rounded, color: orange),
                    title: Text('$_pendingBookings ${tr('pending_bookings')}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 18),
          // 3) Deux gros boutons : mes produits, et tout le reste rangé dans « Plus »
          KeyedSubtree(
            key: HomeTourKeys.proTools,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              bigAction(Icons.inventory_2_rounded, tr('cm_my_products'),
                  _productCount == null ? '' : tr('cm_n_products').replaceAll('{n}', _productCount! >= 5 ? '5+' : '$_productCount'),
                  blue, () => _push(const CommerceProductsScreen())),
              const SizedBox(width: 10),
              bigAction(Icons.apps_rounded, tr('dash_more'), tr('dash_more_sub'), ink, () => _openMoreSheet()),
            ]),
          ),
          const SizedBox(height: 16),
          const NotifPrompt(card: true),
          const SubscriptionBanner(),
        ]),
      ),
    ]);
  }

  /// « Plus » : ma boutique, promos et tous les outils dans une seule feuille
  void _openMoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.card,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: SingleChildScrollView(
            child: HomeActionGrid(actions: [
              HomeAction(icon: Icons.storefront_rounded, label: tr('cm_my_shop'), onTap: () {
                Navigator.pop(ctx);
                _push(const MyShopScreen());
              }),
              HomeAction(icon: Icons.local_offer_rounded, label: tr('cm_promo'), onTap: () {
                Navigator.pop(ctx);
                _push(Scaffold(appBar: GlassAppBar(title: Text(tr('my_promos'))), body: const MyPromosTab()));
              }),
              for (final a in _shopActions())
                HomeAction(icon: a.icon, label: a.label, badge: a.badge, onTap: () {
                  Navigator.pop(ctx);
                  a.onTap();
                }),
            ]),
          ),
        ),
      ),
    );
  }

  List<HomeAction> _shopActions() => [
        if (_caps.orders)
          HomeAction(icon: Icons.inventory_2_outlined, label: tr('products_title'), onTap: () => _push(const CommerceProductsScreen())),
        HomeAction(icon: Icons.point_of_sale_rounded, label: tr('sg_counter'), onTap: () => _push(const CounterSaleScreen())),
        HomeAction(icon: Icons.bar_chart_rounded, label: tr('commerce_insights'), onTap: () => _push(const CommerceInsightsScreen())),
        HomeAction(icon: Icons.insights_rounded, label: tr('sg_report'), onTap: () => _push(const DailyReportScreen())),
        HomeAction(icon: Icons.qr_code_2_rounded, label: tr('sg_page'), onTap: () => _push(const ShopPageScreen())),
        if (_caps.bookings)
          HomeAction(icon: Icons.content_cut_rounded, label: tr('my_prestations'), onTap: () => _push(const ServicesScreen())),
        if (_caps.bookings)
          HomeAction(icon: Icons.event_available_outlined, label: tr('cb_settings'), onTap: () => _push(const BookingSettingsScreen())),
        HomeAction(icon: Icons.schedule_rounded, label: tr('my_hours'), onTap: () => _push(const AvailabilityScreen())),
        HomeAction(icon: Icons.receipt_long_outlined, label: tr('sales_invoices'), onTap: () => _push(const CommerceInvoiceScreen())),
        HomeAction(icon: Icons.payments_outlined, label: tr('revenue'), onTap: () => _push(const PaymentsScreen(asPro: true))),
        HomeAction(icon: Icons.manage_search_rounded, label: tr('pa_shop_title'), badge: _openAsks > 0 ? '$_openAsks' : null, onTap: () => _push(const ShopProductAsksScreen())),
        HomeAction(icon: Icons.card_giftcard_rounded, label: tr('rw_merchant_title'), onTap: () => _push(const MerchantRewardsScreen())),
        HomeAction(icon: Icons.favorite_border_rounded, label: tr('sg_winback'), onTap: () => _push(const WinbackScreen())),
      ];

  /// Pro des services : poste de travail (sobre, dense, efficace)
  /// Pro des services : même style que la boutique — panneau bleu, « À traiter », 3 gros boutons, le reste rangé
  Widget _proDashboard(DbRow pro) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D), ink = Color(0xFF0B1F3A);
    final name = ((pro['business_name'] as String?) ?? '').trim();
    String hhmm(Object? iso) {
      final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
      return d == null ? '--:--' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    Widget kpi(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white)),
            ]),
          ),
        );
    Widget bigAction(IconData icon, String title, String sub, Color c, VoidCallback onTap) => Expanded(
          child: Pressable(
            child: Material(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  tapFeedback();
                  onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
                  child: Column(children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.3), blurRadius: 10, offset: const Offset(0, 4))],
                      ),
                      child: Icon(icon, color: Colors.white, size: 24),
                    ),
                    const SizedBox(height: 8),
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppColors.text)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  ]),
                ),
              ),
            ),
          ),
        );
    Widget head(String title, {int? count, String? action, VoidCallback? onAction}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Container(width: 4, height: 20, decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.text)),
            if (count != null && count > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(10)),
                child: Text('$count', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
              ),
            ],
            const Spacer(),
            if (action != null) TextButton(onPressed: onAction, child: Text(action)),
          ]),
        );
    final req = _nextReq?['requests'] as Map?;
    return ListView(padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom), children: [
      // 1) Panneau bleu : mode client, nom, demandes et rendez-vous du jour
      Container(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 8, 20, 22),
        decoration: const BoxDecoration(
          gradient: brandGradient,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (!ActingShop.i.active) ClientModePill.pro(shopName: name),
            const Spacer(),
            GestureDetector(onTap: _coverBusy ? null : _changeCover, child: _avatar(pro, r: 20)),
          ]),
          const SizedBox(height: 10),
          Text(helloWord(), style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
          Text(name.isEmpty ? tr('role_pro') : name,
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: Colors.white)),
          const SizedBox(height: 16),
          KeyedSubtree(
            key: HomeTourKeys.proTodo,
            child: Row(children: [
              kpi(tr('new_requests'), '$_newRequests'),
              const SizedBox(width: 10),
              kpi(tr('dash_today_jobs'), '${_agenda.length}'),
            ]),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProfileCompletionCard(actions: _completionActions),
          // 2) À traiter : la demande la plus récente, avec le bouton Répondre
          head(tr('dash_to_handle'), count: _newRequests, action: _newRequests > 0 ? tr('dash_all_orders') : null, onAction: widget.onOpenRequests),
          if (req == null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, color: blue),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('dash_queue_empty'), style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600))),
              ]),
            )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, 3))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(req['urgency'] == 'urgent' ? 'dash_urgent_request' : 'dash_new_request'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, letterSpacing: 1, color: orange)),
                const SizedBox(height: 6),
                Text('${req['description'] ?? ''}',
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.text)),
                if ((req['locality'] ?? '').toString().isNotEmpty)
                  Text('${req['locality']}', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: widget.onOpenRequests,
                    child: Text(tr('dash_answer'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ]),
            ),
          // 3) Aujourd'hui
          if (_agenda.isNotEmpty) ...[
            const SizedBox(height: 18),
            head(tr('dash_agenda')),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18)),
              child: Column(children: [
                for (var i = 0; i < _agenda.length; i++)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: AppColors.border))),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: blue.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(8)),
                        child: Text(hhmm(_agenda[i]['starts_at']),
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: blue)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${(_agenda[i]['requests'] as Map?)?['description'] ?? tr('dash_booking')}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.text)),
                          if (((_agenda[i]['requests'] as Map?)?['locality'] ?? '').toString().isNotEmpty)
                            Text('${(_agenda[i]['requests'] as Map?)?['locality']}',
                                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ]),
                      ),
                    ]),
                  ),
              ]),
            ),
          ],
          const SizedBox(height: 18),
          // 4) Trois gros boutons
          KeyedSubtree(
            key: HomeTourKeys.proTools,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              bigAction(Icons.handyman_rounded, tr('services'), tr('cm_services_hint'), blue, () => _push(const ServicesScreen())),
              const SizedBox(width: 10),
              bigAction(Icons.calendar_month_rounded, tr('calendar'), tr('cm_calendar_hint'), ink, () => _push(const AvailabilityScreen())),
              const SizedBox(width: 10),
              bigAction(Icons.person_rounded, tr('cm_my_profile'), tr('cm_profile_hint'), orange, () => _push(const MyShopScreen(commerce: false))),
            ]),
          ),
          const SizedBox(height: 14),
          Material(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const RoundedRectangleBorder(),
                leading: const Icon(Icons.apps_rounded, color: blue),
                title: Text(tr('cm_more_tools'), style: const TextStyle(fontWeight: FontWeight.w800)),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                children: [
                  HomeActionGrid(actions: [
                    HomeAction(icon: Icons.payments_outlined, label: tr('revenue'), onTap: () => _push(const PaymentsScreen(asPro: true))),
                    HomeAction(icon: Icons.star_border_rounded, label: tr('reviews'), onTap: () => _push(const ProReviewsScreen())),
                    HomeAction(icon: Icons.local_offer_outlined, label: tr('my_promos'),
                        onTap: () => _push(Scaffold(appBar: GlassAppBar(title: Text(tr('my_promos'))), body: const MyPromosTab()))),
                  ]),
                  ProShortcuts(commerce: false, caps: _caps),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const NotifPrompt(card: true),
          const SubscriptionBanner(),
        ]),
      ),
    ]);
  }

  Widget _tile(
          {required String emoji,
          required String value,
          required String label,
          required bool hot,
          VoidCallback? onTap}) =>
      Expanded(
        child: Pressable(
          child: Material(
            color: hot ? AppColors.accent : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap == null
                  ? null
                  : () {
                      tapFeedback();
                      onTap();
                    },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Icône style Apple (symbole blanc sur carré coloré)
                      Builder(builder: (_) {
                        final m = ArtIcon.lookEmoji(emoji);
                        return m == null
                            ? Text(emoji, style: const TextStyle(fontSize: 26))
                            : IosTile(icon: m.$1, color: m.$2, size: 36);
                      }),
                      const SizedBox(height: 8),
                      if (value.isNotEmpty) ...[
                        Text(value,
                            style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: hot ? AppColors.onAccent : AppColors.text,
                                height: 1)),
                        const SizedBox(height: 4),
                      ],
                      Text(label,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color:
                                  hot ? AppColors.onAccent : AppColors.textSecondary,
                              fontSize: 13)),
                    ]),
              ),
            ),
          ),
        ),
      );

  Future<void> _push(Widget page) async {
    await Navigator.push(context, LenaRoute(builder: (_) => page));
    _load();
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      );

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('error_generic')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _load, child: Text(tr('retry'))),
      ]));
    }
    final pro = _pro;
    if (pro == null) return const Center(child: CircularProgressIndicator());
    final s = pro['status'] as String;
    final editable = s == 'draft' || s == 'correction_requested';
    final note = (pro['review_note'] as String?) ?? '';
    final commerce = pro['account_kind'] == 'commerce';
    // Compte validé : tableau de bord (boutique) ou poste de travail (pro des services)
    if (s == 'approved') {
      return RefreshIndicator(
        onRefresh: _load,
        child: commerce ? _shopDashboard(pro) : _proDashboard(pro),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
          padding: (const EdgeInsets.fromLTRB(20, 4, 20, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
          children: [
            // Petit bonjour au-dessus de la photo du local
            FadeSlideIn(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12, top: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${helloWord()} 👋',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text(tr(commerce ? 'hero_shop_sub' : 'hero_pro_sub'),
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                ]),
              ),
            ),
            // En-tête : la photo du local / du pro en grand, son nom et son statut
            FadeSlideIn(child: _hero(pro, s)),
            const SizedBox(height: 20),
            if (s == 'approved') ...[
              // 1) Ce qui attend une réponse : deux grandes cartes, orange quand quelque chose attend
              _section(tr('todo_now')),
              KeyedSubtree(
                key: HomeTourKeys.proTodo,
                child: commerce
                    ? Row(children: [
                        if (_caps.orders)
                          HomeCountCard(
                              icon: Icons.shopping_bag_rounded,
                              count: _newOrders,
                              label: tr('new_orders'),
                              onTap: widget.onOpenRequests),
                        if (_caps.orders && _caps.bookings) const SizedBox(width: 12),
                        if (_caps.bookings)
                          HomeCountCard(
                              icon: Icons.calendar_month_rounded,
                              count: _pendingBookings,
                              label: tr('pending_bookings'),
                              onTap: widget.onOpenRequests),
                        if (!_caps.any)
                          _tile(
                              emoji: '📞',
                              value: '',
                              label: tr('calls_only'),
                              hot: false,
                              onTap: () => _push(const PublicProfileScreen())),
                      ])
                    : Row(children: [
                        HomeCountCard(
                            icon: Icons.inbox_rounded,
                            count: _newRequests,
                            label: tr('new_requests'),
                            onTap: widget.onOpenRequests),
                        const SizedBox(width: 12),
                        HomeCountCard(
                            icon: Icons.check_circle_rounded,
                            count: _toAnswer,
                            label: tr('accepted_requests'),
                            onTap: widget.onOpenRequests),
                      ]),
              ),
              const SizedBox(height: 24),
              // 2) Mes outils : une grille compacte au lieu d'une longue liste de cartes
              _section(tr('activity')),
              KeyedSubtree(
                key: HomeTourKeys.proTools,
                child: HomeActionGrid(actions: [
                  if (commerce && _caps.orders)
                    HomeAction(emoji: '🛍️', icon: Icons.shopping_bag_rounded, color: IosColors.blue, label: tr('products_title'), onTap: () => _push(const CommerceProductsScreen())),
                  if (!commerce || _caps.bookings)
                    HomeAction(emoji: '✂️', icon: commerce ? Icons.content_cut_rounded : Icons.handyman_rounded, color: IosColors.purple, label: commerce ? tr('my_prestations') : tr('services'), onTap: () => _push(const ServicesScreen())),
                  if (commerce && _caps.bookings)
                    HomeAction(emoji: '📅', icon: Icons.event_available_rounded, color: IosColors.pink, label: tr('cb_settings'), onTap: () => _push(const BookingSettingsScreen())),
                  HomeAction(emoji: '🕘', icon: Icons.schedule_rounded, color: IosColors.orange, label: commerce ? tr('my_hours') : tr('calendar'), onTap: () => _push(const AvailabilityScreen())),
                  if (commerce)
                    HomeAction(emoji: '🧾', icon: Icons.receipt_long_rounded, color: IosColors.brown, label: tr('sales_invoices'), onTap: () => _push(const CommerceInvoiceScreen())),
                  if (commerce)
                    HomeAction(emoji: '📊', icon: Icons.bar_chart_rounded, color: IosColors.indigo, label: tr('commerce_insights'), onTap: () => _push(const CommerceInsightsScreen()))
                  else
                    HomeAction(emoji: '⭐', icon: Icons.star_rounded, color: IosColors.yellow, label: tr('reviews'), onTap: () => _push(const ProReviewsScreen())),
                  HomeAction(emoji: '💰', icon: Icons.payments_rounded, color: IosColors.teal, label: tr('revenue'), onTap: () => _push(const PaymentsScreen(asPro: true))),
                  if (commerce)
                    HomeAction(emoji: '🔎', icon: Icons.search_rounded, color: IosColors.blue, label: tr('pa_shop_title'), badge: _openAsks > 0 ? '$_openAsks' : null, onTap: () => _push(const ShopProductAsksScreen())),
                  if (commerce)
                    HomeAction(emoji: '🎁', icon: Icons.card_giftcard_rounded, color: IosColors.pink, label: tr('rw_merchant_title'), onTap: () => _push(const MerchantRewardsScreen())),
                  // Phase 2 : colis retournés → offres flash ; Phase 1 : conditions du contrat d'achat
                  if (commerce && _returnsOn)
                    HomeAction(emoji: '📦', icon: Icons.assignment_return_rounded, color: IosColors.orange, label: tr('rp_title'), onTap: () => _push(const ReturnedParcelsScreen())),
                  if (commerce && _protectionOn)
                    HomeAction(emoji: '📜', icon: Icons.gavel_rounded, color: IosColors.indigo, label: tr('ag_terms_title'), onTap: () => _push(const CommerceTermsScreen())),
                ]),
              ),
              const SizedBox(height: 22),
              const NotifPrompt(card: true),
              // Mes raccourcis (sous Mon activité) : le petit + ajoute ce que le pro veut (Livraison, Horaires…)
              ProShortcuts(commerce: commerce, caps: _caps),
              const SizedBox(height: 16),
              const SubscriptionBanner(),
              const SizedBox(height: 8),
            ],
            // Le dossier : seulement tant qu'il n'est pas approuvé (ensuite il est dans Profil)
            if (s != 'approved')
            Container(
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: editable ? AppColors.primary : AppColors.border,
                    width: editable ? 1.6 : 1),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Text('🗂️', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(tr('pro_dossier'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16))),
                      StatusBadge(
                          label: tr('status_$s'), color: proStatusColor(s)),
                    ]),
                    const SizedBox(height: 8),
                    Text(tr('status_msg_$s'),
                        style: TextStyle(color: AppColors.textSecondary)),
                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(tr('review_note'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(note),
                    ],
                    if (editable && _left > 0) ...[
                      const SizedBox(height: 10),
                      Text('${tr('items_left')} $_left',
                          style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(height: 14),
                    AppButton(
                        label: editable ? tr('complete_file') : tr('open_file'),
                        secondary: !editable,
                        onPressed: _open),
                  ]),
            ),
          ]),
    );
  }
}

class CommercePoliciesScreen extends StatefulWidget {
  const CommercePoliciesScreen({super.key});

  @override
  State<CommercePoliciesScreen> createState() =>
      _CommercePoliciesScreenState();
}

class _CommercePoliciesScreenState extends State<CommercePoliciesScreen> {
  final _returns = TextEditingController();
  final _delivery = TextEditingController();
  final _cancellation = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _returns.dispose();
    _delivery.dispose();
    _cancellation.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await supabase
          .from('commerce_shop_policies')
          .select()
          .eq('commerce_id', myUid)
          .maybeSingle();
      if (!mounted) return;
      _returns.text = (row?['returns_policy'] as String?) ?? '';
      _delivery.text = (row?['delivery_policy'] as String?) ?? '';
      _cancellation.text = (row?['cancellation_policy'] as String?) ?? '';
      setState(() {
        _loading = false;
        _failed = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('save_commerce_shop_policies', params: {
        'p_returns': _returns.text.trim(),
        'p_delivery': _delivery.text.trim(),
        'p_cancellation': _cancellation.text.trim(),
      });
      if (mounted) showMsg(context, tr('saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _policyField(TextEditingController controller, String label) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          decoration: InputDecoration(
            labelText: label,
            alignLabelWithHint: true,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('merchant_policies'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? Center(
                    child: FilledButton(
                        onPressed: () {
                          setState(() {
                            _loading = true;
                            _failed = false;
                          });
                          _load();
                        },
                        child: Text(tr('retry')))
                  )
                : ListView(
                    padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                    children: [
                      Text(tr('merchant_policies_hint'),
                          style: TextStyle(
                              color: AppColors.textSecondary)),
                      const SizedBox(height: 16),
                      _policyField(_returns, tr('returns_policy')),
                      _policyField(_delivery, tr('delivery_policy')),
                      _policyField(
                          _cancellation, tr('cancellation_policy')),
                      AppButton(
                          label: tr('save'),
                          loading: _busy,
                          onPressed: _save),
                    ],
                  ),
      );
}

/// Petit encadré rouge « à faire maintenant ».
class NextStepBox extends StatelessWidget {
  final String text;
  const NextStepBox({super.key, required this.text});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(Icons.touch_app_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.w800))),
          Icon(Icons.chevron_right_rounded, color: AppColors.primary),
        ]),
      );
}

// P03 à P10 — Dossier : activité, catégories, zones, documents, soumission
class DossierScreen extends StatefulWidget {
  const DossierScreen({super.key});
  @override
  State<DossierScreen> createState() => _DossierScreenState();
}

class _DossierScreenState extends State<DossierScreen> {
  final String _uid = myUid;
  final _biz = TextEditingController();
  final _manager = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _desc = TextEditingController();
  final _addr = TextEditingController();
  DbRow? _pro;
  List<DbRow> _cats = [];
  List<DbRow> _areas = [];
  List<DbRow> _docs = [];
  List<DbRow> _types = [];
  List<DbRow> _reqs = [];
  Set<String> _selCats = {};
  String _type = 'independent';
  String _kind = 'service';
  int? _gov;
  int? _del;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;

  bool get _editable =>
      _pro != null &&
      (_pro!['status'] == 'draft' || _pro!['status'] == 'correction_requested');

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  @override
  void dispose() {
    for (final c in [_biz, _manager, _phone, _email, _desc, _addr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final pro = first
          ? await ensureProRow()
          : await supabase
              .from('professional_profiles')
              .select()
              .eq('user_id', _uid)
              .single();
      final cats = await CatalogRepo.categories();
      final sel = await supabase
          .from('professional_categories')
          .select('category_id')
          .eq('user_id', _uid);
      final areas = await supabase
          .from('professional_areas')
          .select(
              '*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
          .eq('user_id', _uid);
      final docs = await supabase
          .from('professional_documents')
          .select()
          .eq('user_id', _uid);
      final types =
          await supabase.from('document_types').select().order('sort_order');
      final reqs =
          await supabase.from('category_document_requirements').select();
      if (!mounted) return;
      setState(() {
        _pro = pro;
        _cats = cats;
        _selCats = {for (final r in sel) r['category_id'] as String};
        _areas = List<DbRow>.from(areas);
        _docs = List<DbRow>.from(docs);
        _types = List<DbRow>.from(types);
        _reqs = List<DbRow>.from(reqs);
        if (first) {
          _type = pro['activity_type'] as String;
          _kind = (pro['account_kind'] as String?) ?? 'service';
          _biz.text = pro['business_name'] ?? '';
          _manager.text = pro['manager_name'] ?? '';
          _phone.text = pro['phone'] ?? '';
          _email.text = pro['email'] ?? '';
          _desc.text = pro['description'] ?? '';
          _addr.text = pro['address_text'] ?? '';
          _gov = pro['governorate_id'] as int?;
          _del = pro['delegation_id'] as int?;
        }
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _failed = true;
          _loading = false;
        });
    }
  }

  Set<String> get _requiredCodes {
    final s = <String>{
      for (final t in _types)
        if (t['required_by_default'] == true) t['code'] as String
    };
    for (final r in _reqs) {
      if (_selCats.contains(r['category_id']))
        s.add(r['document_code'] as String);
    }
    return s;
  }

  DbRow? _docFor(String code) {
    for (final d in _docs) {
      if (d['type_code'] == code) return d;
    }
    return null;
  }

  void _err() {
    if (mounted) showMsg(context, tr('error_generic'), error: true);
  }

  Future<bool> _saveFields() async {
    final raw = _phone.text.trim();
    final phone = raw.isEmpty ? null : normalizeTnPhone(raw);
    if (raw.isNotEmpty && phone == null) {
      showMsg(context, tr('invalid_phone'), error: true);
      return false;
    }
    String? n(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await supabase.from('professional_profiles').update({
        'activity_type': _type,
        'account_kind': _kind,
        'business_name': n(_biz),
        'manager_name': n(_manager),
        'phone': phone,
        'email': n(_email),
        'description': n(_desc),
        'governorate_id': _gov,
        'delegation_id': _del,
        'address_text': n(_addr),
      }).eq('user_id', _uid);
      return true;
    } catch (_) {
      _err();
      return false;
    }
  }

  Future<void> _saveDraft() async {
    setState(() => _busy = true);
    final ok = await _saveFields();
    if (ok && mounted) showMsg(context, tr('saved'));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleCat(String id, bool on) async {
    try {
      if (on) {
        await supabase
            .from('professional_categories')
            .insert({'user_id': _uid, 'category_id': id});
      } else {
        await supabase
            .from('professional_categories')
            .delete()
            .eq('user_id', _uid)
            .eq('category_id', id);
      }
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _addArea() async {
    int? g;
    int? d;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GeoPicker(
                  requireDelegation: false,
                  onChanged: (gg, dd) {
                    g = gg;
                    d = dd;
                  }),
              AppButton(
                  label: tr('confirm'),
                  onPressed: () => Navigator.pop(ctx, true)),
            ]),
      ),
    );
    if (ok != true || g == null) return;
    try {
      await supabase
          .from('professional_areas')
          .insert({'user_id': _uid, 'governorate_id': g, 'delegation_id': d});
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _removeArea(String id) async {
    try {
      await supabase.from('professional_areas').delete().eq('id', id);
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _upload(String code) async {
    try {
      // PDF, PNG, JPG ou JPEG (photo de la galerie / de l'appareil, ou fichier)
      final doc = await pickDocument(context);
      if (!mounted || doc == null) return;
      final bytes = doc.bytes;
      if (bytes.length > 10 * 1024 * 1024) {
        showMsg(context, tr('file_too_big'), error: true);
        return;
      }
      final ext = doc.ext;
      final mime = doc.mime;
      final f = doc;
      final old = _docFor(code);
      setState(() => _busy = true);
      final light = await shrinkForUpload(bytes, mime);
      final path = '${supabase.auth.currentUser!.id}/$code/${DateTime.now().millisecondsSinceEpoch}.${light.$2 == 'image/jpeg' ? 'jpg' : ext}';
      await supabase.storage.from('pro-documents').uploadBinary(path, light.$1,
          fileOptions: FileOptions(contentType: light.$2));
      await supabase.from('professional_documents').upsert({
        'user_id': _uid,
        'type_code': code,
        'storage_path': path,
        'file_name': f.name,
        'mime_type': light.$2,
        'size_bytes': light.$1.length,
      }, onConflict: 'user_id,type_code');
      if (old != null) {
        try {
          await supabase.storage
              .from('pro-documents')
              .remove([old['storage_path'] as String]);
        } catch (_) {}
      }
      await _load();
    } catch (_) {
      _err();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _missingLabel(String code) {
    if (code.startsWith('doc:')) {
      final c = code.substring(4);
      for (final t in _types) {
        if (t['code'] == c) return nameOf(t);
      }
      return c;
    }
    const keys = {
      'business_name': 'business_name',
      'manager_name': 'manager_name',
      'phone': 'phone',
      'email': 'email',
      'description': 'description',
      'address': 'base_address',
      'categories': 'categories_section',
      'areas': 'areas_section',
    };
    return tr(keys[code] ?? code);
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      if (!await _saveFields()) return;
      final missing = List<String>.from(
          (await supabase.rpc('my_pro_missing_items')) as List);
      if (missing.isNotEmpty) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('missing_title')),
            content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final m in missing) Text('• ${_missingLabel(m)}'),
                ]),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('confirm')))
            ],
          ),
        );
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(tr('submit_confirm')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('cancel'))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('submit_file'))),
          ],
        ),
      );
      if (ok != true) return;
      await supabase
          .from('professional_profiles')
          .update({'status': 'pending'}).eq('user_id', _uid);
      if (mounted) {
        showMsg(context, tr('submitted'));
        Navigator.pop(context);
      }
    } catch (_) {
      _err();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Carte de choix : prestataire de services ou commerçant.
  Widget _kindCard(String kind, String emoji, String title, String sub) {
    final sel = _kind == kind;
    return Pressable(
      child: Material(
        color: sel ? AppColors.soft : AppColors.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: !_editable || sel
              ? null
              : () async {
                  tapFeedback();
                  // Les catégories de l'autre type ne correspondent plus : on les retire
                  for (final c in _cats) {
                    if (_selCats.contains(c['id']) &&
                        (c['kind'] ?? 'service') != kind) {
                      try {
                        await supabase
                            .from('professional_categories')
                            .delete()
                            .eq('user_id', _uid)
                            .eq('category_id', c['id'] as String);
                      } catch (_) {}
                    }
                  }
                  setState(() => _kind = kind);
                  await _saveFields();
                  await _load();
                },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: sel ? AppColors.primary : AppColors.border,
                  width: sel ? 2 : 1),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(emoji, style: const TextStyle(fontSize: 26)),
                const Spacer(),
                if (sel)
                  Icon(Icons.check_circle_rounded,
                      color: AppColors.primary),
              ]),
              const SizedBox(height: 8),
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text(sub,
                  style: TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
      );

  Widget _docTile(DbRow t) {
    final code = t['code'] as String;
    final doc = _docFor(code);
    final required = _requiredCodes.contains(code);
    final status = doc?['status'] as String?;
    final note = (doc?['review_note'] as String?) ?? '';
    return Card(
      elevation: 0,
      color: AppColors.card,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: AppColors.border)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(nameOf(t),
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            StatusBadge(
                label: required ? tr('doc_required') : tr('doc_optional'),
                color: required ? AppColors.primary : AppColors.textSecondary),
          ]),
          if (doc != null) ...[
            const SizedBox(height: 6),
            Text(doc['file_name'] ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: StatusBadge(
                label: status == 'accepted'
                    ? tr('doc_accepted')
                    : (status == 'rejected'
                        ? tr('doc_rejected')
                        : tr('doc_sent')),
                color: status == 'accepted'
                    ? AppColors.green
                    : (status == 'rejected'
                        ? AppColors.error
                        : AppColors.warning),
              ),
            ),
            if (note.isNotEmpty)
              Text(note,
                  style: const TextStyle(color: AppColors.error, fontSize: 12)),
            // Date d'expiration : Houmti prévient 30 jours avant
            TextButton.icon(
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: () => _setExpiry(doc),
              icon: const Icon(Icons.calendar_month_rounded, size: 18),
              label: Text(doc['expires_at'] == null
                  ? tr('doc_expiry_add')
                  : '${tr('doc_expires')} ${fmtShortDate(doc['expires_at'] as String)}'),
            ),
          ],
          if (_editable) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _upload(code),
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(doc == null ? tr('upload') : tr('replace')),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _setExpiry(DbRow doc) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse('${doc['expires_at']}') ?? now.add(const Duration(days: 365)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
    );
    if (picked == null) return;
    final iso = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    try {
      await supabase.rpc('set_document_expiry', params: {'p_doc': doc['id'], 'p_date': iso});
      if (!mounted) return;
      setState(() => doc['expires_at'] = iso);
      showMsg(context, tr('doc_expiry_saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('pro_dossier')));
    if (_failed) {
      return Scaffold(
          appBar: bar,
          body: Center(
              child: FilledButton(
                  onPressed: () => _load(first: _pro == null),
                  child: Text(tr('retry')))));
    }
    if (_loading)
      return Scaffold(
          appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final s = _pro!['status'] as String;
    final note = (_pro!['review_note'] as String?) ?? '';
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          Row(children: [
            StatusBadge(label: tr('status_$s'), color: proStatusColor(s)),
            if (_busy) ...[
              const SizedBox(width: 12),
              const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
            ],
          ]),
          const SizedBox(height: 8),
          Text(tr('status_msg_$s')),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('review_note'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(note),
          ],
          _section(tr('kind_section')),
          Row(children: [
            Expanded(
                child: _kindCard('service', '🛠️', tr('i_am_service'),
                    tr('kind_service_sub'))),
            const SizedBox(width: 10),
            Expanded(
                child: _kindCard('commerce', '🏪', tr('i_am_commerce'),
                    tr('kind_commerce_sub'))),
          ]),
          _section(tr('activity_section')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                  value: 'independent', label: Text(tr('independent'))),
              ButtonSegment(value: 'company', label: Text(tr('company'))),
            ],
            selected: {_type},
            onSelectionChanged:
                _editable ? (v) => setState(() => _type = v.first) : null,
          ),
          const SizedBox(height: 14),
          AppField(
              controller: _biz, label: tr('business_name'), enabled: _editable),
          AppField(
              controller: _manager,
              label: tr('manager_name'),
              enabled: _editable),
          AppField(
              controller: _phone,
              label: tr('phone'),
              keyboard: TextInputType.phone,
              enabled: _editable),
          AppField(
              controller: _email,
              label: tr('email'),
              keyboard: TextInputType.emailAddress,
              enabled: _editable),
          AppField(
              controller: _desc,
              label: tr('description'),
              maxLines: 4,
              enabled: _editable),
          _section(tr('base_address')),
          IgnorePointer(
            ignoring: !_editable,
            child: GeoPicker(
                governorateId: _gov,
                delegationId: _del,
                requireDelegation: false,
                onChanged: (g, d) {
                  _gov = g;
                  _del = d;
                }),
          ),
          AppField(
              controller: _addr, label: tr('address_text'), enabled: _editable),
          _section(tr('categories_section')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c
                in _cats.where((c) => (c['kind'] ?? 'service') == _kind))
              FilterChip(
                label: Text(nameOf(c)),
                selected: _selCats.contains(c['id']),
                onSelected:
                    _editable ? (v) => _toggleCat(c['id'] as String, v) : null,
              ),
          ]),
          _section(tr('areas_section')),
          for (final a in _areas)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const ArtIcon(Icons.place_outlined),
              title: Text(a['delegations'] == null
                  ? '${nameOf(Map<String, dynamic>.from(a['governorates'] as Map))} (${tr('whole_governorate')})'
                  : '${nameOf(Map<String, dynamic>.from(a['delegations'] as Map))}, ${nameOf(Map<String, dynamic>.from(a['governorates'] as Map))}'),
              trailing: _editable
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _removeArea(a['id'] as String))
                  : null,
            ),
          if (_editable)
            TextButton.icon(
                onPressed: _addArea,
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(tr('add_area'))),
          _section(tr('documents_section')),
          Text(tr('file_type'),
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          for (final t in _types) ...[_docTile(t), const SizedBox(height: 8)],
          if (_editable) ...[
            const SizedBox(height: 16),
            AppButton(
                label: tr('save_draft'),
                secondary: true,
                loading: _busy,
                onPressed: _saveDraft),
            const SizedBox(height: 12),
            AppButton(
                label: tr('submit_file'), loading: _busy, onPressed: _submit),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}


/// Profil du pro / commerçant : TOUS les réglages au même endroit.
class ProSettingsSection extends StatefulWidget {
  const ProSettingsSection({super.key});
  @override
  State<ProSettingsSection> createState() => _ProSettingsSectionState();
}

class _ProSettingsSectionState extends State<ProSettingsSection> {
  DbRow? _pro;
  CommerceCaps _caps = const CommerceCaps();
  bool _deliveryOn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ensureProRow();
      final caps = p['account_kind'] == 'commerce'
          ? await CommerceCaps.mine()
          : const CommerceCaps();
      bool? delivery;
      if (p['account_kind'] == 'commerce') {
        try {
          final d = await supabase
              .from('commerce_delivery_settings')
              .select('enabled')
              .eq('commerce_id', p['user_id'])
              .maybeSingle();
          delivery = d?['enabled'] == true;
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _pro = p;
          _caps = caps;
          _deliveryOn = delivery ?? false;
        });
      }
    } catch (_) {}
  }

  Widget _group(String title, List<Widget> items) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColors.textSecondary)),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 56),
                items[i],
              ]
            ]),
          ),
        ]),
      );

  Widget _item(IconData icon, String label, Widget page, {Widget? status}) => ListTile(
        leading: ArtIcon(icon, size: 40),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (status != null) status,
          const Icon(Icons.chevron_right_rounded),
        ]),
        onTap: () async {
          tapFeedback();
          await Navigator.push(context, LenaRoute(builder: (_) => page));
          if (status != null) _load();
        },
      );

  @override
  Widget build(BuildContext context) {
    final pro = _pro;
    if (pro == null) return const SizedBox.shrink();
    final commerce = pro['account_kind'] == 'commerce';
    final approved = pro['status'] == 'approved';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _group(tr('settings_listing'), [
        if (approved)
          _item(Icons.badge_outlined, tr('public_profile'),
              const PublicProfileScreen()),
        _item(Icons.photo_library_outlined, tr('my_photos'),
            const PortfolioScreen()),
        _item(Icons.place_outlined, tr('my_position'),
            const PositionPickerScreen()),
        _item(Icons.schedule_outlined, tr('my_hours'),
            const AvailabilityScreen()),
        if (approved && !commerce)
          _item(Icons.map_outlined, tr('areas_section'), const ZonesScreen()),
        _item(Icons.folder_open_outlined, tr('pro_dossier'),
            const DossierScreen()),
      ]),
      if (approved && commerce)
        _group(tr('settings_shop'), [
          if (_caps.bookings)
            _item(Icons.content_cut_outlined, tr('my_prestations'),
                const ServicesScreen()),
          if (_caps.bookings)
            _item(Icons.event_available_outlined, tr('cb_settings'),
                const BookingSettingsScreen()),
          if (_caps.delivery)
            _item(Icons.local_shipping_outlined, tr('delivery_settings'),
                const CommerceDeliverySettingsScreen(),
                status: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (_deliveryOn ? AppColors.green : AppColors.textSecondary).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(_deliveryOn ? tr('delivery_on') : tr('delivery_off'),
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: _deliveryOn ? AppColors.green : AppColors.textSecondary)),
                )),
          _item(Icons.card_giftcard_rounded, tr('rw_merchant_title'), const MerchantRewardsScreen()),
          _item(Icons.help_outline_rounded, tr('pa_shop_title'), const ShopProductAsksScreen()),
          _item(Icons.rule_outlined, tr('merchant_policies'),
              const CommercePoliciesScreen()),
        ]),
      if (approved)
        _group(tr('settings_subscription'), [
          _item(Icons.workspace_premium_outlined, tr('subscription'),
              const SubscriptionScreen()),
          _item(Icons.payments_outlined, tr('revenue'),
              const PaymentsScreen(asPro: true)),
        ]),
    ]);
  }
}

/// « 31/12/2027 » à partir d'une date ISO.
String fmtShortDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}


/// « Ma boutique » : tout ce qui se règle sur la boutique, en une liste simple
/// (photo et description, photos, horaires, position, livraison, page publique et affiche).
class MyShopScreen extends StatelessWidget {
  final bool commerce;
  const MyShopScreen({super.key, this.commerce = true});

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D), ink = Color(0xFF0B1F3A);
    Widget row(IconData icon, Color c, String title, String sub, Widget page) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                tapFeedback();
                Navigator.push(context, LenaRoute(builder: (_) => page));
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, color: Colors.white),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: AppColors.text)),
                      Text(sub, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                ]),
              ),
            ),
          ),
        );
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr(commerce ? 'cm_my_shop' : 'cm_my_profile'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 28),
        children: [
          row(Icons.photo_camera_rounded, blue, tr('ms_photo'), tr('ms_photo_sub'), const PublicProfileScreen()),
          row(Icons.schedule_rounded, orange, tr('my_hours'), tr('ms_hours_sub'), const AvailabilityScreen()),
          row(Icons.photo_library_rounded, ink, tr('my_photos'), tr('ms_photos_sub'), const PortfolioScreen()),
          row(Icons.place_rounded, blue, tr('my_position'), tr('ms_position_sub'), const PositionPickerScreen()),
          row(Icons.public_rounded, orange, tr('areas_section'), tr('ms_zones_sub2'), const ZonesScreen()),
          if (commerce) ...[
            row(Icons.two_wheeler_rounded, blue, tr('delivery_settings'), tr('ms_delivery_sub'), const CommerceDeliverySettingsScreen()),
            row(Icons.qr_code_2_rounded, ink, tr('sg_page'), tr('ms_page_sub'), const ShopPageScreen()),
            row(Icons.groups_2_rounded, orange, tr('team_title'), tr('team_tile_sub'), const TeamScreen()),
            row(Icons.receipt_long_rounded, blue, tr('sales_invoices'), tr('ms_invoices_sub'), const CommerceInvoiceScreen()),
            row(Icons.point_of_sale_rounded, ink, tr('sg_counter'), tr('ms_counter_sub'), const CounterSaleScreen()),
          ],
        ],
      ),
    );
  }
}
