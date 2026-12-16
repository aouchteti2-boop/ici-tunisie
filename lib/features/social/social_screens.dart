import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../drivers/drivers.dart' show DeliveryDetailScreen;
import '../geo/location_controller.dart';
import '../guest/visitor.dart' show ensureGuestSession, GuestPrefs, isGuestSession;
import '../pro/pro_errors.dart';
import '../search/pro_profile_screen.dart';
import 'share_intake.dart';
import 'share_platform.dart';

const _blue = Color(0xFF1565D8), _orange = Color(0xFFF2551D), _ink = Color(0xFF0B1F3A), _green = Color(0xFF16A34A);

String _dt(Object? v) {
  final n = v is num ? v : num.tryParse('$v');
  if (n == null) return '—';
  return '${n.toStringAsFixed(n == n.roundToDouble() ? 0 : 3)} ${tr('tnd')}';
}

/// « Acheter depuis un post » visible ? (réglage serveur ; éteint : admins et tests seulement)
class SocialFeature {
  static bool? _visible;
  static Future<bool> visible() async {
    if (_visible != null) return _visible!;
    try {
      final r = await supabase.rpc('social_orders_settings');
      _visible = r is Map && r['visible'] == true;
    } catch (_) {
      return false;
    }
    return _visible!;
  }

  static void reset() => _visible = null;
}

/// Ouvre la demande pour un lien (partage ou « Coller le lien »)
void openSocialRequest(BuildContext context, String link) {
  Navigator.push(context, LenaRoute(builder: (_) => SocialRequestScreen(link: link)));
}

// ======================= Demande (un seul écran) =======================

class SocialRequestScreen extends StatefulWidget {
  final String link;
  const SocialRequestScreen({super.key, required this.link});
  @override
  State<SocialRequestScreen> createState() => _SocialRequestScreenState();
}

class _SocialRequestScreenState extends State<SocialRequestScreen> {
  final _form = GlobalKey<FormState>();
  final _item = TextEditingController(), _price = TextEditingController(), _options = TextEditingController();
  final _shop = TextEditingController(), _name = TextEditingController(), _phone = TextEditingController();
  final _address = TextEditingController();
  int _qty = 1;
  String? _network;
  bool _starting = true, _sessionFailed = false, _hidden = false, _reading = true, _readFailed = false, _sending = false;
  Map<String, dynamic> _post = {};
  Uint8List? _picture; // photo du post, envoyée par le serveur (jamais chargée depuis le réseau social)
  String? _shopPhone;
  Map<String, dynamic>? _lenaShop;
  double? _lat, _lng;

  @override
  void initState() {
    super.initState();
    _network = ShareIntake.networkOf(widget.link);
    _start();
  }

