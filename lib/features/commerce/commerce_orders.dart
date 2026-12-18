import '../protection/protection.dart' show ClientReliabilityCard, askOrderRefused, AgreementButton, ProtectionFeature;
import '../guest/visitor.dart' show GuestMode, GuestPrefs, isGuestSession, ensureGuestSession, AccountNeededPage, showGuestOrderDone, GuestBadge;
import '../auth/terms_screen.dart' show TermsOfUseScreen;
import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'order_issue.dart';
import '../../core/acting_shop.dart';
import '../calls/calls.dart' show FreeCallButton, InAppMessageButton;
import 'package:latlong2/latlong.dart' show Distance, LatLng, LengthUnit;
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import '../../core/cart.dart';
import '../../core/config.dart';
import '../../core/contact.dart' show callPhone, shareText, houmtiSiteUrl;
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/online_pay.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart' show pickAndUploadProPhoto;
import '../chat/chat_repo.dart';
import '../chat/chat_screens.dart' show ChatPhoto, BlockMenuButton;
import 'commerce_products.dart' show InvoiceDocumentScreen, availabilityColor;
import '../../core/art.dart';
import '../../core/image_shrink.dart';
import '../../core/glass.dart';
import 'group_recurring.dart';
import '../drivers/delivery_extras.dart' show DeliveryZoneScreen, ZonePreview, loadDeliveryZone, CommerceDriverCashScreen;
import '../plus/quartier_plus.dart' show OrderExtrasValue, OrderExtrasForm, OrderExtrasInfo, saveOrderExtras, applyHappyHour, happyHourPercent;
import '../drivers/drivers.dart' show DriversScreen, DeliveryDetailScreen, DeliveryChatScreen, MapPointPicker;

String _orderMoney(num value) => '${value.toStringAsFixed(3)} ${tr('tnd')}';

