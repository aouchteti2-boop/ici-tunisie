import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  // Taille et couleur : des choix à toucher, pas du texte à taper
  String _sizeKind = 'clothes'; // clothes, shoes, none
  String? _size, _color;
  bool _colorOther = false;
  final _colorText = TextEditingController();
  List<String> _postColors = const [], _otherColors = const [], _sizeChoices = const [];
  String _colorSource = '', _sizeSource = '';
  bool _kindSure = false, _showAllSizes = false, _showAllColors = false;
  String? _foreignPrice; // prix affiché dans une autre monnaie (site étranger)
  String? _network;
  bool _starting = true, _sessionFailed = false, _hidden = false, _reading = true, _readFailed = false, _sending = false;
  Map<String, dynamic> _post = {};
  Uint8List? _picture; // photo du post, envoyée par le serveur (jamais chargée depuis le réseau social)
  String? _shopPhone;
  Map<String, dynamic>? _lenaShop;
  Map<String, dynamic>? _est; // estimation immédiate (produit + livraison)
  bool _editDelivery = false;
  Timer? _estTimer;
  double? _lat, _lng;

  @override
  void initState() {
    super.initState();
    _network = ShareIntake.networkOf(widget.link);
    _start();
  }

  @override
  void dispose() {
    _estTimer?.cancel();
    for (final c in [_item, _price, _options, _colorText, _shop, _name, _phone, _address]) {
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

  /// Lena lit le post ou la page produit (contenu public seulement) et adapte le formulaire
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
      final title = '${d['title'] ?? ''}'.trim();
      final guess = PostGuess.from('$title\n$text');
      List<String> strs(Object? v) => v is List ? [for (final x in v) '$x'.trim()].where((x) => x.isNotEmpty).toList() : const [];
      if (!mounted) return;
      setState(() {
        _post = d;
        if (d['network'] is String && const ['instagram', 'facebook', 'tiktok', 'web'].contains(d['network'])) _network = d['network'] as String;
        _picture = _pictureOf(d['image']);
        _reading = false;
        _readFailed = d['found'] != true && text.isEmpty && title.isEmpty;
        final shop = '${d['shop'] ?? ''}'.trim();
        if (_shop.text.isEmpty) _shop.text = shop.isNotEmpty ? shop : '${d['handle'] ?? ''}';
        // Produit : le nom donné par la boutique, sinon deviné dans le texte
        if (_item.text.isEmpty) {
          final name = title.isNotEmpty && title.length <= 120 ? title : guess.product;
          if (name != null && name.isNotEmpty) _item.text = name;
        }
        // Prix : seulement s'il est en dinars ; sinon on montre le prix affiché, sans le reprendre
        final cur = '${d['currency'] ?? ''}'.toUpperCase();
        final serverPrice = d['price'] is num ? (d['price'] as num).toDouble() : null;
        final dinars = cur.isEmpty || cur == 'TND' || cur == 'DT';
        final price = serverPrice != null && dinars ? serverPrice : guess.price;
        if (serverPrice != null && !dinars) _foreignPrice = '${_fmt(serverPrice)} $cur';
        if (_price.text.isEmpty && price != null) _price.text = _fmt(price);
        final ph = '${d['phone'] ?? ''}';
        _shopPhone = guess.phone ?? (ph.length == 8 ? ph : null);
        _adapt(
          kind: '${d['kind'] ?? ''}',
          sizes: strs(d['sizes']),
          sizeSource: '${d['size_source'] ?? ''}',
          colors: strs(d['colors']),
          colorSource: '${d['color_source'] ?? ''}',
          otherColors: strs(d['other_colors']),
          text: '$title\n$text',
        );
      });
      _estimateSoon();
      final phone = _shopPhone;
      if (phone != null) {
        final s = await supabase.rpc('shop_by_phone', params: {'p_phone': phone});
        if (s is Map && mounted) setState(() => _lenaShop = Map<String, dynamic>.from(s));
      }
    } catch (_) {
      if (mounted) setState(() {
        _reading = false;
        _readFailed = true;
      });
    }
  }

  void _estimateSoon() {
    _estTimer?.cancel();
    _estTimer = Timer(const Duration(milliseconds: 450), () async {
      final price = double.tryParse(_price.text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), ''));
      try {
        final r = await supabase.rpc('social_estimate', params: {
          'p_network': _network,
          'p_handle': '${_post['handle'] ?? ''}',
          'p_phone': _shopPhone,
          'p_price': price,
          'p_quantity': _qty,
          'p_lat': _lat,
          'p_lng': _lng,
        });
        if (mounted) setState(() => _est = r is Map ? Map<String, dynamic>.from(r) : null);
      } catch (_) {}
    });
  }

  String _dtN(Object? v) => v is num ? '${_fmt(v.toDouble())} ${tr('tnd')}' : '—';

  /// Estimation immédiate : le client voit tout de suite un ordre de prix (Lena confirme ensuite)
  Widget _estimateCard() {
    final e = _est!;
    final exact = e['delivery_exact'] == true;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.soft,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _blue.withValues(alpha: .25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('so_est_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
          Text(tr('so_est_confirm'), style: const TextStyle(color: _blue, fontWeight: FontWeight.w700, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        if (e['goods'] != null) _estRow('${tr('so_est_goods')} × $_qty', _dtN(e['goods'])),
        _estRow(tr(exact ? 'so_est_delivery' : 'so_est_delivery_from'), exact ? _dtN(e['delivery']) : '${tr('so_from')} ${_dtN(e['delivery'])}'),
        if (e['total'] != null) ...[
          const Divider(height: 18),
          Row(children: [
            Expanded(child: Text(tr(exact ? 'so_est_total' : 'so_est_total_from'), style: const TextStyle(fontWeight: FontWeight.w800))),
            Text(_dtN(e['total']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: _ink)),
          ]),
        ] else
          Text(tr('so_est_no_price'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        Text(tr('so_est_cash'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
      ]),
    );
  }

  Widget _estRow(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [Expanded(child: Text(a)), Text(b, style: const TextStyle(fontWeight: FontWeight.w700))]),
      );

  String _summary() {
    final o = _optionsValue();
    if (o.isEmpty && _qty == 1) return tr('so_price_first');
    return [if (o.isNotEmpty) o, '$_qty ${tr('so_pieces')}'].join(' · ');
  }

  static String _fmt(double p) => p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(3);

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
        'p_options': _optionsValue(),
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

  static const _clothes = ['XS', 'S', 'M', 'L', 'XL', 'XXL', '3XL'];
  static const _shoes = ['35', '36', '37', '38', '39', '40', '41', '42', '43', '44', '45', '46'];
  // clé, nom envoyé à l'équipe (français), couleur, mots reconnus dans le texte (si le serveur n'a rien trouvé)
  static const _colors = <(String, String, Color, String)>[
    ('black', 'Noir', Color(0xFF111111), r'noir|black|كحل|أسود|اسود'),
    ('white', 'Blanc', Color(0xFFFFFFFF), r'blanc|white|أبيض|ابيض'),
    ('grey', 'Gris', Color(0xFF9CA3AF), r'gris|grey|gray|رمادي'),
    ('beige', 'Beige', Color(0xFFE8D9B5), r'beige|بيج'),
    ('brown', 'Marron', Color(0xFF7B4A2A), r'marron|brown|camel|بني|قهوي'),
    ('red', 'Rouge', Color(0xFFDC2626), r'rouge|red|bordeaux|أحمر|احمر'),
    ('pink', 'Rose', Color(0xFFF472B6), r'\brose\b|pink|وردي|روز'),
    ('blue', 'Bleu', Color(0xFF2563EB), r'bleu(?!\s+marine)|blue|أزرق|ازرق'),
    ('navy', 'Bleu marine', Color(0xFF1E2A5A), r'marine|navy|كحلي'),
    ('green', 'Vert', Color(0xFF16A34A), r'vert|green|kaki|khaki|أخضر|اخضر'),
    ('yellow', 'Jaune', Color(0xFFFACC15), r'jaune|yellow|أصفر|اصفر'),
    ('orange', 'Orange', Color(0xFFF97316), r'orange|برتقالي'),
    ('purple', 'Violet', Color(0xFF7C3AED), r'violet|mauve|purple|بنفسجي|موف'),
    ('gold', 'Doré', Color(0xFFD4AF37), r'doré|dore|gold|ذهبي'),
    ('silver', 'Argenté', Color(0xFFC0C0C0), r'argenté|argente|silver|فضي'),
  ];

  /// Le formulaire s'adapte à ce que dit le post : type de taille, tailles et couleurs proposées.
  void _adapt({
    required String kind,
    required List<String> sizes,
    required String sizeSource,
    required List<String> colors,
    required String colorSource,
    required List<String> otherColors,
    required String text,
  }) {
    final low = text.toLowerCase();
    // Type de taille
    if (const ['clothes', 'shoes', 'none'].contains(kind)) {
      _sizeKind = kind;
      _kindSure = true;
    } else if (sizes.isNotEmpty) {
      _sizeKind = sizes.every((s) => RegExp(r'^\d{2}$').hasMatch(s)) ? 'shoes' : 'clothes';
      _kindSure = true;
    }
    // Tailles proposées par la boutique ou citées dans le post
    _sizeChoices = sizes.take(16).toList();
    _sizeSource = sizeSource;
    if (_sizeChoices.length == 1) _size = _sizeChoices.first;
    // Couleurs : de la boutique, du texte, ou de la photo (simple suggestion)
    var keys = colors.where((k) => _colors.any((c) => c.$1 == k)).toList();
    var source = colorSource;
    if (keys.isEmpty) {
      keys = [for (final c in _colors) if (RegExp(c.$4, caseSensitive: false).hasMatch(low)) c.$1];
      if (keys.isNotEmpty) source = 'text';
    }
    _postColors = keys;
    _colorSource = source;
    _otherColors = otherColors.take(8).toList();
    if (keys.length == 1 && _otherColors.isEmpty && source != 'photo') _color = keys.first;
  }

  String _optionsValue() {
    final parts = <String>[];
    if (_sizeKind != 'none' && _size != null) parts.add('${_sizeKind == 'shoes' ? 'Pointure' : 'Taille'} $_size');
    final color = _colorOther ? _colorText.text.trim() : _colors.where((c) => c.$1 == _color).map((c) => c.$2).firstOrNull;
    if (color != null && color.isNotEmpty) parts.add('Couleur $color');
    final more = _options.text.trim();
    if (more.isNotEmpty) parts.add(more);
    final s = parts.join(' · ');
    return s.length > 200 ? s.substring(0, 200) : s;
  }

  Widget _label(String key, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(tr(key), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
          if (trailing != null) trailing,
        ]),
      );

  Widget _hint(String key) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(Icons.auto_awesome_rounded, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(child: Text(tr(key), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5))),
        ]),
      );

  Widget _chip(String label, bool selected, ValueChanged<bool> onSelected, {Widget? avatar, bool outlined = false}) => ChoiceChip(
        avatar: avatar,
        label: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : null)),
        selected: selected,
        showCheckmark: false,
        selectedColor: AppColors.primary,
        side: outlined && !selected ? BorderSide(color: AppColors.primary, width: 1.5) : null,
        onSelected: onSelected,
      );

  Widget _sizePicker() {
    // Produit sans taille (parfum, montre, sac…) : rien à choisir, un petit lien si besoin
    if (_kindSure && _sizeKind == 'none') {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => setState(() {
            _kindSure = false;
            _sizeKind = 'clothes';
          }),
          icon: const Icon(Icons.straighten_rounded, size: 18),
          label: Text(tr('so_size_add')),
        ),
      );
    }
    final full = _sizeKind == 'shoes' ? _shoes : _clothes;
    final fromPost = _sizeChoices.isNotEmpty && !_showAllSizes;
    final sizes = fromPost ? _sizeChoices : [..._sizeChoices, ...full.where((s) => !_sizeChoices.contains(s))];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label(_sizeKind == 'shoes' ? 'so_size_shoes' : 'so_size',
          trailing: _kindSure
              ? TextButton(onPressed: () => setState(() => _kindSure = false), child: Text(tr('so_size_change')))
              : null),
      if (!_kindSure) ...[
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'clothes', label: Text(tr('so_size_clothes'))),
              ButtonSegment(value: 'shoes', label: Text(tr('so_size_shoes'))),
              ButtonSegment(value: 'none', label: Text(tr('so_size_none'))),
            ],
            selected: {_sizeKind},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _sizeKind = s.first;
              _size = null;
              _showAllSizes = true;
            }),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (fromPost) _hint(_sizeSource == 'shop' ? 'so_sizes_shop' : 'so_sizes_post'),
      if (_sizeKind != 'none')
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in sizes) _chip(s, _size == s, (on) => setState(() => _size = on ? s : null), outlined: !fromPost && _sizeChoices.contains(s)),
          if (fromPost)
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 16),
              label: Text(tr('so_size_other')),
              onPressed: () => setState(() => _showAllSizes = true),
            ),
        ]),
    ]);
  }

  Widget _colorPicker() {
    final fromPost = (_postColors.isNotEmpty || _otherColors.isNotEmpty) && !_showAllColors;
    final list = fromPost
        ? _colors.where((c) => _postColors.contains(c.$1)).toList()
        : [..._colors.where((c) => _postColors.contains(c.$1)), ..._colors.where((c) => !_postColors.contains(c.$1))];
    Widget dot(Color c) => Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.black26)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('so_color'),
      if (_postColors.isNotEmpty || _otherColors.isNotEmpty)
        _hint(switch (_colorSource) { 'shop' => 'so_colors_shop', 'photo' => 'so_colors_photo', _ => 'so_colors_text' }),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in list)
          _chip(tr('col_${c.$1}'), !_colorOther && _color == c.$1, (on) => setState(() {
                _colorOther = false;
                _color = on ? c.$1 : null;
              }),
              avatar: dot(c.$3), outlined: !fromPost && _postColors.contains(c.$1)),
        // Noms de couleurs de la boutique que la palette ne connaît pas (ex. « Bordeaux mat »)
        for (final n in _otherColors)
          _chip(n, _colorOther && _colorText.text == n, (on) => setState(() {
                _color = null;
                _colorOther = on;
                _colorText.text = on ? n : '';
              }),
              avatar: const Icon(Icons.palette_outlined, size: 16)),
        if (fromPost)
          ActionChip(
            avatar: const Icon(Icons.add_rounded, size: 16),
            label: Text(tr('so_color_more')),
            onPressed: () => setState(() => _showAllColors = true),
          )
        else
          _chip(tr('so_color_other'), _colorOther && !_otherColors.contains(_colorText.text), (on) => setState(() {
                _colorOther = on;
                _colorText.text = '';
                if (on) _color = null;
              }),
              avatar: const Icon(Icons.edit_rounded, size: 16)),
      ]),
      if (_colorOther && !_otherColors.contains(_colorText.text)) ...[
        const SizedBox(height: 8),
        TextFormField(
          controller: _colorText,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(labelText: tr('so_color'), counterText: ''),
        ),
      ],
    ]);
  }

  Widget _postCard() {
    final icon = switch (_network) {
      'instagram' => Icons.camera_alt_rounded,
      'tiktok' => Icons.music_note_rounded,
      'web' => Icons.language_rounded,
      _ => Icons.facebook_rounded,
    };
    final site = '${_post['site'] ?? ''}'.isNotEmpty ? '${_post['site']}' : (Uri.tryParse(widget.link)?.host ?? '').replaceFirst('www.', '');
    final net = switch (_network) { 'instagram' => 'Instagram', 'tiktok' => 'TikTok', 'web' => site, _ => 'Facebook' };
    final text = '${_post['text'] ?? ''}'.trim();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [BoxShadow(color: Color(0x260B1F3A), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 20, backgroundColor: Colors.white12, child: Icon(icon, color: Colors.white, size: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Texte venu du post : affiché comme du texte simple, jamais comme une page
              Text(_shop.text.isEmpty ? net : _shop.text,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
              Text(_post['handle'] != null && '${_post['handle']}'.isNotEmpty ? '@${_post['handle']} · $net' : net,
                  style: const TextStyle(color: Color(0xFF9DB7DD), fontSize: 12.5)),
              if (_lenaShop != null || _est?['seller_known'] == true)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.verified_rounded, color: Colors.white, size: 13),
                      const SizedBox(width: 4),
                      Text(tr(_lenaShop != null ? 'so_badge_shop' : 'so_badge_known'),
                          style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ),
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
            padding: const EdgeInsets.only(bottom: 12),
            child: GestureDetector(
              onTap: () => launchUrl(Uri.parse(widget.link), mode: LaunchMode.externalApplication),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(children: [
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 340),
                    color: const Color(0xFFEAF2FD),
                    child: Image.memory(_picture!, fit: BoxFit.cover, width: double.infinity, gaplessPlayback: true,
                        errorBuilder: (_, __, ___) => const SizedBox(height: 120)),
                  ),
                  PositionedDirectional(
                    end: 10,
                    bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: _ink.withValues(alpha: .85), borderRadius: BorderRadius.circular(99)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.open_in_new_rounded, color: Colors.white, size: 14),
                        const SizedBox(width: 5),
                        Text(tr('so_open_post'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ]),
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
        else ...[
          if ('${_post['title'] ?? ''}'.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('${_post['title']}'.trim(), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          if (text.isNotEmpty)
            Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
        ],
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
      backgroundColor: AppTheme.dark ? AppColors.bg : const Color(0xFFEAF1FB),
      appBar: bar,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_summary(), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              SizedBox(
                height: 56,
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: _blue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                  onPressed: _sending ? null : _send,
                  child: _sending
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(tr('so_send'), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900)),
                ),
              ),
            ]),
          ),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
          _postCard(),
          if (_lenaShop != null) ...[
            const SizedBox(height: 10),
            Material(
              color: AppColors.soft,
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
          // L'article : produit, prix, quantité, taille, couleur
          _section(icon: Icons.shopping_bag_outlined, title: tr('so_sec_item'), children: [
            TextFormField(
              controller: _item,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('so_item'), counterText: ''),
              validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null,
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  onChanged: (_) => _estimateSoon(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('so_price_seen'), suffixText: tr('tnd')),
                ),
              ),
              const SizedBox(width: 10),
              _qtyStepper(),
            ]),
            if (_foreignPrice != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tr('so_price_foreign').replaceAll('{p}', _foreignPrice!),
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ),
            const SizedBox(height: 16),
            _sizePicker(),
            const SizedBox(height: 16),
            _colorPicker(),
            const SizedBox(height: 12),
            TextFormField(
              controller: _options,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('so_more'), hintText: tr('so_more_hint'), counterText: ''),
            ),
          ]),
          if (_est != null) ...[const SizedBox(height: 14), _estimateCard()],
          const SizedBox(height: 14),
          _deliveryCard(),
          const SizedBox(height: 10),
          // Le vendeur : rempli depuis le post, modifiable
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: Icon(Icons.storefront_outlined, color: AppColors.textSecondary),
              title: Text('${tr('so_shop')} : ${_shop.text.isEmpty ? '—' : _shop.text}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary)),
              children: [
                TextFormField(
                  controller: _shop,
                  maxLength: 80,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: tr('so_shop'), counterText: ''),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _section({required IconData icon, required String title, required List<Widget> children}) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: _blue, size: 19),
            ),
            const SizedBox(width: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          ]),
          const SizedBox(height: 14),
          ...children,
        ]),
      );

  Widget _qtyStepper() {
    Widget b(IconData i, VoidCallback? f, String label) => SizedBox(
          width: 44,
          height: 52,
          child: IconButton(tooltip: label, onPressed: f, icon: Icon(i, size: 20)),
        );
    return Container(
      height: 56,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b(Icons.remove_rounded, _qty > 1 ? () { setState(() => _qty--); _estimateSoon(); } : null, tr('so_less')),
        SizedBox(width: 24, child: Text('$_qty', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
        b(Icons.add_rounded, _qty < 20 ? () { setState(() => _qty++); _estimateSoon(); } : null, tr('so_more_qty')),
      ]),
    );
  }

  /// « Livré à » : une ligne compacte quand tout est rempli, les champs sinon
  Widget _deliveryCard() {
    final complete = _name.text.trim().length >= 2 && vPhone(_phone.text) == null && _address.text.trim().length >= 3;
    final compact = complete && !_editDelivery;
    return _section(icon: Icons.location_on_outlined, title: tr('so_sec_delivery'), children: [
      if (compact)
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_name.text.trim()} · ${_phone.text.trim()}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(height: 2),
              Text(_address.text.trim(), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            ]),
          ),
          TextButton(onPressed: () => setState(() => _editDelivery = true), child: Text(tr('edit'))),
        ])
      else ...[
        TextFormField(
          controller: _name,
          onChanged: (_) => setState(() {}),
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
      ],
    ]);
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

  static String? _until(Object? iso) {
    final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (d == null) return null;
    final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    return d.day == now.day && d.month == now.month ? hm : '${d.day}/${d.month} $hm';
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
                  if (_until(o['quote_expires_at']) != null)
                    Text('${tr('so_valid_until')} ${_until(o['quote_expires_at'])}',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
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
          // Photo du produit prise par le livreur chez le vendeur
          if (o['pickup_photo'] != null && '${o['pickup_photo']}'.isNotEmpty) ...[
            const SizedBox(height: 8),
            _PickupPhoto(path: '${o['pickup_photo']}'),
          ],
          if (const ['quoted', 'confirmed', 'shipping'].contains(st)) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFEEDE6), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.verified_user_rounded, color: Color(0xFFC2410C)),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('so_door_check'), style: const TextStyle(color: Color(0xFF7C2D12), fontSize: 13.5))),
              ]),
            ),
          ],
          const SizedBox(height: 10),
          Text(tr('so_cash_note'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ]),
      ),
    );
  }
}