  @override
  void dispose() {
    for (final c in [_item, _price, _options, _shop, _name, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _start() async {
    if (_network == null) {
      setState(() => _starting = false);
      return;
    }
    // Pas de compte : session invité en silence (le lien est gardé si ça échoue)
    if (!await ensureGuestSession()) {
      if (mounted) setState(() {
        _starting = false;
        _sessionFailed = true;
      });
      return;
    }
    SocialFeature.reset();
    final visible = await SocialFeature.visible();
    if (!mounted) return;
    setState(() {
      _starting = false;
      _hidden = !visible;
    });
    if (!visible) return;
    _prefill();
    _read();
  }

  Future<void> _prefill() async {
    final g = await GuestPrefs.load();
    final uid = supabase.auth.currentUser?.id;
    String name = g.$1, phone = g.$2;
    if (uid != null && !isGuestSession) {
      try {
        final p = await supabase.from('profiles').select('first_name, last_name, phone').eq('id', uid).maybeSingle();
        if (p != null) {
          name = '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'.trim();
          phone = ((p['phone'] as String?) ?? '').replaceFirst('+216', '');
        }
        final a = await supabase
            .from('addresses')
            .select('street, locality, complement, latitude, longitude')
            .eq('user_id', uid)
            .order('is_default', ascending: false)
            .limit(1)
            .maybeSingle();
        if (a != null && mounted) {
          _address.text = [a['street'], a['locality'], a['complement']]
              .where((x) => x != null && '$x'.trim().isNotEmpty)
              .join(', ');
          _lat = (a['latitude'] as num?)?.toDouble();
          _lng = (a['longitude'] as num?)?.toDouble();
        }
      } catch (_) {}
    } else {
      final p = await SharedPreferences.getInstance();
      _address.text = p.getString('guest_address') ?? '';
    }
    if (!mounted) return;
    setState(() {
      if (_name.text.isEmpty) _name.text = name;
      if (_phone.text.isEmpty) _phone.text = phone;
    });
  }

  /// Lena lit le post (texte public seulement) et remplit ce qu'elle trouve
  Future<void> _read() async {
    setState(() {
      _reading = true;
      _readFailed = false;
    });
    try {
      final r = await supabase.functions.invoke('post-read', body: {'url': widget.link});
      final d = r.data is Map ? Map<String, dynamic>.from(r.data as Map) : <String, dynamic>{};
      if (d['error'] != null) throw Exception(d['error']);
      final text = '${d['text'] ?? ''}';
      final guess = PostGuess.from(text);
      if (!mounted) return;
      setState(() {
        _post = d;
        _picture = _pictureOf(d['image']);
        _reading = false;
        _readFailed = d['found'] != true && text.isEmpty;
        final shop = '${d['shop'] ?? ''}'.trim();
        _shop.text = shop.isNotEmpty ? shop : '${d['handle'] ?? ''}';
        if (_item.text.isEmpty && guess.product != null) _item.text = guess.product!;
        if (_price.text.isEmpty && guess.price != null) {
          final p = guess.price!;
          _price.text = p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(3);
        }
        _shopPhone = guess.phone;
      });
      final ph = guess.phone;
      if (ph != null) {
        final s = await supabase.rpc('shop_by_phone', params: {'p_phone': ph});
        if (s is Map && mounted) setState(() => _lenaShop = Map<String, dynamic>.from(s));
      }
    } catch (_) {
      if (mounted) setState(() {
        _reading = false;
        _readFailed = true;
      });
    }
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      final r = await supabase.rpc('social_order_create', params: {
        'p_post_url': widget.link,
        'p_network': _network,
        'p_shop_name': _shop.text.trim(),
        'p_shop_handle': '${_post['handle'] ?? ''}',
        'p_shop_phone': _shopPhone,
        'p_item': _item.text.trim(),
        'p_options': _options.text.trim(),
        'p_quantity': _qty,
        'p_price_seen': double.tryParse(_price.text.trim().replaceAll(',', '.')),
        'p_customer_name': _name.text.trim(),
        'p_customer_phone': _phone.text.trim(),
        'p_address': _address.text.trim(),
        'p_lat': _lat,
        'p_lng': _lng,
        'p_gov': LocationController.i.governorateId,
        'p_deleg': LocationController.i.delegationId,
      });
      await GuestPrefs.save(_name.text.trim(), _phone.text.trim());
      final p = await SharedPreferences.getInstance();
      await p.setString('guest_address', _address.text.trim());
      if (!mounted) return;
      final id = (r as Map)['id'] as String;
      showMsg(context, tr('so_sent'));
      Navigator.pushReplacement(context, LenaRoute(builder: (_) => SocialOrderScreen(id: id)));
      // Android dans le navigateur : proposer d'installer Lena (une fois) pour partager directement
      offerInstallOnce(context);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static Uint8List? _pictureOf(Object? v) {
    final s = '${v ?? ''}';
    final m = RegExp(r'^data:image/(jpeg|png|webp);base64,([A-Za-z0-9+/=]+)$').firstMatch(s);
    if (m == null) return null;
    try {
      return base64Decode(m.group(2)!);
    } catch (_) {
      return null;
    }
  }

  Widget _postCard() {
    final icon = switch (_network) {
      'instagram' => Icons.camera_alt_rounded,
      'tiktok' => Icons.music_note_rounded,
      _ => Icons.facebook_rounded,
    };
    final net = switch (_network) { 'instagram' => 'Instagram', 'tiktok' => 'TikTok', _ => 'Facebook' };
    final text = '${_post['text'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 18, backgroundColor: Colors.white12, child: Icon(icon, color: Colors.white, size: 19)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Texte venu du post : affiché comme du texte simple, jamais comme une page
              Text(_shop.text.isEmpty ? net : _shop.text,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
              Text(_post['handle'] != null && '${_post['handle']}'.isNotEmpty ? '@${_post['handle']} · $net' : net,
                  style: const TextStyle(color: Color(0xFF9DB7DD), fontSize: 12.5)),
            ]),
          ),
          IconButton(
            tooltip: tr('so_open_post'),
            onPressed: () => launchUrl(Uri.parse(widget.link), mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new_rounded, color: Colors.white),
          ),
        ]),
        const SizedBox(height: 10),
        if (_reading)
          Container(
            height: 180,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(14)),
            child: Center(child: Icon(icon, color: Colors.white24, size: 48)),
          )
        else if (_picture != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GestureDetector(
              onTap: () => launchUrl(Uri.parse(widget.link), mode: LaunchMode.externalApplication),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: SizedBox(
                    width: double.infinity,
                    child: Image.memory(_picture!, fit: BoxFit.cover, gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                  ),
                ),
              ),
            ),
          ),
        if (_reading)
          Row(children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
            const SizedBox(width: 10),
            Text(tr('so_reading'), style: const TextStyle(color: Colors.white)),
          ])
        else if (_readFailed)
          Text(tr('so_read_failed'), style: const TextStyle(color: Color(0xFFFFC7B5)))
        else if (text.isNotEmpty)
          Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(tr('so_title')));
    if (_starting) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (_network == null) {
      return Scaffold(appBar: bar, body: _Center(icon: Icons.link_off_rounded, text: tr('so_bad_site')));
    }
    if (_sessionFailed) {
      return Scaffold(
        appBar: bar,
        body: _Center(icon: Icons.wifi_off_rounded, text: tr('so_session_failed'), action: tr('retry'), onAction: () {
          setState(() {
            _starting = true;
            _sessionFailed = false;
          });
          _start();
        }),
      );
    }
    if (_hidden) return Scaffold(appBar: bar, body: _Center(icon: Icons.lock_clock_rounded, text: tr('so_not_open')));
    return Scaffold(
      appBar: bar,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('so_price_first'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            SizedBox(
              height: 54,
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _orange, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                onPressed: _sending ? null : _send,
                child: _sending
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(tr('so_send'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 20), children: [
          _postCard(),
          if (_lenaShop != null) ...[
            const SizedBox(height: 10),
            Card(
              color: const Color(0xFFE8F0FC),
              child: ListTile(
                leading: const Icon(Icons.storefront_rounded, color: _blue),
                title: Text(tr('so_on_lena'), style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text('${_lenaShop!['business_name'] ?? ''}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.push(
                    context, LenaRoute(builder: (_) => ProProfileScreen(proId: '${_lenaShop!['id']}'))),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            controller: _shop,
            maxLength: 80,
            decoration: InputDecoration(labelText: tr('so_shop'), counterText: ''),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _item,
            maxLength: 120,
            decoration: InputDecoration(labelText: tr('so_item'), counterText: ''),
            validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null,
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('so_price_seen'), suffixText: tr('tnd')),
              ),
            ),
            const SizedBox(width: 10),
            // Quantité 1 à 20
            Container(
              decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove_rounded)),
                Text('$_qty', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                IconButton(onPressed: _qty < 20 ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add_rounded)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          TextFormField(
            controller: _options,
            maxLength: 200,
            decoration: InputDecoration(labelText: tr('so_options'), hintText: tr('so_options_hint'), counterText: ''),
          ),
          const SizedBox(height: 16),
          Text(tr('so_you'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 8),
          TextFormField(
            controller: _name,
            decoration: InputDecoration(labelText: tr('so_name')),
            validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('phone'), prefixText: '+216 '),
            validator: vPhone,
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _address,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(labelText: tr('so_address'), counterText: ''),
            validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
          ),
        ]),
      ),
    );
  }
}