String _orderDate(dynamic value) {
  final date = DateTime.tryParse('$value')?.toLocal();
  if (date == null) return '';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

String _orderStatus(String status) => tr('commerce_order_$status');

class CommerceCheckoutScreen extends StatefulWidget implements AccountOnly {
  // Mode invité allumé : on commande sans compte (session invité créée au passage)
  @override
  String? get accountReason => GuestMode.enabled ? null : 'acc_why_order';

  final String commerceId;
  final List<Map<String, dynamic>> initialItems;

  /// Commande de groupe : code du groupe à rattacher après la commande.
  final String? groupCode;
  const CommerceCheckoutScreen({
    super.key,
    required this.commerceId,
    this.initialItems = const [],
    this.groupCode,
  });

  @override
  State<CommerceCheckoutScreen> createState() => _CommerceCheckoutScreenState();
}

class _CommerceCheckoutScreenState extends State<CommerceCheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _coupon = TextEditingController();
  final _pointsController = TextEditingController();
  List<Map<String, dynamic>> _products = [];
  Map<String, dynamic> _store = {};
  final Map<String, int> _quantities = {};
  String _fulfillment = 'pickup';
  String? _zone;
  String? _appliedCode;
  num _discount = 0;
  int _points = 0;
  int _pointsToRedeem = 0;
  Map<String, dynamic> _loyaltyProfile = {};
  bool _loading = true;
  bool _failed = false;
  bool _couponBusy = false;
  bool _saving = false;
  bool _onlineOn = false;
  bool _payOnline = false;

  /// Cadeau + heure souhaitée (précommande / iftar)
  final _extras = OrderExtrasValue();

  /// Position exacte de livraison + zone dessinée par la boutique (si elle en a une)
  LatLng? _point;
  List<LatLng>? _area;
  bool? _pointInside;

  /// Visiteur sans compte : on ouvre la session invité, puis on charge la commande
  bool _guestFailed = false;
  Future<void> _start() async {
    if (supabase.auth.currentSession == null) {
      final ok = await ensureGuestSession();
      if (!ok) {
        if (mounted) setState(() {
          _loading = false;
          _guestFailed = true;
        });
        return;
      }
    }
    _load();
    _loadAddresses();
  }

  /// Mes adresses enregistrées : une puce chacune (Maison · Travail · + Nouvelle)
  List<Map<String, dynamic>> _myAddresses = [];
  String? _addrId;
  bool _newAddr = false;

  Future<void> _loadAddresses() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final r = await supabase
          .from('addresses')
          .select('id,label,locality,street,complement,latitude,longitude,is_default')
          .eq('user_id', uid)
          .order('is_default', ascending: false)
          .order('created_at');
      if (!mounted) return;
      setState(() => _myAddresses = [for (final a in r) Map<String, dynamic>.from(a)]);
      if (_myAddresses.isNotEmpty && _address.text.trim().isEmpty) _useAddress(_myAddresses.first);
    } catch (_) {}
  }

  String _addrText(Map<String, dynamic> a) => [a['street'], a['locality'], a['complement']]
      .where((x) => x != null && '$x'.trim().isNotEmpty)
      .join(', ');

  String _addrLabel(Map<String, dynamic> a) {
    final l = '${a['label'] ?? ''}'.trim();
    if (l.isNotEmpty) return l;
    final loc = '${a['locality'] ?? ''}'.trim();
    return loc.isNotEmpty ? loc : tr('addr_home');
  }

  Future<void> _useAddress(Map<String, dynamic> a) async {
    final lat = (a['latitude'] as num?)?.toDouble(), lng = (a['longitude'] as num?)?.toDouble();
    setState(() {
      _addrId = a['id'] as String?;
      _newAddr = false;
      _address.text = _addrText(a);
      if (lat != null && lng != null) _point = LatLng(lat, lng);
    });
    if (lat != null && lng != null && _area != null) {
      try {
        final inside = await supabase.rpc('delivery_zone_check',
            params: {'p_commerce': widget.commerceId, 'p_lat': lat, 'p_lng': lng}) as bool?;
        if (mounted) setState(() => _pointInside = inside);
      } catch (_) {}
    }
  }

  Future<void> _pickPoint() async {
    final p = await Navigator.push<LatLng>(
        context, LenaRoute(builder: (_) => MapPointPicker(title: tr('dz_my_point'), initial: _point)));
    if (p == null || !mounted) return;
    bool? inside;
    if (_area != null) {
      try {
        inside = await supabase.rpc('delivery_zone_check',
            params: {'p_commerce': widget.commerceId, 'p_lat': p.latitude, 'p_lng': p.longitude}) as bool?;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _point = p;
      _pointInside = inside;
    });
    if (inside == false) showMsg(context, tr('dz_outside'), error: true);
  }

  /// Parrainage : mon code à partager + saisir le code d'un ami (100 points chacun)
  Widget _referralCard() {
    final code = '${_loyaltyProfile['referral_code']}';
    final shop = '${_store['business_name'] ?? ''}';
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.card_giftcard_rounded, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('ref_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 4),
          Text(tr('ref_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: SelectableText(code,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 3)),
            ),
            IconButton(
              tooltip: tr('ref_share'),
              icon: const Icon(Icons.share_rounded),
              onPressed: () => shareText(context,
                  tr('ref_share_text').replaceAll('{code}', code).replaceAll('{shop}', shop).replaceAll('{link}', houmtiSiteUrl)),
            ),
          ]),
          TextButton.icon(
            onPressed: _enterReferral,
            icon: const Icon(Icons.vpn_key_rounded),
            label: Text(tr('ref_enter')),
          ),
        ]),
      ),
    );
  }

  Future<void> _enterReferral() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('ref_enter')),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 12,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 3),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('ref_apply'))),
        ],
      ),
    );
    final v = code?.trim().toUpperCase() ?? '';
    if (v.isEmpty || !mounted) return;
    try {
      final r = '${await supabase.rpc('apply_commerce_referral', params: {'p_commerce': widget.commerceId, 'p_code': v})}';
      if (!mounted) return;
      const known = ['ok', 'invalid', 'self', 'already', 'not_new', 'limit'];
      showMsg(context, tr('ref_${known.contains(r) ? r : 'invalid'}'), error: r != 'ok');
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  void initState() {
    super.initState();
    _start();
    loadDeliveryZone(widget.commerceId).then((z) {
      if (mounted) setState(() => _area = z);
    });
    OnlinePay.enabled(refresh: true).then((v) {
      if (mounted) setState(() => _onlineOn = v);
    });
  }

  @override
  void dispose() {
    _extras.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _coupon.dispose();
    _pointsController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final uid = myUid;
      final results = await Future.wait<dynamic>([
        supabase
            .from('commerce_products')
            .select('id, title, price, stock, image_path, availability')
            .eq('commerce_id', widget.commerceId)
            .eq('is_active', true)
            .order('title'),
        supabase.rpc('commerce_order_info',
            params: {'p_commerce': widget.commerceId}),
        // Points et fidélité : jamais bloquants (si ça échoue, on commande quand même)
        supabase
            .rpc('my_commerce_points',
                params: {'p_commerce': widget.commerceId})
            .then<dynamic>((v) => v, onError: (_) => 0),
        supabase
            .from('profiles')
            .select('first_name, last_name, phone')
            .eq('id', uid)
            .maybeSingle(),
        supabase
            .rpc('my_commerce_loyalty_profile',
                params: {'p_commerce': widget.commerceId})
            .then<dynamic>((v) => v, onError: (_) => null),
      ]);
      if (!mounted) return;
      final profile = results[3] as Map?;
      final loyaltyProfile = results[4] is Map
          ? Map<String, dynamic>.from(results[4] as Map)
          : <String, dynamic>{};
      final products = List<Map<String, dynamic>>.from(results[0] as List);
      if (products.isNotEmpty) {
        final variants = await supabase
            .from('commerce_product_variants')
            .select('id, product_id, name, price, stock')
            .inFilter(
                'product_id', products.map((p) => p['id'] as String).toList())
            .eq('is_active', true)
            .order('name');
        for (final product in products) {
          product['variants'] = List<Map<String, dynamic>>.from(variants)
              .where((v) => v['product_id'] == product['id'])
              .toList();
        }
      } else {
        for (final product in products) {
          product['variants'] = <Map<String, dynamic>>[];
        }
      }
      // Ventes flash en cours : le prix flash remplace le prix normal
      try {
        final flash = await supabase
            .from('flash_offers')
            .select('product_id, flash_price')
            .eq('owner_id', widget.commerceId)
            .gt('ends_at', DateTime.now().toUtc().toIso8601String())
            .not('product_id', 'is', null);
        for (final f in List<Map<String, dynamic>>.from(flash)) {
          for (final product in products) {
            if (product['id'] == f['product_id'] && f['flash_price'] != null) {
              product['normal_price'] = product['price'];
              product['price'] = f['flash_price'];
            }
          }
        }
      } catch (_) {}
      applyHappyHour(products, await happyHourPercent(widget.commerceId));
      if (!mounted) return;
      final stockByOption = <String, int>{};
      for (final product in products) {
        final variants =
            List<Map<String, dynamic>>.from(product['variants'] as List);
        if (variants.isEmpty) {
          stockByOption[product['id'] as String] =
              (product['stock'] as num).toInt();
        } else {
          for (final variant in variants) {
            stockByOption[variant['id'] as String] =
                (variant['stock'] as num).toInt();
          }
        }
      }
      final initialQuantities = <String, int>{};
      for (final item in widget.initialItems) {
        final optionId =
            (item['variant_id'] as String?) ?? item['product_id'] as String?;
        final requested = (item['quantity'] as num?)?.toInt() ?? 0;
        final available = stockByOption[optionId];
        if (optionId != null && available != null && requested > 0) {
          initialQuantities[optionId] =
              requested < available ? requested : available;
        }
      }
      setState(() {
        _products = products;
        _quantities
          ..clear()
          ..addAll(initialQuantities);
        _store = Map<String, dynamic>.from(results[1] as Map);
        _points = (results[2] as num?)?.toInt() ?? 0;
        _loyaltyProfile = loyaltyProfile;
        if (profile != null) {
          _name.text =
              '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'
                  .trim();
          _phone.text = (profile['phone'] as String?) ?? '';
        }
        // Invité : nom et téléphone gardés sur ce téléphone
        if (_name.text.isEmpty || _phone.text.isEmpty) {
          GuestPrefs.load().then((g) {
            if (!mounted) return;
            if (_name.text.isEmpty) _name.text = g.$1;
            if (_phone.text.isEmpty) _phone.text = g.$2;
          });
        }
        final zones = _zones;
        if (zones.isNotEmpty) _zone = zones.first;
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

  List<String> get _zones =>
      List<String>.from((_store['zones'] as List?) ?? const []);

  num get _subtotal => _products.fold<num>(0, (sum, product) {
        final variants =
            List<Map<String, dynamic>>.from(product['variants'] as List);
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

  int get _maxPointsToRedeem {
    final halfSubtotal = (_subtotal * 50).floor();
    final remainingAfterCoupon = ((_subtotal - _discount) * 100).floor();
    final cap = halfSubtotal < remainingAfterCoupon
        ? halfSubtotal
        : remainingAfterCoupon;
    return _points.clamp(0, cap).toInt();
  }

  num get _pointsDiscount =>
      _pointsToRedeem >= 0 && _pointsToRedeem <= _maxPointsToRedeem
          ? _pointsToRedeem / 100
          : 0;

  bool get _lena => _store['lena_delivery'] == true;

  /// Livraison par Lena : 2 DT + 0,5 DT/km (minimum 3 DT) entre la boutique et le point du client ; forfait sinon
  num get _lenaFee {
    final pr = (_store['lena_pricing'] as Map?) ?? const {};
    final flat = (pr['flat'] as num?) ?? (_store['delivery_fee'] as num? ?? 4);
    final la = _store['shop_lat'] as num?, ln = _store['shop_lng'] as num?;
    final pt = _point;
    if (la == null || ln == null || pt == null) return flat;
    final km = const Distance().as(LengthUnit.Meter, LatLng(la.toDouble(), ln.toDouble()), pt) / 1000;
    final v = ((pr['base'] as num?) ?? 2) + ((pr['per_km'] as num?) ?? 0.5) * km;
    final min = (pr['min'] as num?) ?? 3;
    return math.max(min.toDouble(), (v * 10).round() / 10);
  }

  num get _deliveryFee => _fulfillment == 'delivery'
      ? (_lena ? _lenaFee : (_store['delivery_fee'] as num? ?? 0))
      : 0;

  num get _total => _subtotal - _discount - _pointsDiscount + _deliveryFee;

  void _setQuantity(String id, int quantity) {
    // Le panier (en haut de l'app) suit les changements faits ici
    final product = _products.where((p) => p['id'] == id).toList();
    if (product.isNotEmpty) {
      final p = product.first;
      if (quantity <= 0) {
        Cart.i.remove(id);
      } else if (Cart.i.quantityOf(id) == 0) {
        Cart.i.add(
            CartItem(
              commerceId: widget.commerceId,
              commerceName: (_store['business_name'] as String?) ?? '',
              productId: id,
              title: p['title'] as String,
              price: p['price'] as num,
              normalPrice: p['normal_price'] as num?,
              image: p['image_path'] as String?,
            ),
            quantity: quantity);
      } else {
        Cart.i.setQuantity(id, quantity);
      }
    }
    setState(() {
      if (quantity == 0) {
        _quantities.remove(id);
      } else {
        _quantities[id] = quantity;
      }
      _discount = 0;
      _appliedCode = null;
      _coupon.clear();
    });
  }

  List<Map<String, dynamic>> get _orderItems => [
        for (final product in _products)
          if ((product['variants'] as List).isEmpty &&
              (_quantities[product['id'] as String] ?? 0) > 0)
            {
              'product_id': product['id'],
              'quantity': _quantities[product['id'] as String],
            }
          else
            for (final variant
                in List<Map<String, dynamic>>.from(product['variants'] as List))
              if ((_quantities[variant['id'] as String] ?? 0) > 0)
                {
                  'product_id': product['id'],
                  'variant_id': variant['id'],
                  'quantity': _quantities[variant['id'] as String],
                },
      ];

  Future<void> _applyCoupon() async {
    if (_coupon.text.trim().isEmpty || _subtotal <= 0) {
      showMsg(context, tr('coupon_enter_code'), error: true);
      return;
    }
    setState(() => _couponBusy = true);
    try {
      final result = await supabase.rpc('quote_commerce_coupon', params: {
        'p_commerce': widget.commerceId,
        'p_code': _coupon.text.trim(),
        'p_subtotal': _subtotal,
      });
      if (!mounted) return;
      setState(() {
        _appliedCode = result['code'] as String;
        _discount = result['discount'] as num;
      });
      showMsg(context, tr('coupon_applied'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _couponBusy = false);
    }
  }

  Future<void> _placeOrder() async {
    if (!_form.currentState!.validate()) return;
    if (_coupon.text.trim().isNotEmpty && _appliedCode == null) {
      showMsg(context, tr('coupon_apply_first'), error: true);
      return;
    }
    final items = _orderItems;
    if (items.isEmpty) {
      showMsg(context, tr('cart_empty'), error: true);
      return;
    }
    if (_pointsToRedeem < 0 || _pointsToRedeem > _maxPointsToRedeem) {
      showMsg(context, tr('loyalty_invalid_redemption'), error: true);
      return;
    }
    if (_fulfillment == 'delivery' &&
        _subtotal < (_store['minimum_order'] as num? ?? 0)) {
      showMsg(context, tr('delivery_minimum_error'), error: true);
      return;
    }
    // Livraison Lena payée en espèces : le livreur avance l'argent à la boutique, donc un plafond
    final cap = ((_store['lena_pricing'] as Map?)?['cash_cap'] as num?) ?? 100;
    if (_fulfillment == 'delivery' && _lena && !_payOnline && _subtotal > cap) {
      showMsg(context, tr('lena_cash_cap').replaceAll('{cap}', _orderMoney(cap)), error: true);
      return;
    }
    if (_fulfillment == 'delivery' && _area != null && (_point == null || _pointInside == false)) {
      showMsg(context, _point == null ? tr('dz_place_required') : tr('dz_outside'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      // Invité : il accepte les conditions en commandant (version enregistrée)
      if (isGuestSession) {
        await supabase.rpc('accept_terms', params: {'p_version': '2026-11-v1'});
      }
      final orderId = await supabase.rpc('create_commerce_order', params: {
        'p_commerce': widget.commerceId,
        'p_fulfillment': _fulfillment,
        'p_delivery_zone': _fulfillment == 'delivery' ? _zone : null,
        'p_delivery_address':
            _fulfillment == 'delivery' ? _address.text.trim() : null,
        'p_customer_name': _name.text.trim(),
        'p_customer_phone': _phone.text.trim(),
        'p_items': items,
        'p_coupon_code': _appliedCode,
        'p_points_to_redeem': _pointsToRedeem,
      });
      if (orderId is String && _fulfillment == 'delivery' && _point != null) {
        try {
          await supabase.rpc('commerce_order_set_location',
              params: {'p_order': orderId, 'p_lat': _point!.latitude, 'p_lng': _point!.longitude});
        } catch (_) {}
      }
      if (orderId is String && !_extras.isEmpty) {
        if (_extras.gift && _fulfillment != 'delivery') _extras.gift = false;
        try {
          await saveOrderExtras(orderId, _extras);
        } catch (e) {
          if (mounted) showMsg(context, proErrMsg(e), error: true);
        }
      }
      if (_payOnline && orderId is String) {
        try {
          await supabase.rpc('commerce_order_set_payment',
              params: {'p_order': orderId, 'p_method': 'online'});
        } catch (_) {}
      }
      final group = widget.groupCode;
      if (group != null && orderId is String) {
        try {
          await supabase.rpc('group_order_attach',
              params: {'p_code': group, 'p_order': orderId});
        } catch (_) {}
      }
      Cart.i.clearCommerce(widget.commerceId);
      if (isGuestSession) {
        await GuestPrefs.save(_name.text.trim(), _phone.text.trim());
      }
      if (!mounted) return;
      if (_payOnline) showMsg(context, tr('pay_online_after_accept'));
      // Invité : numéro de la commande + une seule fois « Créez un compte… » (facile à ignorer)
      if (isGuestSession && orderId is String && widget.groupCode == null) {
        await showGuestOrderDone(context, orderId);
        if (!mounted) return;
      }
      if (group != null) {
        showMsg(context, tr('go_placed'));
        Navigator.pop(context);
        return;
      }
      Navigator.pushReplacement(
          context,
          LenaRoute(
              builder: (_) => const CommerceOrdersScreen(merchant: false)));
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
          appBar: GlassAppBar(title: Text(tr('checkout_title'))),
          body: const Center(child: CircularProgressIndicator()));
    }
    if (_guestFailed) {
      // Connexion invité impossible (hors ligne ou pas encore ouverte) : on garde le panier
      return Scaffold(
          appBar: GlassAppBar(title: Text(tr('checkout_title'))),
          body: const AccountNeededPage(reasonKey: 'guest_start_failed'));
    }
    if (_failed) {
      return Scaffold(
          appBar: GlassAppBar(title: Text(tr('checkout_title'))),
          body: Center(
              child: FilledButton(
                  onPressed: () {
                    setState(() => _loading = true);
                    _load();
                  },
                  child: Text(tr('retry')))));
    }
    final canDeliver = _store['delivery_enabled'] == true;
    // Une carte blanche par étape : panier, réception, paiement ; le reste est rangé dans « Plus d'options »
    Widget section(String title, List<Widget> children) => Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: const Color(0xFF0B1F3A).withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 4))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 4, height: 18, decoration: BoxDecoration(color: const Color(0xFFF2551D), borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5))),
            ]),
            const SizedBox(height: 10),
            ...children,
          ]),
        );
    return Scaffold(
      appBar: GlassAppBar(title: Text(_store['business_name'] as String? ?? tr('checkout_title'))),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Invité : les conditions, avec un lien
          if (isGuestSession)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: InkWell(
                onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const TermsOfUseScreen())),
                child: Text(tr('guest_terms_line'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, decoration: TextDecoration.underline)),
              ),
            ),
          SizedBox(
            height: 54,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1565D8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              onPressed: _saving ? null : _placeOrder,
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Row(children: [
                      Text(tr('place_order')),
                      const Spacer(),
                      Text(_orderMoney(_total)),
                    ]),
            ),
          ),
          ]),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 24),
          children: [
            // 1) Mon panier
            section(tr('cart_title'), [
            if (_products.isEmpty)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(tr('no_products_public')))
            else
            ...[
              for (final product in _products.where((p) => (_quantities[p['id'] as String] ?? 0) > 0))
                _CartProductRow(
                  product: product,
                  quantities: _quantities,
                  onChanged: _setQuantity,
                ),
              if (_products.any((p) => (_quantities[p['id'] as String] ?? 0) == 0))
                Card(
                  child: ExpansionTile(
                    initiallyExpanded: _quantities.isEmpty,
                    leading: const ArtIcon(Icons.add_shopping_cart_rounded),
                    title: Text(tr('cart_add_more'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    childrenPadding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                    children: [
                      for (final product in _products.where((p) => (_quantities[p['id'] as String] ?? 0) == 0))
                        _CartProductRow(
                          product: product,
                          quantities: _quantities,
                          onChanged: _setQuantity,
                        ),
                    ],
                  ),
                ),
            ],
            ]),
            // 2) Comment je le reçois
            section(tr('fulfillment_method'), [
            Row(children: [
              _ChoiceCard(
                icon: Icons.storefront_rounded,
                title: tr('pickup'),
                subtitle: tr('pickup_sub'),
                selected: _fulfillment == 'pickup',
                onTap: () => setState(() => _fulfillment = 'pickup'),
              ),
              const SizedBox(width: 10),
              _ChoiceCard(
                icon: Icons.delivery_dining_rounded,
                title: _lena ? tr('lena_delivery') : tr('delivery'),
                subtitle: !canDeliver
                    ? tr('delivery_unavailable')
                    : _lena
                        ? '${_point == null ? '~' : ''}${_orderMoney(_lenaFee)}'
                        : '${tr('delivery_fee')}: ${_orderMoney(_store['delivery_fee'] as num? ?? 0)}',
                selected: _fulfillment == 'delivery',
                enabled: canDeliver,
                onTap: () => setState(() {
                  _fulfillment = 'delivery';
                  _zone ??= _zones.isEmpty ? null : _zones.first;
                }),
              ),
            ]),
            if (_fulfillment == 'delivery' && _lena) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.softRed, borderRadius: BorderRadius.circular(14)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.two_wheeler_rounded, color: AppColors.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        _payOnline
                            ? tr('lena_delivery_online')
                            : tr('lena_delivery_cash').replaceAll('{total}', _orderMoney(_total)),
                        style: TextStyle(fontSize: 13, color: AppColors.text, height: 1.35)),
                  ),
                ]),
              ),
            ],
            if (_fulfillment == 'delivery') ...[
              if (_zones.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _zone,
                decoration: InputDecoration(labelText: tr('delivery_zone')),
                items: [
                  for (final zone in _zones)
                    DropdownMenuItem(value: zone, child: Text(zone)),
                ],
                onChanged: (value) => setState(() => _zone = value),
                validator: (value) => value == null ? tr('required') : null,
              ),
              if (_zones.isNotEmpty) const SizedBox(height: 8),
              if (_myAddresses.isNotEmpty) ...[
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in _myAddresses)
                    ChoiceChip(
                      avatar: Icon(
                          _addrLabel(a).toLowerCase().contains('trav') || _addrLabel(a).contains('خدم')
                              ? Icons.work_rounded
                              : Icons.home_rounded,
                          size: 18),
                      label: Text(_addrLabel(a), style: const TextStyle(fontWeight: FontWeight.w800)),
                      selected: !_newAddr && _addrId == a['id'],
                      onSelected: (_) => _useAddress(a),
                    ),
                  ChoiceChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: Text(tr('addr_new'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    selected: _newAddr,
                    onSelected: (_) => setState(() {
                      _newAddr = true;
                      _addrId = null;
                      _address.clear();
                      _point = null;
                      _pointInside = null;
                    }),
                  ),
                ]),
                const SizedBox(height: 8),
                if (!_newAddr && _address.text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('📍 ${_address.text}', style: TextStyle(color: AppColors.textSecondary)),
                  ),
              ],
              if (_myAddresses.isEmpty || _newAddr)
              TextFormField(
                controller: _address,
                maxLength: 500,
                minLines: 2,
                maxLines: 3,
                decoration: InputDecoration(labelText: tr('delivery_address')),
                validator: (value) => _fulfillment == 'delivery' &&
                        (value == null || value.trim().isEmpty)
                    ? tr('required')
                    : null,
              ),
              if ((_store['minimum_order'] as num? ?? 0) > 0)
                Text(
                    '${tr('delivery_minimum')}: ${_orderMoney(_store['minimum_order'] as num)}',
                    style: TextStyle(color: AppColors.textSecondary)),
              // Position exacte sur la carte (obligatoire si la boutique a dessiné sa zone)
              const SizedBox(height: 8),
              if (_area != null) ...[
                ZonePreview(zone: _area!, point: _point),
                const SizedBox(height: 6),
              ],
              OutlinedButton.icon(
                onPressed: _pickPoint,
                icon: Icon(_point == null ? Icons.add_location_alt_outlined : Icons.check_circle_rounded,
                    color: _pointInside == false ? AppColors.red : null),
                label: Text(_point == null
                    ? (_area != null ? tr('dz_place_required') : tr('dz_place_optional'))
                    : (_pointInside == false ? tr('dz_outside') : tr('dz_placed'))),
              ),
            ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _nameField()),
                const SizedBox(width: 10),
                Expanded(child: _phoneField()),
              ]),
            ]),
            // 3) Paiement
            section(tr('payment_method'), [
            Row(children: [
              _ChoiceCard(
                icon: Icons.payments_rounded,
                title: _fulfillment == 'delivery'
                    ? tr('pay_cash_delivery')
                    : tr('pay_cash_pickup'),
                subtitle: tr('pay_cash_sub'),
                selected: !_payOnline,
                onTap: () => setState(() => _payOnline = false),
              ),
              const SizedBox(width: 10),
              _ChoiceCard(
                icon: Icons.credit_card_rounded,
                title: tr('pay_online'),
                subtitle: _onlineOn ? tr('pay_online_sub') : tr('soon'),
                selected: _payOnline,
                enabled: _onlineOn,
                onTap: () => setState(() => _payOnline = true),
              ),
            ]),
            ]),
            // 4) Plus d'options : fidélité, code promo, cadeau, heure souhaitée
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 6),
                title: Text(tr('dj_more'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(tr('co_more_sub'), style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                children: [
            if (_loyaltyProfile.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    avatar: const Icon(Icons.workspace_premium_outlined,
                        color: AppColors.gold),
                    label: Text(
                        '${tr('loyalty_tier')}: ${tr('loyalty_${_loyaltyProfile['tier']}')}'),
                  ),
                ],
              ),
              if (_loyaltyProfile['referral_code'] != null) _referralCard(),
            ],
            if (_points > 0) ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: Chip(
                        avatar: const Icon(Icons.stars_rounded,
                            color: AppColors.gold),
                        label: Text('${tr('loyalty_balance')}: $_points'))),
                IconButton(
                    tooltip: tr('loyalty_history'),
                    onPressed: () => Navigator.push(
                        context,
                        LenaRoute(
                            builder: (_) => CommercePointsHistoryScreen(
                                commerceId: widget.commerceId))),
                    icon: const Icon(Icons.history_rounded)),
              ]),
              TextField(
                controller: _pointsController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: tr('loyalty_redeem_points'),
                    helperText:
                        '${tr('loyalty_conversion')} · ${tr('loyalty_max_half')} ${_maxPointsToRedeem}'),
                onChanged: (value) => setState(
                    () => _pointsToRedeem = int.tryParse(value.trim()) ?? 0),
              ),
              if (_pointsDiscount > 0)
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                        '${tr('loyalty_discount')}: -${_orderMoney(_pointsDiscount)}',
                        style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w700))),
            ],
            Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 12),
                child: Text(tr('loyalty_earn_hint'),
                    style: TextStyle(
                        color: AppColors.textSecondary, fontSize: 13))),
            OrderExtrasForm(value: _extras, delivery: _fulfillment == 'delivery'),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: _coupon,
                      textCapitalization: TextCapitalization.characters,
                      decoration:
                          InputDecoration(labelText: tr('coupon_code')))),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                  onPressed: _couponBusy ? null : _applyCoupon,
                  icon: _couponBusy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.local_offer_outlined),
                  tooltip: tr('coupon_apply')),
            ]),
            if (_appliedCode != null)
              Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      '${tr('coupon_applied')}: $_appliedCode (-${_orderMoney(_discount)})',
                      style: const TextStyle(color: AppColors.green))),
                ],
              ),
            ),
            const SizedBox(height: 6),
            // Total
            section(tr('invoice_total'), [
            _TotalRow(label: tr('cart_subtotal'), value: _subtotal),
            if (_discount > 0)
              _TotalRow(label: tr('cart_discount'), value: -_discount),
            if (_pointsDiscount > 0)
              _TotalRow(label: tr('loyalty_discount'), value: -_pointsDiscount),
            if (_deliveryFee > 0)
              _TotalRow(label: tr('delivery_fee'), value: _deliveryFee),
            const SizedBox(height: 6),
            _TotalRow(label: tr('invoice_total'), value: _total, bold: true),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _nameField() => TextFormField(
        controller: _name,
        decoration: InputDecoration(labelText: tr('client_name')),
        validator: (value) => (value == null || value.trim().isEmpty) ? tr('required') : null,
      );

  Widget _phoneField() => TextFormField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: tr('client_phone')),
        validator: (value) => (value == null || value.trim().length < 8) ? tr('invalid_phone') : null,
      );
}