/// Photo prise par le livreur au retrait chez le vendeur (lien privé de 5 minutes)
class _PickupPhoto extends StatelessWidget {
  final String path;
  const _PickupPhoto({required this.path});
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.photo_camera_rounded, color: _blue),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('so_pickup_photo'), style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 10),
          FutureBuilder<String>(
            future: supabase.storage.from('delivery-proofs').createSignedUrl(path, 300),
            builder: (_, s) => ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: s.hasData
                  ? Image.network(s.data!, height: 220, width: double.infinity, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Text(tr('so_photo_failed')))
                  : Container(height: 220, color: AppColors.surface, alignment: Alignment.center,
                      child: s.hasError ? Text(tr('so_photo_failed')) : const CircularProgressIndicator()),
            ),
          ),
          const SizedBox(height: 8),
          Text(tr('so_pickup_photo_sub'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Text(tr('so_my_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        ),
        for (final o in _rows.take(3)) ...[
          _row(o),
          const SizedBox(height: 8),
        ],
      ]),
    );
  }

  Widget _row(Map<String, dynamic> o) {
    final st = '${o['status']}';
    final (Color fg, Color bg, IconData icon) = switch (st) {
      'quoted' => (Colors.white, _orange, Icons.local_offer_rounded),
      'confirmed' || 'shipping' => (_blue, AppColors.soft, Icons.two_wheeler_rounded),
      'delivered' => (_green, const Color(0xFFDCFCE7), Icons.check_circle_rounded),
      'requested' => (const Color(0xFFC2410C), const Color(0xFFFEEDE6), Icons.schedule_rounded),
      _ => (AppColors.textSecondary, AppColors.surface, Icons.block_rounded),
    };
    final opts = '${o['options'] ?? ''}'.trim();
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.push(context, LenaRoute(builder: (_) => SocialOrderScreen(id: '${o['id']}')));
          _load();
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color(0x120B1F3A), blurRadius: 14, offset: Offset(0, 5))],
          ),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: st == 'quoted' ? const Color(0xFFFEEDE6) : bg, borderRadius: BorderRadius.circular(14)),
              child: Icon(icon, color: st == 'quoted' ? _orange : fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${o['quantity']} × ${o['item']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                Text([if (opts.isNotEmpty) opts, '${o['number']}'].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              ]),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
              child: Text(st == 'quoted' ? tr('so_offer_short') : tr('so_status_$st'),
                  style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 11.5)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ======================= Entrée sur l'accueil + « Coller le lien » =======================

class SocialEntryCard extends StatefulWidget {
  const SocialEntryCard({super.key});
  @override
  State<SocialEntryCard> createState() => _SocialEntryCardState();
}

class _SocialEntryCardState extends State<SocialEntryCard> with WidgetsBindingObserver {
  bool _show = false;
  String? _copied; // lien copié trouvé dans le presse-papiers (application Android)
  static const _seenKey = 'so_clip_seen';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Visible si la fonction est ouverte (ou aperçu / admin). Sans session : le serveur dira non à l'envoi.
    if (supabase.auth.currentSession == null) {
      _show = true;
      _checkClipboard();
    } else {
      SocialFeature.visible().then((v) {
        if (!mounted) return;
        setState(() => _show = v);
        if (v) _checkClipboard();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _show) _checkClipboard();
  }

  /// Application Android : si on vient de copier le lien d'un post ou d'un produit, on propose de l'acheter.
  /// (Sur le web, lire le presse-papiers demande une autorisation : on attend que l'utilisateur touche « Coller ».)
  Future<void> _checkClipboard() async {
    if (kIsWeb) return;
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final link = ShareIntake.firstLink([d?.text]);
      if (link == null || ShareIntake.networkOf(link) == null) return;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_seenKey) == link) return;
      if (mounted) setState(() => _copied = link);
    } catch (_) {}
  }

  Future<void> _forget(String link) async {
    setState(() => _copied = null);
    try {
      (await SharedPreferences.getInstance()).setString(_seenKey, link);
    } catch (_) {}
  }

  void _open(String link) {
    _forget(link);
    openSocialRequest(context, link);
  }

  /// « Coller » : le lien copié s'il y en a un, sinon la fenêtre pour coller à la main
  Future<void> _pasteTap() async {
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final link = ShareIntake.firstLink([d?.text]);
      if (link != null && ShareIntake.networkOf(link) != null && mounted) {
        _open(link);
        return;
      }
    } catch (_) {}
    if (mounted) _paste();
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
            decoration: const InputDecoration(hintText: 'https://www.instagram.com/p/…'),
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

  Widget _copiedCard(String link) {
    final net = ShareIntake.networkOf(link);
    final host = (Uri.tryParse(link)?.host ?? '').replaceFirst('www.', '');
    final label = switch (net) { 'instagram' => 'Instagram', 'facebook' => 'Facebook', 'tiktok' => 'TikTok', _ => host };
    final icon = switch (net) {
      'instagram' => Icons.camera_alt_rounded,
      'tiktok' => Icons.music_note_rounded,
      'facebook' => Icons.facebook_rounded,
      _ => Icons.language_rounded,
    };
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _blue, width: 1.5),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: _blue),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('so_copied_title'),
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _blue, letterSpacing: .3)),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            Text(link.replaceFirst(RegExp(r'^https?://(www\.)?'), ''),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
        const SizedBox(width: 8),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _blue, minimumSize: const Size(0, 44)),
          onPressed: () => _open(link),
          child: Text(tr('so_buy'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        IconButton(
          tooltip: tr('close'),
          onPressed: () => _forget(link),
          icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
        ),
      ]),
    );
  }

  Widget _netChip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _step(int n, String label) => Expanded(
        child: Row(children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: _orange, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(label, maxLines: 2, style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 11.5, height: 1.2, fontWeight: FontWeight.w600)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final shareHint = !kIsWeb || isAndroidBrowser;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Container(
            color: _ink,
            child: Stack(children: [
              // formes décoratives discrètes
              PositionedDirectional(
                end: -40,
                top: -50,
                child: Container(width: 170, height: 170, decoration: BoxDecoration(shape: BoxShape.circle, color: _blue.withValues(alpha: .35))),
              ),
              PositionedDirectional(
                end: 40,
                top: 60,
                child: Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: _orange.withValues(alpha: .9))),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFFFB27A)),
                        const SizedBox(width: 4),
                        Text(tr('so_title'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 70),
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${tr('so_hero_1')}\n'),
                        TextSpan(text: tr('so_hero_2'), style: const TextStyle(color: Color(0xFFFF8A57))),
                      ]),
                      style: const TextStyle(color: Colors.white, fontSize: 27, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(tr('so_entry_sub'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 13.5, height: 1.35)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    _netChip(Icons.camera_alt_rounded, 'Instagram'),
                    _netChip(Icons.facebook_rounded, 'Facebook'),
                    _netChip(Icons.music_note_rounded, 'TikTok'),
                    _netChip(Icons.language_rounded, tr('so_net_sites')),
                  ]),
                  const SizedBox(height: 14),
                  // La grande barre « coller le lien » : un seul geste
                  Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    elevation: 0,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: _paste,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
                        child: Row(children: [
                          const Icon(Icons.link_rounded, color: _blue),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(tr('so_paste_ph'),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF6B6B70), fontSize: 14)),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                                backgroundColor: _orange,
                                minimumSize: const Size(0, 46),
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                            onPressed: _pasteTap,
                            icon: const Icon(Icons.content_paste_rounded, size: 18),
                            label: Text(tr('so_paste_btn'), style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Comment ça marche, en 3 étapes
                  Row(children: [
                    _step(1, tr('so_step_1')),
                    const SizedBox(width: 8),
                    _step(2, tr('so_step_2')),
                    const SizedBox(width: 8),
                    _step(3, tr('so_step_3')),
                  ]),
                  if (shareHint) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const ShareHelpScreen())),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          const Icon(Icons.ios_share_rounded, size: 16, color: Color(0xFF9DB7DD)),
                          const SizedBox(width: 6),
                          Expanded(child: Text(tr('so_share_hint'), style: const TextStyle(color: Color(0xFF9DB7DD), fontSize: 12.5))),
                          const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF9DB7DD)),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ),
        if (_copied != null) _copiedCard(_copied!),
      ]),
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