class _Center extends StatelessWidget {
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const _Center({required this.icon, required this.text, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 54, color: _blue),
            const SizedBox(height: 14),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            if (action != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ]),
        ),
      );
}

// ======================= Suivi d'une demande + offre =======================

class SocialOrderScreen extends StatefulWidget {
  final String id;
  const SocialOrderScreen({super.key, required this.id});
  @override
  State<SocialOrderScreen> createState() => _SocialOrderScreenState();
}

class _SocialOrderScreenState extends State<SocialOrderScreen> {
  Map<String, dynamic>? _o;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('social_order_get', params: {'p_id': widget.id});
      if (mounted) setState(() => _o = r is Map ? Map<String, dynamic>.from(r) : {});
    } catch (_) {
      if (mounted) setState(() => _o = {});
    }
  }

  Future<void> _do(Future<dynamic> Function() f, {String? ok}) async {
    setState(() => _busy = true);
    try {
      final r = await f();
      if (r is Map && mounted) setState(() => _o = Map<String, dynamic>.from(r));
      if (ok != null && mounted) showMsg(context, ok);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
      _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refuse() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('so_refuse_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('so_refuse'))),
        ],
      ),
    );
    if (ok == true) {
      await _do(() => supabase.rpc('social_order_cancel', params: {'p_id': widget.id, 'p_reason': 'refus client'}));
    }
  }

  Widget _row(String a, String b, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontSize: big ? 18 : 15, fontWeight: big ? FontWeight.w900 : FontWeight.w600))),
          Text(b, style: TextStyle(fontSize: big ? 26 : 16, fontWeight: FontWeight.w900, color: big ? _blue : null)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final o = _o;
    final bar = AppBar(title: Text(o?['number'] != null ? '${o!['number']}' : tr('so_title')));
    if (o == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (o.isEmpty) return Scaffold(appBar: bar, body: _Center(icon: Icons.search_off_rounded, text: tr('so_not_found')));
    final st = '${o['status']}';
    final seller = o['method'] == 'seller_ships';
    final total = o['total'];
    final priceSeen = (o['price_seen'] as num?);
    final unit = (o['unit_price'] as num?);
    final steps = seller
        ? ['so_st_requested', 'so_st_quoted', 'so_st_confirmed', 'so_st_shipping_shop', 'so_st_delivered']
        : ['so_st_requested', 'so_st_quoted', 'so_st_confirmed', 'so_st_shipping', 'so_st_delivered'];
    final idx = switch (st) {
      'requested' => 0,
      'quoted' => 1,
      'confirmed' => 2,
      'shipping' => 3,
      'delivered' => 4,
      _ => -1,
    };
    final jobId = o['delivery_job_id'] as String?;
    return Scaffold(
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${o['quantity']} × ${o['item']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                if ((o['options'] ?? '').toString().isNotEmpty) Text('${o['options']}'),
                const SizedBox(height: 4),
                Text('${o['shop_name'] ?? o['shop_handle'] ?? ''}', style: TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          // Étapes simples
          if (idx >= 0)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(children: [
                  for (var i = 0; i < steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Icon(i < idx ? Icons.check_circle_rounded : (i == idx ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded),
                            color: i < idx ? _green : (i == idx ? _blue : AppColors.border)),
                        const SizedBox(width: 10),
                        Text(tr(steps[i]),
                            style: TextStyle(fontWeight: i == idx ? FontWeight.w900 : FontWeight.w500,
                                color: i <= idx ? AppColors.text : AppColors.textSecondary)),
                      ]),
                    ),
                ]),
              ),
            )
          else
            Card(
              color: const Color(0xFFFFF4EE),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                    st == 'unavailable'
                        ? '${tr('so_unavailable')}${o['cancel_reason'] != null ? ' : ${o['cancel_reason']}' : ''}'
                        : tr(st == 'expired' ? 'so_expired' : 'so_cancelled'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          // L'offre : produit, livraison et total en grand
          if (st == 'quoted' && o['expired'] != true) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('so_offer'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: _orange)),
                  const SizedBox(height: 6),
                  _row('${o['quantity']} × ${o['item']}', _dt(o['goods_total'])),
                  if (priceSeen != null && unit != null && (priceSeen - unit).abs() > 0.0005)
                    Text('${tr('so_post_price')} ${_dt(priceSeen)} → ${tr('so_real_price')} ${_dt(unit)}',
                        style: const TextStyle(color: _orange, fontWeight: FontWeight.w700)),
                  _row(tr(seller ? 'so_shipped_by_shop' : 'so_delivery_lena'), _dt(o['delivery_fee'])),
                  const Divider(height: 20),
                  _row(tr('so_total_cash'), _dt(total), big: true),
                  if (o['quote_note'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${o['quote_note']}')),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                      onPressed: _busy
                          ? null
                          : () => _do(() => supabase.rpc('social_order_confirm', params: {'p_id': widget.id, 'p_expected_total': total}),
                              ok: tr('so_accepted')),
                      child: Text('${tr('so_accept')} ${_dt(total)}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                    ),
                  ),
                  TextButton(onPressed: _busy ? null : _refuse, child: Text(tr('so_refuse'))),
                ]),
              ),
            ),
          ],
          if (st == 'requested') ...[
            const SizedBox(height: 8),
            Text(tr('so_waiting_price'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
            TextButton(onPressed: _busy ? null : _refuse, child: Text(tr('cancel'))),
          ],
          // Livreur Lena : suivi, messages et code de remise dans les écrans de course existants
          if (!seller && jobId != null && (st == 'confirmed' || st == 'shipping')) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: _blue),
              onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: jobId))),
              icon: const Icon(Icons.two_wheeler_rounded),
              label: Text(tr('so_track')),
            ),
          ],
          if (!seller && st == 'confirmed')
            TextButton(
              onPressed: _busy ? null : () => _do(() => supabase.rpc('social_order_rebook', params: {'p_id': widget.id})),
              child: Text(tr('so_find_courier')),
            ),
          const SizedBox(height: 10),
          Text(tr('so_cash_note'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ]),
      ),
    );
  }
}