class _CartProductRow extends StatelessWidget {
  final Map<String, dynamic> product;
  final Map<String, int> quantities;
  final void Function(String, int) onChanged;
  const _CartProductRow(
      {required this.product,
      required this.quantities,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final variants =
        List<Map<String, dynamic>>.from(product['variants'] as List);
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
    // Houmti Tawa : « Non disponible » = on ne peut pas l'ajouter ; « Stock limité » = affiché en orange
    final state = (product['availability'] as String?) ?? 'available';
    final out = state == 'out';
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(product['title'] as String,
                  style: TextStyle(fontWeight: FontWeight.w700, color: out ? AppColors.textSecondary : AppColors.text)),
            ),
            if (state != 'available')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: availabilityColor(state).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                child: Text(tr('avail_$state'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: availabilityColor(state))),
              ),
          ]),
          for (final option in options)
            Row(children: [
              Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '${option['name'] == null ? '' : '${option['name']} · '}${_orderMoney(option['price'] as num)}',
                        style: TextStyle(
                            color: product['normal_price'] != null ? AppColors.green : AppColors.textSecondary,
                            fontWeight: product['normal_price'] != null ? FontWeight.w900 : FontWeight.w500,
                            fontSize: 13)),
                    if (product['normal_price'] != null && option['name'] == null)
                      TextSpan(
                          text: '  ${_orderMoney(product['normal_price'] as num)}',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough)),
                    if (product['normal_price'] != null && option['name'] == null)
                      const TextSpan(text: '  ⚡', style: TextStyle(fontSize: 12)),
                  ]))),
              IconButton(
                  onPressed: (quantities[option['id'] as String] ?? 0) > 0
                      ? () => onChanged(option['id'] as String,
                          (quantities[option['id'] as String] ?? 0) - 1)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded)),
              Text('${quantities[option['id'] as String] ?? 0}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              IconButton(
                  onPressed: !out && (quantities[option['id'] as String] ?? 0) <
                          (option['stock'] as num).toInt()
                      ? () => onChanged(option['id'] as String,
                          (quantities[option['id'] as String] ?? 0) + 1)
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded)),
            ]),
        ]),
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label;
  final num value;
  final bool bold;
  const _TotalRow(
      {required this.label, required this.value, this.bold = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
                      fontSize: bold ? 18 : 15))),
          Text(_orderMoney(value),
              style: TextStyle(
                  color: value < 0 ? AppColors.green : AppColors.text,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                  fontSize: bold ? 18 : 15)),
        ]),
      );
}

