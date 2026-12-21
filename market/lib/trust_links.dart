// LENA – lire un post ou une page produit (lien).
part of 'trust.dart';

// ================================================================ Lien : lire un post / une page produit
Future<Map<String, dynamic>?> readLink(BuildContext context, String url) async {
  try {
    // Le lecteur de posts demande une session : visiteur → session invité silencieuse (comme dans Lena)
    if (sb.auth.currentSession == null) await sb.auth.signInAnonymously();
    final r = await sb.functions.invoke('post-read', body: {'url': url.trim()});
    final d = asMap(r.data);
    if (d['error'] != null || (d['found'] != true && '${d['title'] ?? ''}${d['text'] ?? ''}'.trim().isEmpty)) throw Exception(t('read_fail'));
    return d;
  } catch (e) {
    if (context.mounted) toast(context, t('read_fail'), error: true);
    return null;
  }
}

/// Envoie l'image lue (data:...) dans le dossier du commerçant. Renvoie le chemin.
Future<String?> uploadDataImage(String? dataUrl) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null || dataUrl == null || !dataUrl.startsWith('data:')) return null;
  try {
    final comma = dataUrl.indexOf(',');
    final type = dataUrl.substring(5, dataUrl.indexOf(';'));
    final bytes = base64Decode(dataUrl.substring(comma + 1));
    final ext = type.contains('png') ? 'png' : type.contains('webp') ? 'webp' : 'jpg';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}-import.$ext';
    await sb.storage.from('mk-public').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return path;
  } catch (_) {
    return null;
  }
}

class CompareScreen extends StatefulWidget {
  final String? link;
  const CompareScreen({super.key, this.link});
  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  late final _link = TextEditingController(text: widget.link ?? '');
  final _form = GlobalKey<FormState>();
  final _item = TextEditingController(), _shop = TextEditingController(), _price = TextEditingController(), _note = TextEditingController();
  final _colorText = TextEditingController();
  bool _reading = false, _sending = false, _read = false, _terms = false;
  Map<String, dynamic> _post = {};
  Uint8List? _picture;
  String? _network, _foreign, _address;
  int _qty = 1;
  String _sizeKind = 'clothes';
  String? _size, _color;
  bool _colorOther = false;
  List<String> _sizes = const [], _colors = const [];
  List<Map<String, dynamic>> _onLena = const [];

  static const _clothes = ['XS', 'S', 'M', 'L', 'XL', 'XXL', '3XL'];
  static const _shoes = ['36', '37', '38', '39', '40', '41', '42', '43', '44', '45'];
  static const _baseColors = ['Noir', 'Blanc', 'Beige', 'Gris', 'Marron', 'Rouge', 'Rose', 'Bleu', 'Vert', 'Jaune'];

  @override
  void initState() {
    super.initState();
    if ((widget.link ?? '').isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _go());
  }

  static String? _networkOf(String url) {
    final u = url.toLowerCase();
    if (u.contains('facebook.') || u.contains('fb.') || u.contains('fb.watch')) return 'facebook';
    if (u.contains('instagram.') || u.contains('instagr.am')) return 'instagram';
    if (u.contains('tiktok.')) return 'tiktok';
    return u.startsWith('http') ? 'web' : null;
  }

  static String _fmt(num p) => p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(3);

  Future<void> _paste() async {
    try {
      final c = await Clipboard.getData('text/plain');
      final m = RegExp(r'https?://\S+').firstMatch(c?.text ?? '');
      if (m != null) {
        _link.text = m.group(0)!;
        _go();
        return;
      }
    } catch (e, st) { logError(e, 'trust', st); }
    if (mounted) toast(context, t('so_no_link'), error: true);
  }