// ======================= Dans « Commandes » =======================

/// Mes demandes « depuis un post » (affiché en haut des commandes s'il y en a)
class SocialOrdersSection extends StatefulWidget {
  const SocialOrdersSection({super.key});
  @override
  State<SocialOrdersSection> createState() => _SocialOrdersSectionState();
}

class _SocialOrdersSectionState extends State<SocialOrdersSection> {
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (supabase.auth.currentSession == null) return;
    try {
      final r = await supabase.rpc('my_social_orders');
      if (mounted) setState(() => _rows = [for (final x in (r as List)) Map<String, dynamic>.from(x as Map)]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
        child: Text(tr('so_my_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      ),
      for (final o in _rows.take(3))
        Card(
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFFFEDE6), child: Icon(Icons.share_rounded, color: _orange)),
            title: Text('${o['quantity']} × ${o['item']}', maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${o['number']} · ${tr('so_status_${o['status']}')}'),
            trailing: o['status'] == 'quoted'
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(10)),
                    child: Text(tr('so_offer_short'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                  )
                : const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              await Navigator.push(context, LenaRoute(builder: (_) => SocialOrderScreen(id: '${o['id']}')));
              _load();
            },
          ),
        ),
      const SizedBox(height: 8),
    ]);
  }
}

// ======================= Entrée sur l'accueil + « Coller le lien » =======================