/// Grande carte de choix (retrait / livraison, mode de paiement) : on voit tout de suite ce qui est choisi.
class _ChoiceCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  const _ChoiceCard(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.selected,
      required this.onTap,
      this.enabled = true});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Material(
            color: selected ? AppColors.soft : AppColors.card,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: enabled ? onTap : null,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: selected ? AppColors.accent : AppColors.border,
                      width: selected ? 2 : 1),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(icon, color: AppColors.primary),
                    const Spacer(),
                    Icon(
                        selected
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: selected ? AppColors.accentDark : AppColors.textSecondary,
                        size: 20),
                  ]),
                  const SizedBox(height: 6),
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class CommerceOrdersScreen extends StatefulWidget {
  final bool merchant;

  /// true : affiché dans un onglet (sans barre de titre)
  final bool embedded;
  const CommerceOrdersScreen(
      {super.key, required this.merchant, this.embedded = false});

  @override
  State<CommerceOrdersScreen> createState() => _CommerceOrdersScreenState();
}

bool _finishedOrder(String? s) => s == 'completed' || s == 'cancelled' || s == 'rejected' || s == 'refused';

class _CommerceOrdersScreenState extends State<CommerceOrdersScreen> {
  List<Map<String, dynamic>>? _orders;
  bool _failed = false;
  // Commerçant : 0 = nouvelles, 1 = en cours, 2 = terminées
  int _tab = 0;
  String? _busyId;

  static const _blue = Color(0xFF1565D8), _orange = Color(0xFFF2551D), _ink = Color(0xFF0B1F3A);

  int _groupOf(String s) => s == 'pending' ? 0 : (const {'completed', 'cancelled', 'rejected', 'refused'}.contains(s) ? 2 : 1);

  Future<void> _quick(Map<String, dynamic> o, String action) async {
    if (action == 'reject') {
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
      if (ok != true) return;
    }
    setState(() => _busyId = o['id'] as String);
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
      if (mounted) showMsg(context, '$e'.replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// Carte commande du commerçant : les boutons utiles directement sur la carte
  Widget _merchantCard(Map<String, dynamic> o) {
    final st = o['status'] as String;
    final busy = _busyId == o['id'];
    final (String, String)? next = switch (st) {
      'pending' => ('accept', 'cm_accept'),
      'accepted' || 'preparing' => ('ready', 'oq_ready'),
      'ready' || 'picked_up' || 'on_the_way' => ('complete', 'oq_done'),
      _ => null,
    };
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(o),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('${o['customer_name'] ?? ''}  #${o['number'] ?? ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5, color: AppColors.text)),
              ),
              Text(_orderMoney(o['total'] as num), style: const TextStyle(fontWeight: FontWeight.w900, color: _blue)),
            ]),
            const SizedBox(height: 3),
            Row(children: [
              Icon(o['fulfillment'] == 'delivery' ? Icons.two_wheeler_rounded : Icons.storefront_rounded,
                  size: 15, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text('${_orderStatus(st)} · ${_orderDate(o['created_at'])}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              ),
              if (o['payment_status'] == 'paid')
                Text(tr('payment_paid_short'),
                    style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 12)),
            ]),
            if (next != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: st == 'pending' ? _blue : _ink,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: busy ? null : () => _quick(o, next.$1),
                    child: busy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(tr(next.$2), style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
                if (st == 'pending') ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: busy ? null : () => _quick(o, 'reject'),
                      child: Text(tr('cm_reject'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _merchantBody(List<Map<String, dynamic>> orders) {
    final counts = [0, 0, 0];
    for (final o in orders) {
      counts[_groupOf(o['status'] as String)]++;
    }
    final list = orders.where((o) => _groupOf(o['status'] as String) == _tab).toList();
    const labels = ['oq_new', 'oq_going', 'oq_finished'];
    return Column(children: [
      SizedBox(
        height: 54,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  showCheckmark: false,
                  selected: _tab == i,
                  selectedColor: _blue,
                  labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _tab == i ? Colors.white : AppColors.text),
                  label: Text('${tr(labels[i])}${counts[i] > 0 && i < 2 ? '  ${counts[i]}' : ''}'),
                  onSelected: (_) => setState(() => _tab = i),
                ),
              ),
            TextButton.icon(
              onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const CommerceDriverCashScreen())),
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
              label: Text(tr('cash_shop_title')),
            ),
          ],
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: list.isEmpty
              ? ListView(children: [
                  Padding(
                    padding: const EdgeInsets.all(40),
                    child: Text(tr(_tab == 0 ? 'oq_none_new' : 'no_merchant_orders'),
                        textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                  ),
                ])
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _merchantCard(list[i]),
                ),
        ),
      ),
    ]);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.rpc('my_commerce_orders',
          params: {'p_as': widget.merchant ? 'merchant' : 'client'});
      // Sans les commandes effacées de mon historique (client ou commerçant : chacun le sien)
      final hidden = await ClientHistory.hidden('order');
      if (mounted) {
        setState(() {
          _orders = List<Map<String, dynamic>>.from(data as List)
              .where((o) => !hidden.contains(o['id']))
              .toList();
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _orders = null;
        });
      }
    }
  }

  Future<void> _open(Map<String, dynamic> order) async {
    await Navigator.push(
        context,
        LenaRoute(
            builder: (_) => CommerceOrderDetailScreen(
                order: order, merchant: widget.merchant)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final orders = _orders;
    final Widget body = _failed
          ? Center(
              child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : orders == null
              ? const Center(child: CircularProgressIndicator())
              : orders.isEmpty
                  ? Center(
                      child: Text(
                          widget.merchant
                              ? tr('no_merchant_orders')
                              : tr('no_customer_orders'),
                          style:
                              TextStyle(color: AppColors.textSecondary)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: orders.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          // En haut : « Tout effacer » (client, s'il y a des commandes terminées)
                          if (index == 0) {
                            final anyDone = orders.any((o) => _finishedOrder(o['status'] as String?));
                            if (!anyDone) return const SizedBox.shrink();
                            return ClearHistoryBar(onClear: () async {
                              if (await ClientHistory.clear(context, 'order')) _load();
                            });
                          }
                          final order = orders[index - 1];
                          final canDelete = _finishedOrder(order['status'] as String?);
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                  order['fulfillment'] == 'delivery'
                                      ? Icons.delivery_dining_outlined
                                      : Icons.storefront_outlined,
                                  color: AppColors.primary),
                              title: Row(children: [
                                Flexible(
                                  child: Text(
                                      '${order['number']} · ${widget.merchant ? order['customer_name'] : order['seller_name']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                if (widget.merchant && order['client_is_guest'] == true) ...[
                                  const SizedBox(width: 6),
                                  const GuestBadge(),
                                ],
                              ]),
                              subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${_orderStatus(order['status'] as String)} · ${_orderDate(order['created_at'])}'),
                                    if (order['payment_status'] == 'unpaid' &&
                                        !const {'cancelled', 'rejected'}
                                            .contains(order['status']))
                                      Text(tr('payment_unpaid_short'),
                                          style: const TextStyle(
                                              color: AppColors.error,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12))
                                    else if (order['payment_status'] == 'paid')
                                      Text(tr('payment_paid_short'),
                                          style: const TextStyle(
                                              color: AppColors.green,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12)),
                                  ]),
                              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(_orderMoney(order['total'] as num),
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                                if (canDelete)
                                  HistoryDeleteButton(onPressed: () async {
                                    if (await ClientHistory.hide(context, 'order', order['id'] as String)) _load();
                                  }),
                              ]),
                              onTap: () => _open(order),
                            ),
                          );
                        },
                      ),
                    );
    final Widget content = widget.merchant
        ? (orders == null || _failed ? body : _merchantBody(orders))
        : Column(children: [
            const OrdersShortcutsRow(),
            Expanded(child: body),
          ]);
    if (widget.embedded) return content;
    return Scaffold(
      appBar: GlassAppBar(
          title: Text(widget.merchant
              ? tr('merchant_orders')
              : tr('my_commerce_orders')),
),
      body: content,
    );
  }
}

class CommerceOrderDetailScreen extends StatefulWidget {
  final Map<String, dynamic> order;
  final bool merchant;
  const CommerceOrderDetailScreen(
      {super.key, required this.order, required this.merchant});

  @override
  State<CommerceOrderDetailScreen> createState() =>
      _CommerceOrderDetailScreenState();
}

class _CommerceOrderDetailScreenState extends State<CommerceOrderDetailScreen> {
  late Map<String, dynamic> _order = widget.order;
  Map<String, dynamic>? _supportCase;
  bool _busy = false;
  bool _onlineOn = false;
  /// Course Houmti liée à cette commande (suivi du livreur en direct)
  String? _jobId;

  bool _protectionOn = false;

