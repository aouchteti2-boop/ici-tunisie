// Site web du commerçant : lien /b/<nom>, choix parmi les modèles, couleurs, police, textes et blocs affichés.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'i18n.dart';
import 'more.dart' show kSiteUrl;
import 'collections.dart' show MerchantCollectionsScreen;
import 'studio.dart' show openVisualStudio;

/// Les modèles (mêmes identifiants que site/templates.js) avec leurs couleurs par défaut. Les modèles Pro d'abord.
const siteTemplates = <(String, String, String, Color, Color)>[
  ('florale', 'Florale Pro', 'فلورال برو', Color(0xFFD9668F), Color(0xFFFFF8F6)),
  ('elegance', 'Élégance Pro', 'أناقة برو', Color(0xFF1E1B18), Color(0xFFF6F3EE)),
  ('mega', 'Méga Pro', 'ميغا برو', Color(0xFF1652F0), Color(0xFFF3F5F9)),
  ('urban', 'Urban Pro', 'أوربان برو', Color(0xFFE11D48), Color(0xFF0E0F12)),
  ('unique', 'Produit Pro', 'منتوج واحد برو', Color(0xFF2353E8), Color(0xFFF6F7FB)),
  ('lancement', 'Lancement Pro', 'إطلاق برو', Color(0xFF7C5CFF), Color(0xFF0B0D14)),
  ('classique', 'Classique', 'كلاسيك', Color(0xFF1565D8), Color(0xFFF4F6FA)),
  ('minimal', 'Minimal', 'بسيط', Color(0xFF111111), Color(0xFFFFFFFF)),
  ('luxe', 'Luxe', 'فخم', Color(0xFFC9A45C), Color(0xFF0E0E0E)),
  ('mode', 'Mode', 'موضة', Color(0xFF1D1D1D), Color(0xFFFAF7F4)),
  ('tech', 'Tech', 'تكنولوجيا', Color(0xFF2F80ED), Color(0xFF0B1220)),
  ('beaute', 'Beauté', 'تجميل', Color(0xFFE27396), Color(0xFFFFF5F7)),
  ('promo', 'Promo', 'تخفيضات', Color(0xFFE53935), Color(0xFFFFF8E6)),
  ('produit', 'Un produit', 'منتوج واحد', Color(0xFFF26B21), Color(0xFFFFFFFF)),
  ('magazine', 'Magazine', 'مجلّة', Color(0xFF8C2F39), Color(0xFFFBFAF7)),
  ('catalogue', 'Catalogue', 'كاتالوغ', Color(0xFF0EA5E9), Color(0xFFF3F5F8)),
  ('bijoux', 'Bijoux & montres', 'مصوغ وساعات', Color(0xFF1A1A1A), Color(0xFFFFFFFF)),
  ('enfants', 'Enfants', 'صغار', Color(0xFFFF7A59), Color(0xFFF0FAFF)),
  ('maison', 'Maison & déco', 'دار وديكور', Color(0xFF7A8B5C), Color(0xFFF6F1EA)),
  ('epicerie', 'Épicerie', 'عطّار', Color(0xFF2E9E4F), Color(0xFFF3FAF3)),
  ('aurora', 'Aurora', 'أورورا', Color(0xFF6D3BD8), Color(0xFFF6F4FF)),
  ('noir', 'Noir éditorial', 'أسود أنيق', Color(0xFFD4B483), Color(0xFF0A0A0A)),
  ('souk', 'Souk', 'سوق', Color(0xFFB5482F), Color(0xFFFBF4EA)),
  ('sport', 'Sport', 'رياضة', Color(0xFFFF4D00), Color(0xFFF2F2F2)),
  ('parfum', 'Parfum', 'عطور', Color(0xFF2B2A33), Color(0xFFF7F2EE)),
  ('electro', 'Électro', 'إلكترو', Color(0xFF0057FF), Color(0xFFF2F5FA)),
];
/// Modèles Pro : plusieurs sections prêtes (diaporama, onglets, offre, avis…).
const proTemplates = {'florale', 'elegance', 'mega', 'urban', 'unique', 'lancement'};
const _swatches = [
  '#1565D8', '#0B1F3A', '#F26B21', '#E53935', '#E27396', '#8C2F39', '#7C3AED', '#0EA5E9',
  '#18A058', '#2E9E4F', '#7A8B5C', '#C9A45C', '#B08D57', '#111111', '#FF7A59', '#F2A900',
];
const _fonts = ['Cairo', 'Tajawal', 'Almarai', 'Reem Kufi', 'El Messiri', 'Amiri', 'Baloo Bhaijaan 2', 'Poppins', 'Montserrat', 'Inter', 'Playfair Display', 'DM Serif Display', 'Marcellus', 'Lora'];