class SocialEntryCard extends StatefulWidget {
  const SocialEntryCard({super.key});
  @override
  State<SocialEntryCard> createState() => _SocialEntryCardState();
}

class _SocialEntryCardState extends State<SocialEntryCard> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    // Visible si la fonction est ouverte (ou aperçu / admin). Sans session : on regarde une fois connecté.
    if (supabase.auth.currentSession == null) {
      _show = true; // le serveur dira non au moment d'envoyer si ce n'est pas encore ouvert
    } else {
      SocialFeature.visible().then((v) {
        if (mounted) setState(() => _show = v);
      });
    }
  }

  void _paste() {
    final c = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (s) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('so_paste_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(hintText: 'https://www.instagram.com/p/…'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: _orange),
            onPressed: () {
              final link = ShareIntake.firstLink([c.text]);
              if (link == null) {
                showMsg(s, tr('so_no_link'), error: true);
                return;
              }
              Navigator.pop(s);
              openSocialRequest(context, link);
            },
            child: Text(tr('so_continue')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(s);
              Navigator.push(context, LenaRoute(builder: (_) => const ShareHelpScreen()));
            },
            child: Text(tr('so_how_share')),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: _ink,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _paste,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: _orange, shape: BoxShape.circle),
                child: const Icon(Icons.share_rounded, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('so_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('so_entry_sub'), style: const TextStyle(color: Color(0xFF9DB7DD), fontSize: 12.5)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Aide : Partager → Plus / Partager via → Lena
class ShareHelpScreen extends StatelessWidget {
  const ShareHelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    Widget step(int n, IconData icon, String title, String sub) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                CircleAvatar(radius: 30, backgroundColor: const Color(0xFFE8F0FC), child: Icon(icon, color: _blue, size: 30)),
                Positioned(
                  right: -4,
                  top: -4,
                  child: CircleAvatar(radius: 12, backgroundColor: _orange,
                      child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13))),
                ),
              ]),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(sub, style: TextStyle(color: AppColors.textSecondary)),
                ]),
              ),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('so_how_share'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        step(1, Icons.ios_share_rounded, tr('so_help_1'), tr('so_help_1s')),
        step(2, Icons.more_horiz_rounded, tr('so_help_2'), tr('so_help_2s')),
        step(3, Icons.shopping_bag_rounded, tr('so_help_3'), tr('so_help_3s')),
        const SizedBox(height: 10),
        Text(tr('so_help_iphone'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
      ]),
    );
  }
}