  Future<void> _reloadOrder() async {
    try {
      final row = await supabase.from('commerce_orders').select().eq('id', _order['id']).maybeSingle();
      if (row != null && mounted) setState(() => _order = Map<String, dynamic>.from(row));
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    ProtectionFeature.protection().then((v) {
      if (mounted) setState(() => _protectionOn = v);
    });
    _loadSupportCase();
    supabase.rpc('order_delivery_job', params: {'p_order': widget.order['id']}).then((r) {
      if (r is String && mounted) setState(() => _jobId = r);
    }).catchError((_) {});
    OnlinePay.enabled().then((v) {
      if (mounted) setState(() => _onlineOn = v);
    });
  }

  Future<void> _loadSupportCase() async {
    try {
      final rows = await supabase
          .from('commerce_support_cases')
          .select()
          .eq('order_id', _order['id'])
          .order('created_at', ascending: false)
          .limit(1);
      if (mounted) {
        setState(() => _supportCase =
            rows.isEmpty ? null : Map<String, dynamic>.from(rows.first));
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _act(String action,
      {String? reason, String? driverName, String? driverPhone}) async {
    setState(() => _busy = true);
    try {
      if (action != '__refresh__') await supabase.rpc('commerce_order_action', params: {
        'p_order': _order['id'],
        'p_action': action,
        'p_reason': reason,
        'p_driver_name': driverName,
        'p_driver_phone': driverPhone,
      });
      final rows = await supabase.rpc('my_commerce_orders',
          params: {'p_as': widget.merchant ? 'merchant' : 'client'});
      final found = (rows as List)
          .whereType<Map>()
          .where((row) => row['id'] == _order['id'])
          .toList();
      if (mounted && found.isNotEmpty) {
        setState(() => _order = Map<String, dynamic>.from(found.first));
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Paiement : rouge tant que ce n'est pas payé, vert quand c'est encaissé
  Widget _paymentBox(String status) {
    final paid = _order['payment_status'] == 'paid';
    final refunded = _order['payment_status'] == 'refunded';
    final method = (_order['payment_method'] as String?) ??
        (_order['fulfillment'] == 'delivery' ? 'cash_on_delivery' : 'cash_on_pickup');
    final closed = status == 'cancelled' || status == 'rejected' || status == 'refused';
    final color = paid
        ? AppColors.green
        : (refunded || closed ? AppColors.textSecondary : AppColors.error);
    final invoiceId = _order['invoice_id'] as String?;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(paid ? Icons.check_circle_rounded : Icons.payments_rounded, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                paid
                    ? tr('payment_paid')
                    : refunded
                        ? tr('payment_refunded')
                        : closed
                            ? tr('payment_none')
                            : '${tr('payment_to_pay')} ${_orderMoney(_order['total'] as num)}',
                style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 15)),
          ),
        ]),
        const SizedBox(height: 4),
        Text('${tr('payment_method')} : ${tr('pm_$method')}',
            style: TextStyle(color: AppColors.textSecondary)),
        if (paid && _order['paid_at'] != null)
          Text('${tr('payment_paid_on')} ${_orderDate(_order['paid_at'])}',
              style: TextStyle(color: AppColors.textSecondary)),
        if (!paid && !closed && !refunded && widget.merchant &&
            status != 'pending') ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy ? null : _markPaid,
            icon: const Icon(Icons.point_of_sale_rounded),
            label: Text(tr('payment_mark_paid')),
          ),
        ],
        if (!paid && !closed && !refunded && !widget.merchant) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _busy || !_onlineOn || status == 'pending' || status == 'completed'
                ? null
                : () => OnlinePay.start(context, kind: 'order', id: _order['id'] as String),
            icon: const Icon(Icons.credit_card_rounded),
            label: Text(_onlineOn ? tr('pay_online_now') : '${tr('pay_online')} · ${tr('soon')}'),
          ),
          const SizedBox(height: 4),
          Text(_onlineOn && status == 'pending' ? tr('pay_online_after_accept') : tr('pay_cash_hint'),
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ],
        if (invoiceId != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _openInvoice(invoiceId),
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(tr('see_invoice')),
          ),
        ],
      ]),
    );
  }

  Future<void> _markPaid() async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('commerce_order_mark_paid', params: {'p_order': _order['id']});
      await _act('__refresh__');
      if (mounted) showMsg(context, tr('payment_marked'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openInvoice(String id) async {
    try {
      final inv = await supabase.from('commerce_invoices').select().eq('id', id).single();
      if (!mounted) return;
      Navigator.push(context,
          LenaRoute(builder: (_) => InvoiceDocumentScreen(invoice: inv)));
    } catch (e) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _startAction(String action) async {
    if (action == 'set_eta') {
      final minutes = TextEditingController(
          text: (_order['estimated_delivery_minutes'] as num?)
                  ?.toInt()
                  .toString() ??
              '');
      final value = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('delivery_eta_set')),
          content: TextField(
            controller: minutes,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr('delivery_eta_minutes')),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(minutes.text.trim());
                if (parsed == null || parsed < 5 || parsed > 1440) {
                  showMsg(ctx, tr('delivery_eta_invalid'), error: true);
                  return;
                }
                Navigator.pop(ctx, parsed);
              },
              child: Text(tr('save')),
            ),
          ],
        ),
      );
      minutes.dispose();
      if (value == null) return;
      setState(() => _busy = true);
      try {
        await supabase.rpc('set_commerce_delivery_eta', params: {
          'p_order': _order['id'],
          'p_minutes': value,
        });
        setState(
            () => _order = {..._order, 'estimated_delivery_minutes': value});
      } catch (e) {
        if (mounted) showMsg(context, proErrMsg(e), error: true);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    if (action == 'cancel' && widget.merchant) {
      final reason = TextEditingController();
      final value = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('order_cancel_title')),
          content: TextField(
              controller: reason,
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              decoration: InputDecoration(labelText: tr('cancel_reason'))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
                onPressed: () {
                  if (reason.text.trim().length < 5) {
                    showMsg(ctx, tr('cancel_reason_invalid'), error: true);
                    return;
                  }
                  Navigator.pop(ctx, reason.text.trim());
                },
                child: Text(tr('save'))),
          ],
        ),
      );
      reason.dispose();
      if (value == null) return;
      await _act(action, reason: value);
      return;
    }
    if (action == 'assign_driver') {
      final name = TextEditingController();
      final phone = TextEditingController();
      final value = await showDialog<Map<String, String>>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('delivery_assign_driver')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                decoration:
                    InputDecoration(labelText: tr('delivery_driver_name'))),
            TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration:
                    InputDecoration(labelText: tr('delivery_driver_phone'))),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty ||
                      phone.text.trim().length < 8) {
                    showMsg(ctx, tr('delivery_driver_invalid'), error: true);
                    return;
                  }
                  Navigator.pop(ctx, {
                    'name': name.text.trim(),
                    'phone': phone.text.trim(),
                  });
                },
                child: Text(tr('save'))),
          ],
        ),
      );
      name.dispose();
      phone.dispose();
      if (value == null) return;
      await _act(action,
          driverName: value['name'], driverPhone: value['phone']);
      return;
    }
    await _act(action);
  }

  Future<void> _rateOrderTarget(String? productId, String label) async {
    final comment = TextEditingController();
    var rating = 5;
    String? photo;
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${tr('rate_order_target')}: $label'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                    5,
                    (index) => IconButton(
                        onPressed: () =>
                            setDialogState(() => rating = index + 1),
                        icon: Icon(
                            index < rating ? Icons.star : Icons.star_border,
                            color: AppColors.gold)))),
            TextField(
                controller: comment,
                maxLength: 1000,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(labelText: tr('comment_opt'))),
            TextButton.icon(
              onPressed: () async {
                final p = await pickAndUploadProPhoto(ctx, 'reviews');
                if (p != null) setDialogState(() => photo = p);
              },
              icon: Icon(photo == null ? Icons.photo_camera_outlined : Icons.check_circle_rounded),
              label: Text(tr(photo == null ? 'review_add_photo' : 'review_photo_ok')),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, {
                      'rating': rating,
                      'comment': comment.text.trim(),
                    }),
                child: Text(tr('send_review'))),
          ],
        ),
      ),
    );
    comment.dispose();
    if (data == null) return;
    setState(() => _busy = true);
    try {
      final rid = await supabase.rpc('submit_commerce_review', params: {
        'p_order': _order['id'],
        'p_product': productId,
        'p_rating': data['rating'],
        'p_comment': data['comment'],
      });
      if (photo != null && rid is String) {
        try {
          await supabase.rpc('set_review_photo', params: {'p_kind': 'shop', 'p_review': rid, 'p_path': photo});
        } catch (_) {}
      }
      if (!mounted) return;
      final reviewed = List<String>.from(
          _order['reviewed_product_ids'] as List? ?? const []);
      if (productId != null) reviewed.add(productId);
      setState(() => _order = {
            ..._order,
            if (productId == null) 'has_shop_review': true,
            'reviewed_product_ids': reviewed,
          });
      showMsg(context, tr('review_thanks'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Map<String, dynamic>> get _items => (_order['items'] as List)
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();

  @override
  Widget build(BuildContext context) {
    final status = _order['status'] as String;
    final actions = widget.merchant
        // Simple : Accepter → Prête → Terminée (3 gestes, livraison comprise)
        ? switch (status) {
            'pending' => ['accept', 'reject'],
            'accepted' || 'preparing' => ['ready', 'cancel'],
            'ready' => ['complete', 'cancel'],
            'picked_up' || 'on_the_way' => ['complete'],
            _ => <String>[],
          }
        : status == 'pending'
            ? ['cancel']
            : <String>[];
    final delivery = _order['fulfillment'] == 'delivery';
    final closed = status == 'cancelled' || status == 'rejected' || status == 'refused';
    final mainActions = actions.where((a) => a != 'cancel' && a != 'reject').toList();
    final dangerActions = actions.where((a) => a == 'cancel' || a == 'reject').toList();
    Widget card(List<Widget> children, {Color? border}) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border ?? AppColors.border, width: border == null ? 1 : 1.6),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
    Widget title(String t, IconData icon) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Icon(icon, size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(t, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.textSecondary)),
          ]),
        );
    final hasDriver = (_order['driver_name'] as String?) != null || _jobId != null;
    final Widget? driverCard = delivery && hasDriver
        ? Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFF0B1F3A), borderRadius: BorderRadius.circular(18)),
                  child: Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Color(0xFF1565D8), shape: BoxShape.circle),
                      child: Text(
                          ((_order['driver_name'] as String?) ?? '?').trim().isEmpty
                              ? '?'
                              : ((_order['driver_name'] as String?) ?? '?').trim().characters.first.toUpperCase(),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((_order['driver_name'] as String?) ?? tr('od_finding_driver'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15.5)),
                        Text(tr('od_driver'), style: const TextStyle(color: Color(0xFFB9C3D3), fontSize: 12.5)),
                      ]),
                    ),
                    if (_jobId != null) ...[
                      InAppMessageButton(
                          onTap: () async => Navigator.push(
                              context,
                              LenaRoute(
                                  builder: (_) => DeliveryChatScreen(
                                      jobId: _jobId!, title: (_order['driver_name'] as String?) ?? tr('od_driver'))))),
                      const SizedBox(width: 6),
                    ],
                    if (_order['driver_id'] != null) ...[
                      FreeCallButton(userId: _order['driver_id'] as String, name: _order['driver_name'] as String?),
                      const SizedBox(width: 6),
                    ],
                    if ((_order['driver_phone'] as String?) != null)
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: const Color(0xFFF2551D)),
                        tooltip: tr('call'),
                        onPressed: () => callPhone(context, _order['driver_phone'] as String?),
                        icon: const Icon(Icons.call_rounded, color: Colors.white),
                      ),
                    if (_jobId != null) ...[
                      const SizedBox(width: 6),
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: const Color(0xFF1565D8)),
                        tooltip: tr('dj_track'),
                        onPressed: () => Navigator.push(
                            context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: _jobId!))),
                        icon: const Icon(Icons.gps_fixed_rounded, color: Colors.white),
                      ),
                    ],
                  ]),
                )
        : null;
    final statusColor = closed
        ? AppColors.error
        : status == 'completed'
            ? AppColors.green
            : status == 'pending'
                ? AppColors.warning
                : AppColors.primary;
    return Scaffold(
      appBar: GlassAppBar(title: Text('${tr('order_details')} ${_order['number'] ?? ''}')),
      body: ListView(
        padding: (const EdgeInsets.fromLTRB(16, 8, 16, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
        children: [
          // 1) Statut + étapes
          card([
            Row(children: [
              Expanded(
                child: Text(_orderStatus(status),
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: statusColor)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(20)),
                child: Text(delivery ? '🛵 ${tr('delivery')}' : '🏪 ${tr('pickup')}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(_orderDate(_order['created_at']), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            if (!closed) ...[
              const SizedBox(height: 14),
              OrderTimeline(status: status, delivery: delivery),
            ],
            if (closed && ((_order['cancellation_reason'] as String?) ?? '').isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${tr('cancel_reason')} : ${_order['cancellation_reason']}'),
            ],
          ], border: status == 'pending' && widget.merchant ? AppColors.warning : null),
          // Client : le livreur (photo, appeler, suivre) juste sous le statut
          if (!widget.merchant && driverCard != null && !closed && status != 'completed')
            Padding(padding: const EdgeInsets.only(bottom: 12), child: driverCard),
          // 2) Ce que le commerçant doit faire maintenant
          if (widget.merchant && mainActions.isNotEmpty)
            card([
              title(tr('order_next_step'), Icons.flag_rounded),
              Text(tr('order_hint_$status'), style: const TextStyle(fontSize: 13.5)),
              const SizedBox(height: 12),
              AppButton(
                label: tr('order_action_${mainActions.first}'),
                icon: Icons.check_rounded,
                loading: _busy,
                onPressed: () => _startAction(mainActions.first),
              ),
              if (mainActions.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final a in mainActions.skip(1))
                    OutlinedButton(
                      onPressed: _busy ? null : () => _startAction(a),
                      child: Text(tr('order_action_$a')),
                    ),
                ]),
              ],
            ], border: AppColors.accent),
          // Contrat d'achat numérique (client et commerçant)
          if (_protectionOn)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AgreementButton(kind: 'commerce', orderId: '${_order['id']}'),
            ),
          // 3) Client et livraison
          card([
            title(widget.merchant ? tr('order_client') : tr('order_shop'), Icons.person_rounded),
            if (widget.merchant) ...[
              Row(children: [
                Flexible(child: Text('${_order['customer_name']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                // Commande sans compte : appeler le numéro pour confirmer si besoin
                if (_order['client_is_guest'] == true) ...[const SizedBox(width: 8), const GuestBadge()],
              ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text('${_order['customer_phone']}')),
                if (_order['client_id'] != null) ...[
                  FreeCallButton(userId: _order['client_id'] as String, name: _order['customer_name'] as String?),
                  const SizedBox(width: 6),
                ],
                IconButton.filledTonal(
                  tooltip: tr('call'),
                  onPressed: () => callPhone(context, _order['customer_phone'] as String?),
                  icon: const Icon(Icons.call_rounded),
                ),
              ]),
              // Fiabilité du client sur toute la plateforme (phase 1)
              ClientReliabilityCard(phone: '${_order['customer_phone'] ?? ''}'),
              // Le client a refusé / n'est jamais venu : compté, et le colis devient un colis retourné
              if (_protectionOn && ((_order['fulfillment'] == 'delivery' && const ['ready', 'picked_up', 'on_the_way'].contains(status)) ||
                  (_order['fulfillment'] == 'pickup' && status == 'ready')))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFFDC2626)),
                    onPressed: () async {
                      if (await askOrderRefused(context, _order)) await _reloadOrder();
                    },
                    icon: const Icon(Icons.person_off_rounded),
                    label: Text(tr(_order['fulfillment'] == 'delivery' ? 'rf_refuse_title' : 'rf_nc_title')),
                  ),
                ),
            ] else
              Row(children: [
                Expanded(
                    child: Text('${_order['seller_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                FreeCallButton(userId: _order['commerce_id'] as String, name: _order['seller_name'] as String?),
              ]),
            OrderExtrasInfo(order: _order),
            if (delivery) ...[
              const Divider(height: 20),
              Text('📍 ${_order['delivery_address'] ?? ''}'),
              if ((_order['delivery_zone'] as String?) != null && _order['delivery_zone'] != 'Livraison')
                Text('${tr('delivery_zone')} : ${_order['delivery_zone']}',
                    style: TextStyle(color: AppColors.textSecondary)),
              // Le livreur : une carte claire, appeler / suivre en un geste (client : tout en haut)
              if (widget.merchant && driverCard != null) driverCard,
              // Pas de livreur : en appeler un sur Houmti (la commande est liée à la course)
              if (widget.merchant &&
                  (_order['driver_name'] as String?) == null &&
                  !['completed', 'cancelled', 'rejected', 'refused'].contains(_order['status']))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.two_wheeler_outlined),
                    label: Text(tr('dj_call_driver')),
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          LenaRoute(
                              builder: (_) => DriversScreen(
                                    orderId: _order['id'] as String,
                                    pickup: (_order['seller_name'] as String?) ?? '',
                                    dropoff: (_order['delivery_address'] as String?) ?? '',
                                    details: '#${_order['number'] ?? ''}',
                                  )));
                      _act('__refresh__');
                    },
                  ),
                ),
              if ((_order['estimated_delivery_minutes'] as num?) != null)
                Text('⏱️ ${tr('delivery_eta')} : ${_order['estimated_delivery_minutes']} ${tr('minutes')}'),
            ],
          ]),
          // 4) Articles et total
          card([
            title('${tr('order_items')} (${_items.length})', Icons.shopping_basket_rounded),
            for (final item in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Container(
                    width: 30,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(8)),
                    child: Text('${item['quantity']}×', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${item['title']}${item['variant_name'] == null ? '' : ' · ${item['variant_name']}'}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(_orderMoney(item['unit_price'] as num),
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ]),
                  ),
                  Text(_orderMoney(item['total'] as num), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            const Divider(height: 18),
            _TotalRow(label: tr('cart_subtotal'), value: _order['subtotal'] as num),
            if ((_order['discount'] as num) > 0)
              _TotalRow(label: tr('cart_discount'), value: -(_order['discount'] as num)),
            if ((_order['points_discount'] as num? ?? 0) > 0)
              _TotalRow(label: tr('loyalty_discount'), value: -(_order['points_discount'] as num)),
            if ((_order['delivery_fee'] as num) > 0)
              _TotalRow(label: tr('delivery_fee'), value: _order['delivery_fee'] as num),
            _TotalRow(label: tr('invoice_total'), value: _order['total'] as num, bold: true),
          ]),
          const SizedBox(height: 14),
          _paymentBox(status),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () async {
                    try {
                      final conversationId = await ChatRepo.openCommerce(
                        _order['commerce_id'] as String,
                        orderId: _order['id'] as String,
                      );
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        LenaRoute(
                          builder: (_) => CommerceChatScreen(
                            conversationId: conversationId,
                            title: widget.merchant
                                ? '${_order['customer_name'] ?? tr('client_word')}'
                                : '${_order['seller_name'] ?? tr('commerce_chat')}',
                          ),
                        ),
                      );
                    } catch (e) {
                      if (mounted) showMsg(context, proErrMsg(e), error: true);
                    }
                  },
            icon: const Icon(Icons.chat_bubble_rounded),
            label: Text(widget.merchant ? tr('chat_with_client') : tr('chat_with_shop')),
          ),
          // Réclamation / litige : photo, remboursement, arbitrage Houmti, historique
          OrderIssueSection(
            orderId: '${_order['id']}',
            orderTotal: (_order['total'] as num?) ?? 0,
            orderStatus: status,
            merchant: widget.merchant,
          ),
          if (status == 'completed' && (_order['points_earned'] as num) > 0)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                    '${tr('loyalty_earned')}: ${_order['points_earned']}',
                    style: const TextStyle(
                        color: AppColors.green, fontWeight: FontWeight.w800))),
          if (!widget.merchant && status == 'completed') ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => Navigator.push(
                        context,
                        LenaRoute(
                          builder: (_) => CommerceCheckoutScreen(
                            commerceId: _order['commerce_id'] as String,
                            initialItems: _items,
                          ),
                        ),
                      ),
              icon: const Icon(Icons.replay_rounded),
              label: Text(tr('reorder')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => makeOrderRecurring(context, _order['id'] as String),
              icon: const Icon(Icons.event_repeat_rounded),
              label: Text(tr('ro_btn')),
            ),
          ],
          if (status == 'completed' && !widget.merchant) ...[
            const SizedBox(height: 20),
            Text(tr('verified_review_hint'),
                style: TextStyle(color: AppColors.textSecondary)),
            if (_order['has_shop_review'] != true)
              OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _rateOrderTarget(
                          null, _order['seller_name'] as String),
                  icon: const Icon(Icons.storefront_outlined),
                  label: Text(tr('rate_shop'))),
            for (final item in _items)
              if (!List<String>.from(
                      _order['reviewed_product_ids'] as List? ?? const [])
                  .contains(item['product_id'] as String))
                OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _rateOrderTarget(item['product_id'] as String,
                            item['title'] as String),
                    icon: const Icon(Icons.star_border_rounded),
                    label: Text('${tr('rate_product')}: ${item['title']}')),
          ],
          if (dangerActions.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final action in dangerActions)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                onPressed: _busy ? null : () => _startAction(action),
                icon: const Icon(Icons.close_rounded),
                label: Text(tr('order_action_$action')),
              ),
          ],
        ],
      ),
    );
  }
}