  Future<void> _go() async {
    final url = _link.text.trim();
    if (!url.startsWith('http')) return toast(context, t('so_no_link'), error: true);
    FocusScope.of(context).unfocus();
    setState(() { _reading = true; _network = _networkOf(url); });
    final d = await readLink(context, url) ?? {};
    List<String> strs(Object? v) => v is List ? [for (final x in v) '$x'.trim()].where((x) => x.isNotEmpty).toList() : const [];
    final title = '${d['title'] ?? ''}'.trim();
    final text = '${d['text'] ?? ''}'.trim();
    final img = '${d['image'] ?? ''}';
    Uint8List? pic;
    if (img.startsWith('data:')) {
      try { pic = base64Decode(img.substring(img.indexOf(',') + 1)); } catch (e, st) { logError(e, 'trust', st); }
    }
    final cur = '${d['currency'] ?? ''}'.toUpperCase();
    final price = d['price'] is num ? d['price'] as num : null;
    final dinars = cur.isEmpty || cur == 'TND' || cur == 'DT';
    final kind = '${d['kind'] ?? ''}';
    final sizes = strs(d['sizes']);
    final name = title.isNotEmpty && title.length <= 120 ? title : text.split('\n').first;
    if (!mounted) return;
    setState(() {
      _post = d;
      _picture = pic;
      _read = true;
      _reading = false;
      if (d['network'] is String) _network = '${d['network']}';
      if (_item.text.isEmpty) _item.text = name.length > 120 ? name.substring(0, 120) : name;
      final shop = '${d['shop'] ?? ''}'.trim();
      if (_shop.text.isEmpty) _shop.text = shop.isNotEmpty ? shop : '${d['handle'] ?? ''}';
      if (price != null && dinars && _price.text.isEmpty) _price.text = _fmt(price);
      _foreign = price != null && !dinars ? '${_fmt(price)} $cur' : null;
      _sizeKind = kind == 'shoes' ? 'shoes' : (kind == 'none' || kind == 'other') ? 'none' : 'clothes';
      _sizes = sizes;
      _colors = [...strs(d['colors']), ...strs(d['other_colors'])].toSet().toList();
    });
    // Le même produit est peut-être déjà chez une boutique LENA vérifiée
    final q = _item.text.trim();
    if (q.length >= 3) {
      try {
        var res = asList(await sb.rpc('mk_search', params: {'p_q': q}));
        if (res.isEmpty) {
          final w = q.replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ').split(RegExp(r'\s+')).where((w) => w.length > 3).toList();
          if (w.isNotEmpty) res = asList(await sb.rpc('mk_search', params: {'p_q': w.first}));
        }
        if (mounted) setState(() => _onLena = res.take(8).toList());
      } catch (e, st) { logError(e, 'trust', st); }
    }
  }