/// Android dans le navigateur : « Installez Lena pour partager un post directement » (une seule fois)
Future<void> offerInstallOnce(BuildContext context) async {
  if (!kIsWeb || !isAndroidBrowser || isInstalledPwa) return;
  final p = await SharedPreferences.getInstance();
  if (p.getBool('so_install_offered') == true) return;
  await p.setBool('so_install_offered', true);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      icon: const Icon(Icons.install_mobile_rounded, color: _blue, size: 42),
      title: Text(tr('so_install_title')),
      content: Text(tr('so_install_sub')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('acc_later'))),
        FilledButton(
          onPressed: () {
            Navigator.pop(d);
            launchUrl(Uri.parse('https://lena.tn/download/lena.apk'), mode: LaunchMode.externalApplication);
          },
          child: Text(tr('so_install_btn')),
        ),
      ],
    ),
  );
}

/// Ouvre les partages reçus (au démarrage et app déjà ouverte), une fois l'accueil affiché
class ShareListener extends StatefulWidget {
  final Widget child;
  const ShareListener({super.key, required this.child});
  @override
  State<ShareListener> createState() => _ShareListenerState();
}

class _ShareListenerState extends State<ShareListener> {
  @override
  void initState() {
    super.initState();
    ShareIntake.i.addListener(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    ShareIntake.i.removeListener(_open);
    super.dispose();
  }

  void _open() {
    if (!mounted || ShareIntake.i.pending == null) return;
    final link = ShareIntake.i.takePending();
    if (link == null) return;
    openSocialRequest(context, link);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