class CommerceReviewsScreen extends StatefulWidget {
  const CommerceReviewsScreen({super.key});

  @override
  State<CommerceReviewsScreen> createState() => _CommerceReviewsScreenState();
}

class _CommerceReviewsScreenState extends State<CommerceReviewsScreen> {
  List<Map<String, dynamic>>? _reviews;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await supabase.rpc('commerce_merchant_insights');
      if (mounted) {
        setState(() {
          final data = Map<String, dynamic>.from(result as Map);
          _reviews = List<Map<String, dynamic>>.from(
              data['latest_reviews'] as List? ?? const []);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('commerce_reviews'))),
        body: _failed
            ? Center(
                child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
            : _reviews == null
                ? const Center(child: CircularProgressIndicator())
                : _reviews!.isEmpty
                    ? Center(child: Text(tr('insights_no_reviews')))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                          children: [
                            for (final review in _reviews!)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(children: [
                                          const Icon(Icons.star_rounded,
                                              color: AppColors.gold),
                                          Text('${review['rating']}/5',
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800)),
                                          const Spacer(),
                                          Text(tr('verified_purchase'),
                                              style: const TextStyle(
                                                  color: AppColors.green,
                                                  fontSize: 12)),
                                        ]),
                                        if (review['product_name'] != null)
                                          Text(
                                              '${tr('rate_product')}: ${review['product_name']}',
                                              style: TextStyle(
                                                  color:
                                                      AppColors.textSecondary)),
                                        if (((review['comment'] as String?) ??
                                                '')
                                            .isNotEmpty)
                                          Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 8),
                                              child: Text(
                                                  review['comment'] as String)),
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(top: 6),
                                            child: Text(
                                                _orderDate(
                                                    review['created_at']),
                                                style: TextStyle(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 12))),
                                      ]),
                                ),
                              ),
                          ],
                        ),
                      ),
      );
}

class CommerceChatScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_messages';

  final String conversationId;
  final String title;
  const CommerceChatScreen(
      {super.key, required this.conversationId, required this.title});

  @override
  State<CommerceChatScreen> createState() => _CommerceChatScreenState();
}

class _CommerceChatScreenState extends State<CommerceChatScreen> {
  final _controller = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  bool _failed = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    // Nouveaux messages toutes les 5 secondes tant que l'écran est ouvert
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final messages = await ChatRepo.commerceMessages(widget.conversationId);
      if (!mounted) return;
      if (quiet && messages.length == _messages.length) return;
      setState(() {
        _messages = messages;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted && !quiet) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _sendPhoto() async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false, withData: true);
      if (!mounted || res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      final ext = (f.extension ?? (f.name.contains('.') ? f.name.split('.').last : '')).toLowerCase();
      if (bytes == null || !['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        showMsg(context, tr('photo_formats'), error: true);
        return;
      }
      if (bytes.length > 20 * 1024 * 1024) {
        showMsg(context, tr('photo_too_big'), error: true);
        return;
      }
      setState(() => _sending = true);
      final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
      final path = '${widget.conversationId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      final light = await shrinkForUpload(bytes, mime);
      await supabase.storage.from('chat-files').uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
      await ChatRepo.sendCommerce(widget.conversationId, '', attachment: path);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    final body = _controller.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ChatRepo.sendCommerce(widget.conversationId, body);
      _controller.clear();
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _time(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = myUidOrNull;
    final list = _messages.reversed.toList();
    return Scaffold(
      appBar: GlassAppBar(title: Text(widget.title), actions: [
        BlockMenuButton(conversationId: widget.conversationId, kind: 'shop'),
      ]),
      body: Column(children: [
        // Discussion privée : seulement le client et la boutique
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.lock_outline_rounded, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('commerce_chat_private'), style: const TextStyle(fontSize: 12))),
          ]),
        ),
        Expanded(
          child: _failed
              ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
              : _loading
                  ? const Center(child: CircularProgressIndicator())
                  : list.isEmpty
                      ? Center(
                          child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(tr('commerce_chat_hint'), textAlign: TextAlign.center),
                        ))
                      : ListView.builder(
                          reverse: true,
                          padding: (const EdgeInsets.all(12)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final message = list[i];
                            final mine = message['sender_id'] == uid;
                            return Align(
                              alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                                constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                                decoration: BoxDecoration(
                                  color: mine ? AppColors.accent : AppColors.card,
                                  borderRadius: BorderRadiusDirectional.only(
                                    topStart: const Radius.circular(16),
                                    topEnd: const Radius.circular(16),
                                    bottomStart: Radius.circular(mine ? 16 : 4),
                                    bottomEnd: Radius.circular(mine ? 4 : 16),
                                  ),
                                  border: mine ? null : Border.all(color: AppColors.border),
                                ),
                                child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (message['attachment_path'] is String)
                                        Padding(
                                          padding: const EdgeInsets.only(bottom: 4),
                                          child: ChatPhoto(path: message['attachment_path'] as String),
                                        ),
                                      if (((message['body'] as String?) ?? '').isNotEmpty)
                                        Text(message['body'] as String,
                                            style: TextStyle(
                                                color: mine ? AppColors.onAccent : AppColors.text, fontSize: 15)),
                                      const SizedBox(height: 2),
                                      Text(_time(message['created_at']),
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              color: mine
                                                  ? AppColors.onAccent.withValues(alpha: 0.6)
                                                  : AppColors.textSecondary)),
                                    ]),
                              ),
                            );
                          },
                        ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              IconButton(
                tooltip: tr('photo'),
                onPressed: _sending ? null : _sendPhoto,
                icon: const Icon(Icons.photo_camera_outlined),
              ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  // 1000 caractères maximum (aussi vérifié par le serveur)
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(hintText: tr('message'), counterText: ''),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class CommercePointsHistoryScreen extends StatefulWidget {
  final String commerceId;
  const CommercePointsHistoryScreen({super.key, required this.commerceId});

  @override
  State<CommercePointsHistoryScreen> createState() =>
      _CommercePointsHistoryScreenState();
}

class _CommercePointsHistoryScreenState
    extends State<CommercePointsHistoryScreen> {
  List<Map<String, dynamic>>? _entries;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await supabase.rpc('my_commerce_points_ledger',
          params: {'p_commerce': widget.commerceId});
      if (mounted) {
        setState(() {
          _entries = List<Map<String, dynamic>>.from(result as List);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('loyalty_history'))),
        body: _failed
            ? Center(
                child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
            : _entries == null
                ? const Center(child: CircularProgressIndicator())
                : _entries!.isEmpty
                    ? Center(child: Text(tr('loyalty_no_history')))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                          children: [
                            for (final entry in _entries!)
                              Card(
                                child: ListTile(
                                  leading: Icon(
                                      (entry['points_delta'] as num) > 0
                                          ? Icons.add_circle_outline
                                          : Icons.remove_circle_outline,
                                      color: (entry['points_delta'] as num) > 0
                                          ? AppColors.green
                                          : AppColors.primary),
                                  title: Text(
                                      '${tr('loyalty_event_${entry['event']}')} · ${entry['points_delta']}'),
                                  subtitle: Text(
                                      '${entry['order_number']} · ${_orderDate(entry['created_at'])}'),
                                ),
                              ),
                          ],
                        ),
                      ),
      );
}

class CommerceInsightsScreen extends StatefulWidget {
  const CommerceInsightsScreen({super.key});

  @override
  State<CommerceInsightsScreen> createState() => _CommerceInsightsScreenState();
}