String get siteBase => _siteBase;

/// Domaine des boutiques (build avec --dart-define=SHOP_DOMAIN=lena.tn) : chaque boutique a son adresse nom.lena.tn.
/// Vide (aperçu) : l'adresse reste <site>/b/nom.
const kShopDomain = String.fromEnvironment('SHOP_DOMAIN');

/// Adresse publique d'une boutique (et d'un produit)
String shopUrl(String slug, {String? product}) {
  final s = Uri.encodeComponent(slug.toLowerCase());
  final p = product != null ? '/p/${Uri.encodeComponent(product)}' : '';
  return kShopDomain.isNotEmpty ? 'https://$s.$kShopDomain$p' : '$siteBase/b/$s$p';
}

String get _siteBase {
  final o = Uri.base;
  return o.scheme.startsWith('http') && o.host.isNotEmpty ? o.origin : kSiteUrl;
}

Color _hex(String? v, Color d) {
  final s = (v ?? '').replaceFirst('#', '');
  return s.length == 6 ? Color(int.parse('FF$s', radix: 16)) : d;
}

class MerchantSiteEditor extends StatefulWidget {
  const MerchantSiteEditor({super.key});
  @override
  State<MerchantSiteEditor> createState() => _MerchantSiteEditorState();
}

class _MerchantSiteEditorState extends State<MerchantSiteEditor> {
  bool _loading = true, _saved = false, _busy = false;
  String? _error;
  final _slug = TextEditingController();
  final _c = {for (final k in ['title', 'subtitle', 'announce', 'button', 'about', 'whatsapp', 'pixel_meta', 'pixel_tiktok']) k: TextEditingController()};
  String _tpl = 'classique';
  String? _color, _accent, _font, _featured;
  final _flags = <String, bool>{
    'show_trust': true, 'show_collections': true, 'show_reviews': true, 'show_search': true, 'show_categories': true, 'show_socials': true, 'show_whatsapp': true,
  };
  List<Map<String, dynamic>> _products = [];
  List<dynamic>? _sections; // gardées telles quelles : elles se modifient dans LENA Studio
  Map<String, dynamic>? _theme; // réglages avancés du modèle (LENA Studio)
  Map<String, dynamic> _stats = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_merchant_site'));
      try { _stats = asMap(await sb.rpc('mk_merchant_site_stats', params: {'p_days': 30})); } catch (_) {}
      final s = asMap(d['site']);
      setState(() {
        _slug.text = '${d['slug'] ?? ''}';
        _saved = d['saved'] == true;
        _tpl = '${s['template'] ?? 'classique'}';
        _color = s['color'] as String?;
        _accent = s['accent'] as String?;
        _font = s['font'] as String?;
        _featured = s['featured'] as String?;
        for (final k in _c.keys) {
          _c[k]!.text = '${s[k] ?? ''}';
        }
        for (final k in _flags.keys) {
          if (s[k] is bool) _flags[k] = s[k] as bool;
        }
        _products = asList(d['products']);
        _sections = s['sections'] is List ? s['sections'] as List : null;
        _theme = s['theme'] is Map ? Map<String, dynamic>.from(s['theme'] as Map) : null;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = errText(e); _loading = false; });
    }
  }

  Map<String, dynamic> get _site => {
        'template': _tpl,
        if (_color != null) 'color': _color,
        if (_accent != null) 'accent': _accent,
        if (_font != null) 'font': _font,
        if (_featured != null) 'featured': _featured,
        for (final e in _c.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.key == 'pixel_tiktok' ? e.value.text.trim().toUpperCase() : e.value.text.trim(),
        ..._flags,
        if (_sections != null) 'sections': _sections,
        if (_theme != null) 'theme': _theme,
      };

  String get _link => shopUrl(_slug.text.trim());

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_merchant_site_save', params: {'p_slug': _slug.text.trim().toLowerCase(), 'p_site': _site}),
        done: t('ws_saved'));
    if (!mounted) return;
    setState(() { _busy = false; if (ok) _saved = true; });
  }

  void _preview([String? tpl]) {
    final id = tpl ?? _tpl;
    final q = <String, String>{'t': id, if (_color != null) 'c': _color!, if (_accent != null) 'a': _accent!, if (_font != null) 'f': _font!};
    final qs = q.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    openUrl(_saved ? '$_link?$qs' : '$_siteBase/b/exemple?demo&$qs');
  }

  Widget _colorRow(String label, String? value, ValueChanged<String?> on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(label: Text(t('ws_default')), selected: value == null, onSelected: (_) => on(null)),
          for (final h in _swatches)
            InkWell(
              onTap: () => on(h),
              customBorder: const CircleBorder(),
              child: Container(
                width: 34, height: 34,
                decoration: BoxDecoration(
                  color: _hex(h, Colors.black), shape: BoxShape.circle,
                  border: Border.all(color: value == h ? cOrange : Colors.black12, width: value == h ? 3 : 1),
                ),
                child: value == h ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
              ),
            ),
        ]),
      ]);

  Widget _statsBox() {
    num n(String k) => (_stats[k] as num?) ?? 0;
    final clicks = n('order_clicks'), visits = n('visits');
    final rate = visits > 0 ? (clicks * 100 / visits).toStringAsFixed(1) : '0';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Box(children: [
        Text(tf('ws_stats', {'n': _stats['days'] ?? 30}), style: const TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        KpiGrid([
          Kpi('${n('visits')}', t('ws_k_visits'), color: cBlue),
          Kpi('${n('product_views')}', t('ws_k_views')),
          Kpi('${n('order_clicks')}', t('ws_k_clicks'), color: cOrange),
          Kpi('$rate %', t('ws_k_rate'), color: cGreen),
        ]),
      ]),
    );
  }

  Widget _field(String k, String label, {int lines = 1, int max = 160, TextInputType? type}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(controller: _c[k], maxLines: lines, maxLength: max, keyboardType: type, decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) {
    final ar = I18n.lang == 'ar';
    return Scaffold(
      appBar: AppBar(title: Text(t('ws_title'))),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(child: OutlinedButton.icon(onPressed: () => _preview(), icon: const Icon(Icons.visibility_rounded), label: Text(t('ws_preview')))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _save,
                      icon: const Icon(Icons.public_rounded),
                      label: Text(_saved ? t('ws_save') : t('ws_publish')),
                    ),
                  ),
                ]),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyState(_error!)
              : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
                  Box(color: cNavy, children: [
                    Text(t('ws_intro'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _slug,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9-]')), LengthLimitingTextInputFormatter(40)],
                      decoration: InputDecoration(
                        labelText: t('ws_slug'),
                        labelStyle: const TextStyle(color: Color(0xFFC9D7EC)),
                        prefixText: '/b/',
                        prefixStyle: const TextStyle(color: Color(0xFFC9D7EC)),
                        filled: true,
                        fillColor: Colors.white10,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: Text(_link, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFD9C4), fontWeight: FontWeight.w700))),
                      if (_saved) ...[
                        IconButton(
                          tooltip: t('tt_copy'),
                          icon: const Icon(Icons.copy_rounded, color: Colors.white),
                          onPressed: () { Clipboard.setData(ClipboardData(text: _link)); toast(context, t('copied')); },
                        ),
                        IconButton(tooltip: t('ws_open'), icon: const Icon(Icons.open_in_new_rounded, color: Colors.white), onPressed: () => openUrl(_link)),
                      ],
                    ]),
                    if (!_saved) Text(t('ws_not_yet'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12.5)),
                  ]),
                  if (_saved) _statsBox(),
                  Box(padding: const EdgeInsets.symmetric(horizontal: 4), children: [
                    ListTile(
                      leading: const Icon(Icons.dashboard_customize_rounded, color: cOrange),
                      title: Text(t('stu_open'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(t('stu_hint'), maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () async {
                        await openVisualStudio(context);
                        if (mounted) _load();
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.collections_bookmark_rounded, color: cOrange),
                      title: Text(t('co_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(t('co_entry_sub')),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantCollectionsScreen())),
                    ),
                  ]),
                  SectionTitle(tf('ws_templates', {'n': siteTemplates.length})),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: siteTemplates.length,
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.52),
                    itemBuilder: (_, i) {
                      final (id, fr, arName, color, bgc) = siteTemplates[i];
                      final on = id == _tpl;
                      return InkWell(
                        onTap: () => setState(() {
                          // Comme dans LENA Studio : un nouveau modèle reprend ses propres réglages avancés.
                          if (id != _tpl) _theme = null;
                          _tpl = id;
                        }),
                        onLongPress: () => _preview(id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: on ? cOrange : Colors.black12, width: on ? 3 : 1),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(
                              child: Container(
                                color: bgc,
                                child: Stack(fit: StackFit.expand, children: [
                                  Image.network(
                                    '$_siteBase/b/thumbs/$id${ar ? '-ar' : ''}.jpg',
                                    fit: BoxFit.cover,
                                    alignment: Alignment.topCenter,
                                    errorBuilder: (_, __, ___) => Center(child: Icon(Icons.web_rounded, color: color, size: 42)),
                                  ),
                                  if (proTemplates.contains(id))
                                    PositionedDirectional(
                                      top: 6,
                                      end: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(6)),
                                        child: const Text('PRO', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                                      ),
                                    ),
                                ]),
                              ),
                            ),
                            Container(
                              color: on ? cOrange : Theme.of(context).colorScheme.surface,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              child: Row(children: [
                                Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: Border.all(color: Colors.white))),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(ar ? arName : fr, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : null)),
                                ),
                                InkWell(onTap: () => _preview(id), child: Icon(Icons.visibility_outlined, size: 18, color: on ? Colors.white : cMuted)),
                              ]),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(t('ws_tpl_hint'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  SectionTitle(t('ws_style')),
                  Box(children: [
                    _colorRow(t('ws_color'), _color, (v) => setState(() => _color = v)),
                    const SizedBox(height: 14),
                    _colorRow(t('ws_accent'), _accent, (v) => setState(() => _accent = v)),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String?>(
                      value: _font,
                      decoration: InputDecoration(labelText: t('ws_font')),
                      items: [
                        DropdownMenuItem(value: null, child: Text(t('ws_default'))),
                        for (final f in _fonts) DropdownMenuItem(value: f, child: Text(f)),
                      ],
                      onChanged: (v) => setState(() => _font = v),
                    ),
                  ]),
                  SectionTitle(t('ws_texts')),
                  Box(children: [
                    _field('title', t('ws_f_title')),
                    _field('subtitle', t('ws_f_subtitle')),
                    _field('announce', t('ws_f_announce')),
                    _field('button', t('ws_f_button'), max: 40),
                    _field('about', t('ws_f_about'), lines: 4, max: 800),
                    _field('whatsapp', t('ws_f_whatsapp'), max: 15, type: TextInputType.phone),
                    if (_products.isNotEmpty)
                      DropdownButtonFormField<String?>(
                        value: _products.any((p) => '${p['id']}' == _featured) ? _featured : null,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: t('ws_featured'), helperText: t('ws_featured_hint'), helperMaxLines: 2),
                        items: [
                          DropdownMenuItem(value: null, child: Text(t('ws_auto'))),
                          for (final p in _products) DropdownMenuItem(value: '${p['id']}', child: Text('${p['name']}', overflow: TextOverflow.ellipsis)),
                        ],
                        onChanged: (v) => setState(() => _featured = v),
                      ),
                  ]),
                  SectionTitle(t('ws_ads')),
                  Box(children: [
                    Text(t('ws_ads_hint'), style: const TextStyle(color: cMuted, fontSize: 13)),
                    const SizedBox(height: 10),
                    _field('pixel_meta', t('ws_pixel_meta'), max: 20, type: TextInputType.number),
                    _field('pixel_tiktok', t('ws_pixel_tiktok'), max: 30),
                  ]),
                  SectionTitle(t('ws_blocks')),
                  Box(padding: const EdgeInsets.symmetric(vertical: 4), children: [
                    for (final e in {
                      'show_trust': t('ws_b_trust'),
                      'show_collections': t('ws_b_collections'),
                      'show_reviews': t('ws_b_reviews'),
                      'show_search': t('ws_b_search'),
                      'show_categories': t('ws_b_categories'),
                      'show_socials': t('ws_b_socials'),
                      'show_whatsapp': t('ws_b_whatsapp'),
                    }.entries)
                      SwitchListTile(value: _flags[e.key] ?? true, title: Text(e.value), onChanged: (v) => setState(() => _flags[e.key] = v)),
                  ]),
                  const SizedBox(height: 8),
                  Box(color: const Color(0xFFECFDF3), children: [
                    Text(t('ws_order_note'), style: const TextStyle(color: Color(0xFF166534), fontWeight: FontWeight.w600)),
                  ]),
                ]),
    );
  }
}

/// Carte d'accès au site dans l'onglet « Plus » du commerçant.
class MerchantSiteCard extends StatelessWidget {
  const MerchantSiteCard({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantSiteEditor())),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(colors: [Color(0xFF0B1F3A), Color(0xFF1565D8)]),
            ),
            child: Row(children: [
              const Icon(Icons.language_rounded, color: Colors.white, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('ws_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(tf('ws_card_sub', {'n': siteTemplates.length}), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 13)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ]),
          ),
        ),
      );
}