  String _options() => [
        if (_size != null) _size!,
        if (_colorOther && _colorText.text.trim().isNotEmpty) _colorText.text.trim() else if (_color != null) _color!,
      ].join(' · ');

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    if (!_terms) {
      toast(context, t('st_need'), error: true);
      return;
    }
    if (!await ensureSignedIn(context, reason: t('so_login'))) return;
    if (!mounted) return;
    final st = AppState.i;
    final addrs = asList(st.me['addresses']);
    final addr = _address ?? addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'];
    if (addr == null) {
      toast(context, t('need_address'), error: true);
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor()));
      return;
    }
    setState(() => _sending = true);
    try {
      String? imgPath;
      final img = '${_post['image'] ?? ''}';
      if (img.startsWith('data:')) imgPath = await uploadDataImage(img);
      final res = asMap(await sb.rpc('mk_social_order', params: {
        'p_link': _link.text.trim(), 'p_network': _network, 'p_shop': _shop.text.trim(), 'p_item': _item.text.trim(),
        'p_image': imgPath, 'p_price': num.tryParse(_price.text.trim().replaceAll(',', '.')), 'p_qty': _qty,
        'p_options': _options(), 'p_note': _note.text.trim(), 'p_address_id': addr,
        'p_handle': '${_post['handle'] ?? ''}'.trim().isEmpty ? null : '${_post['handle']}'.trim(),
      }));
      if (!mounted) return;
      if (res['merchant'] != null) {
        toast(context, tf('po_sent_shop', {'shop': '${res['merchant']}'}));
      } else {
        toast(context, t('so_sent'));
      }
      final nav = Navigator.of(context);
      nav.pushReplacement(MaterialPageRoute(builder: (_) => const MyRequestsScreen()));
      if (res['invite'] != null) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        final ctx = nav.context;
        if (ctx.mounted) {
          shareInvite(ctx, '${res['invite']}', '${res['title'] ?? _item.text.trim()}');
        }
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => ChoiceChip(
        label: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : null)),
        selected: selected,
        selectedColor: cNavy,
        showCheckmark: false,
        onSelected: (_) => onTap(),
      );

  Widget _netChip() {
    final (icon, label) = switch (_network) {
      'facebook' => (Icons.facebook_rounded, 'Facebook'),
      'instagram' => (Icons.camera_alt_rounded, 'Instagram'),
      'tiktok' => (Icons.music_note_rounded, 'TikTok'),
      _ => (Icons.public_rounded, t('so_site')),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: Colors.white, size: 15),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
      ]),
    );
  }

  /// Aperçu du post : photo, réseau, boutique, produit, prix vu
  Widget _preview() {
    final seen = _price.text.trim().isNotEmpty ? '${_price.text.trim()} DT' : _foreign;
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1B3F72), cNavy], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_picture != null)
          AspectRatio(aspectRatio: 1.25, child: Image.memory(_picture!, fit: BoxFit.cover))
        else
          Container(
            height: 120, alignment: Alignment.center,
            color: Colors.white.withValues(alpha: .06),
            child: const Icon(Icons.image_outlined, color: Color(0xFFC9D7EC), size: 42),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _netChip(),
              const SizedBox(width: 8),
              if (_shop.text.trim().isNotEmpty)
                Expanded(child: Text(_shop.text.trim(), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFFFF8A57), fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 8),
            Text(_item.text.trim().isEmpty ? t('so_unknown_item') : _item.text.trim(), maxLines: 3, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18, height: 1.2)),
            if (seen != null) ...[
              const SizedBox(height: 6),
              Text(tf('seen_price', {'p': seen}), style: const TextStyle(color: Color(0xFFC9D7EC), fontWeight: FontWeight.w700)),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _options_() {
    final sizes = _sizes.isNotEmpty ? _sizes : _sizeKind == 'shoes' ? _shoes : _sizeKind == 'clothes' ? _clothes : const <String>[];
    final colors = _colors.isNotEmpty ? _colors : _baseColors;
    return Box(children: [
      Text(t('so_choose'), style: const TextStyle(fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      SegmentedButton<String>(
        segments: [
          ButtonSegment(value: 'clothes', label: Text(t('so_size_clothes'), maxLines: 1)),
          ButtonSegment(value: 'shoes', label: Text(t('so_size_shoes'))),
          ButtonSegment(value: 'none', label: Text(t('so_size_none'))),
        ],
        selected: {_sizeKind},
        showSelectedIcon: false,
        onSelectionChanged: (v) => setState(() { _sizeKind = v.first; _size = null; _sizes = const []; }),
      ),
      if (sizes.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(t('so_size'), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final x in sizes) _chip(x, _size == x, () => setState(() => _size = _size == x ? null : x))]),
      ],
      const SizedBox(height: 12),
      Text(t('so_color'), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final x in colors) _chip(colorName(x), !_colorOther && _color == x, () => setState(() { _colorOther = false; _color = _color == x ? null : x; })),
        _chip(t('so_color_other'), _colorOther, () => setState(() => _colorOther = !_colorOther)),
      ]),
      if (_colorOther) ...[
        const SizedBox(height: 8),
        TextField(controller: _colorText, maxLength: 30, decoration: InputDecoration(labelText: t('so_color'), counterText: '')),
      ],
      const SizedBox(height: 12),
      Row(children: [
        Text(t('qty'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const Spacer(),
        IconButton.filledTonal(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$_qty', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
        IconButton.filledTonal(onPressed: _qty < 20 ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add)),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (context, _) {
          final st = AppState.i;
          final addrs = asList(st.me['addresses']);
          final sel = _address ?? '${addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'] ?? ''}';
          final fee = (asMap(st.settings['platform'])['default_delivery_fee'] as num?) ?? 7;
          final price = num.tryParse(_price.text.trim().replaceAll(',', '.'));
          return Scaffold(
            appBar: AppBar(title: Text(t('so_title'))),
            body: Form(
              key: _form,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                // 1. Le lien
                Container(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 18, offset: Offset(0, 6))]),
                  child: Row(children: [
                    const SizedBox(width: 8),
                    const Icon(Icons.link_rounded, color: cBlue),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _link,
                        keyboardType: TextInputType.url,
                        onSubmitted: (_) => _go(),
                        decoration: InputDecoration(hintText: t('so_paste_hint'), border: InputBorder.none, enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none, filled: false, isDense: true),
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size(0, 44)),
                      onPressed: _reading ? null : (_link.text.trim().startsWith('http') ? _go : _paste),
                      icon: _reading
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Icon(_link.text.trim().startsWith('http') ? Icons.auto_awesome_rounded : Icons.content_paste_rounded),
                      label: Text(_link.text.trim().startsWith('http') ? t('so_read') : t('so_paste_btn')),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                if (!_read && !_reading)
                  Box(color: cSoft, children: [
                    Text(t('so_how_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(t('so_how_sub')),
                  ]),
                if (_reading) ...[const Skeleton(height: 260), const SizedBox(height: 12), const Skeleton(height: 120)],
                if (_read) ...[
                  _preview(),
                  // Déjà sur LENA ?
                  if (_onLena.isNotEmpty) ...[
                    SectionTitle(t('so_on_lena')),
                    ProductStrip(_onLena),
                    const SizedBox(height: 8),
                    Text(t('so_or_order'), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                  ],
                  // 2. Le produit
                  Box(children: [
                    Text(t('so_product'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 10),
                    TextFormField(controller: _item, maxLength: 120, onChanged: (_) => setState(() {}), validator: vReq,
                        decoration: InputDecoration(labelText: t('so_item'), counterText: '')),
                    const SizedBox(height: 10),
                    TextFormField(controller: _shop, maxLength: 80, onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(labelText: t('so_shop'), prefixIcon: const Icon(Icons.storefront_rounded), counterText: '')),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _price, onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(labelText: t('so_price_seen'), suffixText: 'DT', helperText: _foreign == null ? null : tf('so_foreign', {'p': _foreign})),
                    ),
                  ]),
                  // 3. Taille, couleur, quantité : des choix à toucher
                  _options_(),
                  // 4. Livraison
                  Box(children: [
                    Text(t('delivery_address'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    if (!st.signedIn) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('so_login_later'), style: const TextStyle(color: cMuted))),
                    for (final a in addrs)
                      RadioListTile<String>(
                        contentPadding: EdgeInsets.zero,
                        value: '${a['id']}',
                        groupValue: sel,
                        onChanged: (v) => setState(() => _address = v),
                        title: Text('${a['address']}'),
                        subtitle: Text('${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                      ),
                    if (st.signedIn)
                      TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor())),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(t('add_address')),
                      ),
                    TextField(controller: _note, maxLength: 300, maxLines: 2,
                        decoration: InputDecoration(labelText: t('so_note'), hintText: t('so_note_hint'), counterText: '')),
                  ]),
                  // 5. Estimation
                  Box(color: cSoft, children: [
                    Row(children: [
                      Expanded(child: Text(t('so_est_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
                      Text(t('so_est_confirm'), style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700, fontSize: 12)),
                    ]),
                    const SizedBox(height: 8),
                    if (price != null) Row(children: [Expanded(child: Text('${t('so_est_goods')} × $_qty')), Text(money(price * _qty))]),
                    Row(children: [Expanded(child: Text(t('delivery_fee'))), Text(money(fee))]),
                    const Divider(height: 18),
                    Row(children: [
                      Expanded(child: Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w900))),
                      Text(price == null ? '—' : money(price * _qty + fee), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: cNavy)),
                    ]),
                    const SizedBox(height: 4),
                    Text(t('so_est_cash'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  ]),
                  SaleTermsBox(value: _terms, onChanged: (v) => setState(() => _terms = v)),
                  MainButton(t('so_send'), busy: _sending, color: cOrange, icon: Icons.shopping_bag_rounded, onPressed: _send),
                  const SizedBox(height: 8),
                  Text(t('so_trust'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted, fontSize: 12.5)),
                ],
              ]),
            ),
          );
        },
      );
}