class _CommerceInsightsScreenState extends State<CommerceInsightsScreen> {
  Map<String, dynamic>? _data;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final result = await supabase.rpc('commerce_merchant_insights');
      if (mounted) {
        setState(() {
          _data = Map<String, dynamic>.from(result as Map);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Widget _metric(String label, String value, IconData icon) => Card(
        child: ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(value,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          subtitle: Text(label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: GlassAppBar(
        title: Text(tr('commerce_insights')),
        actions: [
          IconButton(
              tooltip: tr('commerce_reviews'),
              onPressed: () => Navigator.push(
                  context,
                  LenaRoute(
                      builder: (_) => const CommerceReviewsScreen())),
              icon: const Icon(Icons.star_border_rounded)),
        ],
      ),
      body: _failed
          ? Center(
              child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                    children: [
                      _metric(tr('insights_sales_today'),
                          _orderMoney(data['today_sales'] as num), Icons.today),
                      _metric(
                          tr('insights_sales_month'),
                          _orderMoney(data['month_sales'] as num),
                          Icons.calendar_month_outlined),
                      _metric(
                          tr('insights_orders_completed'),
                          '${data['completed_orders']}',
                          Icons.check_circle_outline),
                      _metric(
                          tr('insights_orders_open'),
                          '${data['pending_orders']}',
                          Icons.pending_actions_outlined),
                      if ((data['shop_review_count'] as num) > 0)
                        _metric(
                            tr('insights_shop_rating'),
                            '${data['shop_rating']} (${data['shop_review_count']})',
                            Icons.star_outline_rounded),
                      const SizedBox(height: 12),
                      Text(tr('insights_popular_products'),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      for (final item in List<Map<String, dynamic>>.from(
                          data['popular_products'] as List))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                              '${item['title']}${item['variant_name'] == null ? '' : ' · ${item['variant_name']}'}'),
                          subtitle: Text(
                              '${item['quantity']} ${tr('invoice_quantity')}'),
                          trailing: Text(_orderMoney(item['sales'] as num)),
                        ),
                      if ((data['popular_products'] as List).isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(tr('insights_no_data'))),
                      const Divider(height: 28),
                      Text(tr('insights_low_stock'),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      for (final item in List<Map<String, dynamic>>.from(
                          data['low_stock'] as List))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const ArtIcon(Icons.warning_amber_rounded),
                          title: Text(
                              '${item['title']}${item['variant_name'] == null ? '' : ' · ${item['variant_name']}'}'),
                          subtitle:
                              Text('${tr('product_stock')}: ${item['stock']}'),
                        ),
                      if ((data['low_stock'] as List).isEmpty)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(tr('insights_stock_ok'))),
                    ],
                  ),
                ),
    );
  }
}

class CommerceDeliverySettingsScreen extends StatefulWidget {
  const CommerceDeliverySettingsScreen({super.key});
  @override
  State<CommerceDeliverySettingsScreen> createState() =>
      _CommerceDeliverySettingsScreenState();
}

class _CommerceDeliverySettingsScreenState
    extends State<CommerceDeliverySettingsScreen> {
  final _zones = TextEditingController();
  final _fee = TextEditingController(text: '0');
  final _minimum = TextEditingController(text: '0');
  final _coupons = <Map<String, dynamic>>[];
  bool _enabled = false;
  bool? _lena;
  bool _loading = true;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _zones.dispose();
    _fee.dispose();
    _minimum.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<dynamic>([
        supabase.from('commerce_delivery_settings').select().maybeSingle(),
        supabase
            .from('commerce_coupons')
            .select()
            .order('created_at', ascending: false),
      ]);
      final settings = results[0] as Map?;
      bool? lena;
      try {
        lena = await supabase.rpc('lena_delivery_on', params: {'p_commerce': myUid}) as bool?;
      } catch (_) {}
      if (!mounted) return;
      _lena = lena;
      setState(() {
        if (settings != null) {
          _enabled = settings['enabled'] == true;
          _zones.text =
              List<String>.from(settings['zones'] as List? ?? const [])
                  .join('\n');
          _fee.text = (settings['delivery_fee'] as num).toString();
          _minimum.text = (settings['minimum_order'] as num).toString();
        }
        _coupons
          ..clear()
          ..addAll(List<Map<String, dynamic>>.from(results[1] as List));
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

  num? _amount(String input) => num.tryParse(input.trim().replaceAll(',', '.'));

  Future<void> _saveDelivery() async {
    final fee = _amount(_fee.text);
    final min = _amount(_minimum.text);
    if (fee == null || min == null || fee < 0 || min < 0) {
      showMsg(context, tr('invalid_price'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await supabase.rpc('set_commerce_delivery_settings', params: {
        'p_enabled': _enabled,
        'p_delivery_fee': fee,
        'p_minimum_order': min,
        'p_zones': _zones.text
            .split(RegExp(r'[\n,;]'))
            .map((zone) => zone.trim())
            .where((zone) => zone.isNotEmpty)
            .toList(),
      });
      if (mounted) showMsg(context, tr('saved'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editCoupon([Map<String, dynamic>? coupon]) async {
    final code = TextEditingController(text: coupon?['code'] as String? ?? '');
    final value = TextEditingController(
        text: coupon?['discount_value']?.toString() ?? '');
    final minimum = TextEditingController(
        text: coupon?['minimum_subtotal']?.toString() ?? '0');
    final maxUses =
        TextEditingController(text: coupon?['max_uses']?.toString() ?? '');
    var type = coupon?['discount_type'] as String? ?? 'percent';
    var expiry = DateTime.tryParse(coupon?['ends_at'] as String? ?? '') ??
        DateTime.now().add(const Duration(days: 30));
    var active = coupon?['is_active'] != false;
    final key = GlobalKey<FormState>();
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
                title:
                    Text(coupon == null ? tr('coupon_add') : tr('coupon_edit')),
                content: SingleChildScrollView(
                    child: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                            controller: code,
                            textCapitalization: TextCapitalization.characters,
                            decoration:
                                InputDecoration(labelText: tr('coupon_code')),
                            validator: (v) => (v == null || v.trim().length < 3)
                                ? tr('required')
                                : null,
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: type,
                            decoration: InputDecoration(
                                labelText: tr('coupon_discount_type')),
                            items: [
                              DropdownMenuItem(
                                  value: 'percent',
                                  child: Text(tr('coupon_percent'))),
                              DropdownMenuItem(
                                  value: 'fixed',
                                  child: Text(tr('coupon_fixed'))),
                            ],
                            onChanged: (v) {
                              if (v != null) setDialogState(() => type = v);
                            },
                          ),
                          TextFormField(
                            controller: value,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                                labelText: tr('coupon_discount_value')),
                            validator: (v) => _amount(v ?? '') == null ||
                                    _amount(v ?? '')! <= 0
                                ? tr('invalid_price')
                                : null,
                          ),
                          TextFormField(
                            controller: minimum,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                                labelText: tr('coupon_minimum')),
                            validator: (v) => _amount(v ?? '') == null ||
                                    _amount(v ?? '')! < 0
                                ? tr('invalid_price')
                                : null,
                          ),
                          TextFormField(
                            controller: maxUses,
                            keyboardType: TextInputType.number,
                            decoration:
                                InputDecoration(labelText: tr('coupon_limit')),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return null;
                              return int.tryParse(v) == null || int.parse(v) < 1
                                  ? tr('invalid_stock')
                                  : null;
                            },
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(tr('coupon_active')),
                            value: active,
                            onChanged: (v) => setDialogState(() => active = v),
                          ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(tr('coupon_expiry')),
                            subtitle: Text(
                                '${expiry.day.toString().padLeft(2, '0')}/${expiry.month.toString().padLeft(2, '0')}/${expiry.year}'),
                            trailing: const Icon(Icons.calendar_month_rounded),
                            onTap: () async {
                              final today = DateTime.now();
                              final picked = await showDatePicker(
                                  context: ctx,
                                  firstDate: today,
                                  lastDate:
                                      today.add(const Duration(days: 730)),
                                  initialDate:
                                      expiry.isBefore(today) ? today : expiry);
                              if (picked != null) {
                                setDialogState(() => expiry = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    23,
                                    59));
                              }
                            },
                          ),
                        ]))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(tr('cancel'))),
                  FilledButton(
                      onPressed: () {
                        if (!key.currentState!.validate()) return;
                        Navigator.pop(ctx, {
                          'code': code.text.trim().toUpperCase(),
                          'type': type,
                          'value': _amount(value.text),
                          'minimum': _amount(minimum.text),
                          'max': maxUses.text.trim().isEmpty
                              ? null
                              : int.parse(maxUses.text),
                          'expiry': expiry.toUtc().toIso8601String(),
                          'active': active,
                        });
                      },
                      child: Text(tr('save'))),
                ],
              )),
    );
    code.dispose();
    value.dispose();
    minimum.dispose();
    maxUses.dispose();
    if (data == null) return;
    setState(() => _saving = true);
    try {
      await supabase.rpc('save_commerce_coupon', params: {
        'p_id': coupon?['id'],
        'p_code': data['code'],
        'p_discount_type': data['type'],
        'p_discount_value': data['value'],
        'p_minimum_subtotal': data['minimum'],
        'p_max_uses': data['max'],
        'p_ends_at': data['expiry'],
        'p_is_active': data['active'],
      });
      await _load();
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
          appBar: GlassAppBar(title: Text(tr('delivery_settings'))),
          body: const Center(child: CircularProgressIndicator()));
    }
    if (_failed) {
      return Scaffold(
          appBar: GlassAppBar(title: Text(tr('delivery_settings'))),
          body: Center(
              child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    }
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('delivery_settings'))),
      body: ListView(
        padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
        children: [
          // Statut bien visible
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _enabled ? AppColors.green.withValues(alpha: 0.12) : AppColors.soft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _enabled ? AppColors.green : AppColors.border),
            ),
            child: Row(children: [
              Text(_enabled ? '🛵' : '⏸️', style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_enabled ? tr('delivery_on_title') : tr('delivery_off_title'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(tr('delivery_simple_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                ]),
              ),
              Switch(value: _enabled, onChanged: (value) => setState(() => _enabled = value)),
            ]),
          ),
          const SizedBox(height: 12),
          // Pas de livreur à soi ? Les livreurs Lena livrent pour la boutique
          if (_lena != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _lena! ? const Color(0xFF1565D8).withValues(alpha: 0.08) : AppColors.soft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _lena! ? const Color(0xFF1565D8) : AppColors.border),
              ),
              child: Row(children: [
                const Icon(Icons.two_wheeler_rounded, color: Color(0xFF1565D8), size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('lena_delivery'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(tr('lena_delivery_shop_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ]),
                ),
                Switch(
                  value: _lena!,
                  onChanged: (v) async {
                    setState(() => _lena = v);
                    try {
                      final r = await supabase.rpc('set_lena_delivery', params: {'p_on': v});
                      if (mounted) setState(() => _lena = r == true);
                    } catch (e) {
                      if (mounted) {
                        setState(() => _lena = !v);
                        showMsg(context, proErrMsg(e), error: true);
                      }
                    }
                  },
                ),
              ]),
            ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: TextField(
                  controller: _fee,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('delivery_fee'), suffixText: tr('tnd'))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                  controller: _minimum,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('delivery_minimum'), suffixText: tr('tnd'))),
            ),
          ]),
          const SizedBox(height: 4),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              initiallyExpanded: _zones.text.trim().isNotEmpty,
              title: Text(tr('delivery_zones_optional'), style: const TextStyle(fontWeight: FontWeight.w700)),
              children: [
                TextField(
                    controller: _zones,
                    minLines: 2,
                    maxLines: 6,
                    decoration: InputDecoration(
                        labelText: tr('delivery_zones'), helperText: tr('delivery_zones_hint'))),
                const SizedBox(height: 8),
                // Zone dessinée sur la carte : le client doit placer son adresse dedans
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const DeliveryZoneScreen())),
                  icon: const Icon(Icons.draw_rounded),
                  label: Text(tr('dz_open')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
              label: _enabled ? tr('delivery_save_on') : tr('save'),
              icon: Icons.save_outlined,
              loading: _saving,
              onPressed: _saveDelivery),
          const Divider(height: 36),
          Row(children: [
            Expanded(
                child: Text(tr('coupons_title'),
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w900))),
            IconButton(
                onPressed: _saving ? null : () => _editCoupon(),
                icon: const Icon(Icons.add_circle_outline_rounded),
                tooltip: tr('coupon_add')),
          ]),
          Text(tr('existing_promos_hint'),
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          if (_coupons.isEmpty)
            Text(tr('coupon_none'),
                style: TextStyle(color: AppColors.textSecondary)),
          for (final coupon in _coupons)
            Card(
              child: ListTile(
                leading: const ArtIcon(Icons.local_offer_outlined),
                title: Text(coupon['code'] as String),
                subtitle: Text(
                    '${coupon['discount_type'] == 'percent' ? '${coupon['discount_value']}%' : _orderMoney(coupon['discount_value'] as num)} · ${coupon['uses']}/${coupon['max_uses'] ?? '∞'} ${tr('coupon_uses')}'),
                trailing: Icon(
                    coupon['is_active'] == true
                        ? Icons.check_circle_outline
                        : Icons.pause_circle_outline,
                    color: coupon['is_active'] == true
                        ? AppColors.green
                        : AppColors.textSecondary),
                onTap: _saving ? null : () => _editCoupon(coupon),
              ),
            ),
        ],
      ),
    );
  }
}


/// Suivi simple : Reçue → Préparée → En route / Prête → Livrée / Récupérée
class OrderTimeline extends StatelessWidget {
  final String status;
  final bool delivery;
  const OrderTimeline({super.key, required this.status, required this.delivery});

  @override
  Widget build(BuildContext context) {
    final keys = ['tl_received', 'tl_prepared', delivery ? 'tl_on_way' : 'tl_ready_pickup', delivery ? 'tl_delivered' : 'tl_picked'];
    final icons = <IconData>[
      Icons.receipt_long_rounded,
      Icons.soup_kitchen_rounded,
      delivery ? Icons.two_wheeler_rounded : Icons.storefront_rounded,
      Icons.check_circle_rounded,
    ];
    // Étape en cours (0..3) ; 4 = tout est fait
    final current = switch (status) {
      'pending' => 0,
      'accepted' || 'preparing' => 1,
      'ready' => delivery ? 2 : 2,
      'picked_up' || 'on_the_way' => 2,
      'completed' => 4,
      _ => 0,
    };
    const green = Color(0xFF16A34A);
    const blue = Color(0xFF1565D8);
    return Column(children: [
      for (var i = 0; i < keys.length; i++)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 34,
              child: Column(children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: i < current ? green : (i == current ? blue : AppColors.soft),
                    shape: BoxShape.circle,
                    boxShadow: i == current
                        ? [BoxShadow(color: blue.withValues(alpha: 0.35), blurRadius: 10)]
                        : null,
                  ),
                  child: Icon(i < current ? Icons.check_rounded : icons[i],
                      size: 17, color: i <= current ? Colors.white : AppColors.textSecondary),
                ),
                if (i < keys.length - 1)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: i < current ? green : AppColors.border,
                    ),
                  ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 5, bottom: i < keys.length - 1 ? 16 : 0),
                child: Text(tr(keys[i]),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: i == current ? FontWeight.w900 : FontWeight.w600,
                        color: i <= current ? AppColors.text : AppColors.textSecondary)),
              ),
            ),
            if (i == current)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                  child: Text(tr('tl_now'), style: const TextStyle(color: blue, fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              ),
          ]),
        ),
    ]);
  }
}
