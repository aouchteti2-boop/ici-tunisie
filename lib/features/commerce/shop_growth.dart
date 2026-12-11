import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/acting_shop.dart';
import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_errors.dart';
import 'commerce_products.dart' show CommerceProductsScreen;

// =====================================================================================
// Développer la boutique : page publique lena.tn/s/<adresse>, affiche QR, reconquête des clients.
// Outils du quotidien : vente au comptoir, bilan du jour, alertes de stock bas.
// =====================================================================================

String _money(num? v) => '${(v ?? 0).toStringAsFixed(3)} ${tr('tnd')}';

/// Bloc affiché dans le profil d'une boutique (rien pour les autres comptes).
class ShopGrowthSection extends StatefulWidget {
  const ShopGrowthSection({super.key});
  @override
  State<ShopGrowthSection> createState() => _ShopGrowthSectionState();
}

class _ShopGrowthSectionState extends State<ShopGrowthSection> {
  Map<String, dynamic>? _link;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_shop_link');
      if (mounted) setState(() {
        _link = r is Map ? Map<String, dynamic>.from(r) : null;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _link == null) return const SizedBox.shrink();
    final cashier = ActingShop.i.active && ActingShop.i.cashier;
    Widget row(IconData icon, String title, String sub, Widget page) => ListTile(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 21, color: AppColors.text),
          ),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(sub, style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          onTap: () => Navigator.push(context, LenaRoute(builder: (_) => page)).then((_) => _load()),
        );
    Widget group(String title, List<Widget> rows) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text(title.toUpperCase(),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .6, color: AppColors.textSecondary)),
            ),
            Container(
              decoration: BoxDecoration(
                  color: AppColors.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)),
              child: Column(children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i],
                  if (i < rows.length - 1) Divider(height: 1, indent: 66, color: AppColors.border),
                ]
              ]),
            ),
          ]),
        );
    return Column(children: [
      group(tr('sg_daily_title'), [
        row(Icons.point_of_sale_rounded, tr('sg_counter'), tr('sg_counter_sub'), const CounterSaleScreen()),
        row(Icons.insights_rounded, tr('sg_report'), tr('sg_report_sub'), const DailyReportScreen()),
      ]),
      if (!cashier)
        group(tr('sg_grow_title'), [
          row(Icons.public_rounded, tr('sg_page'), _link!['url'] as String? ?? '', const ShopPageScreen()),
          row(Icons.favorite_border_rounded, tr('sg_winback'), tr('sg_winback_sub'), const WinbackScreen()),
        ]),
    ]);
  }
}

// ------------------------------------------------------------------ Page publique + affiche QR
class ShopPageScreen extends StatefulWidget {
  const ShopPageScreen({super.key});
  @override
  State<ShopPageScreen> createState() => _ShopPageScreenState();
}

class _ShopPageScreenState extends State<ShopPageScreen> {
  Map<String, dynamic>? _l;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_shop_link');
      if (mounted) setState(() => _l = r is Map ? Map<String, dynamic>.from(r) : {});
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  String get _url => '${_l?['url'] ?? ''}';

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _url));
    if (mounted) showMsg(context, tr('share_copied'));
  }

  Future<void> _whatsapp() async {
    final text = '${tr('sg_share_text').replaceAll('{shop}', '${_l?['name'] ?? ''}')} $_url';
    await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication);
  }

  Future<void> _open() => launchUrl(Uri.parse(_url), mode: LaunchMode.externalApplication);

  Future<void> _edit() async {
    final c = TextEditingController(text: '${_l?['slug'] ?? ''}');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sg_edit_title')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('sg_edit_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            maxLength: 40,
            decoration: const InputDecoration(prefixText: 'lena.tn/s/'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('save'))),
        ],
      ),
    );
    if (v == null || v.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await supabase.rpc('commerce_set_slug', params: {'p_slug': v.trim()});
      if (mounted) setState(() => _l = Map<String, dynamic>.from(r as Map));
      if (mounted) showMsg(context, tr('saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Affiche A4 aux couleurs Lena : haut bleu Sidi Bou Saïd avec le logo, gros QR dans une carte blanche,
  /// nom de la boutique, 3 étapes, bandeau bleu nuit en bas. Bilingue français / arabe.
  Future<Uint8List> _posterBytes() async {
    final latin = await PdfGoogleFonts.interRegular();
    final latinBold = await PdfGoogleFonts.interBold();
    final latinBlack = await PdfGoogleFonts.interExtraBold();
    final arabic = await PdfGoogleFonts.cairoRegular();
    final arabicBold = await PdfGoogleFonts.cairoBold();
    final logo = pw.MemoryImage((await rootBundle.load('assets/brand/lena_logo.png')).buffer.asUint8List());
    final name = '${_l?['name'] ?? ''}'.trim();
    final shortUrl = _url.replaceFirst('https://', '');
    final doc = pw.Document();
    const ink = PdfColor.fromInt(0xFF0B1F3A);
    const blue = PdfColor.fromInt(0xFF1565D8);
    const blueDeep = PdfColor.fromInt(0xFF0E4FB0);
    const orange = PdfColor.fromInt(0xFFF2551D);
    const grey = PdfColor.fromInt(0xFF5F6B7A);
    const soft = PdfColor.fromInt(0xFFEEF3FB);
    pw.Widget ar(String s, {double size = 14, PdfColor color = ink, bool bold = false}) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Text(s, style: pw.TextStyle(font: bold ? arabicBold : arabic, fontSize: size, color: color)),
        );
    pw.Widget circle(double d, PdfColor c, double o) =>
        pw.Opacity(opacity: o, child: pw.Container(width: d, height: d, decoration: pw.BoxDecoration(color: c, shape: pw.BoxShape.circle)));
    pw.Widget step(String n, PdfColor c, String fr, String arTxt) => pw.Expanded(
          child: pw.Container(
            margin: const pw.EdgeInsets.symmetric(horizontal: 6),
            padding: const pw.EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            decoration: pw.BoxDecoration(color: soft, borderRadius: pw.BorderRadius.circular(18)),
            child: pw.Column(children: [
              pw.Container(
                width: 34,
                height: 34,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(color: c, shape: pw.BoxShape.circle),
                child: pw.Text(n, style: pw.TextStyle(font: latinBlack, color: PdfColors.white, fontSize: 16)),
              ),
              pw.SizedBox(height: 8),
              pw.Text(fr, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: latinBold, fontSize: 13, color: ink)),
              pw.SizedBox(height: 2),
              ar(arTxt, size: 12, color: grey),
            ]),
          ),
        );
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      theme: pw.ThemeData.withFont(base: latin, bold: latinBold, fontFallback: [arabic, arabicBold]),
      build: (_) => pw.Stack(children: [
        // Fond : haut bleu avec bulles, bas blanc
        pw.Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: pw.Container(
            height: 430,
            decoration: const pw.BoxDecoration(
              gradient: pw.LinearGradient(begin: pw.Alignment.topLeft, end: pw.Alignment.bottomRight, colors: [blue, blueDeep, ink]),
              borderRadius: pw.BorderRadius.only(bottomLeft: pw.Radius.circular(48), bottomRight: pw.Radius.circular(48)),
            ),
          ),
        ),
        pw.Positioned(right: -60, top: -50, child: circle(220, orange, 0.85)),
        pw.Positioned(left: -70, top: 200, child: circle(200, PdfColors.white, 0.10)),
        pw.Positioned(right: 70, top: 300, child: circle(70, PdfColors.white, 0.12)),
        // Contenu
        pw.Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: 0,
          child: pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(40, 34, 40, 0),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
              pw.Row(children: [
                pw.Image(logo, width: 64),
                pw.Spacer(),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(20)),
                  child: pw.Text('lena.tn', style: pw.TextStyle(font: latinBold, color: blue, fontSize: 13)),
                ),
              ]),
              pw.SizedBox(height: 18),
              pw.Text('Commandez chez nous', style: pw.TextStyle(font: latinBlack, color: PdfColors.white, fontSize: 38, letterSpacing: -0.8)),
              ar('أطلب منّا على لنا', size: 28, color: PdfColors.white, bold: true),
              pw.SizedBox(height: 6),
              pw.Text('Livraison ou retrait  ·  Paiement en ligne ou en espèces',
                  style: const pw.TextStyle(color: PdfColor.fromInt(0xFFD6E4FA), fontSize: 12.5)),
              pw.SizedBox(height: 20),
              // QR dans une carte blanche, avec l'étiquette orange
              pw.Container(
                padding: const pw.EdgeInsets.fromLTRB(22, 16, 22, 22),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  borderRadius: pw.BorderRadius.circular(30),
                  border: pw.Border.all(color: PdfColors.white, width: 2),
                  boxShadow: const [pw.BoxShadow(color: PdfColor(0.04, 0.12, 0.23, 0.25), blurRadius: 18, offset: PdfPoint(0, 8))],
                ),
                child: pw.Column(children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: pw.BoxDecoration(color: orange, borderRadius: pw.BorderRadius.circular(20)),
                    child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                      pw.Text('SCANNEZ-MOI', style: pw.TextStyle(font: latinBlack, color: PdfColors.white, fontSize: 12, letterSpacing: 1.5)),
                      pw.Text('  ·  ', style: const pw.TextStyle(color: PdfColors.white, fontSize: 12)),
                      ar('اسكاني', size: 12, color: PdfColors.white, bold: true),
                    ]),
                  ),
                  pw.SizedBox(height: 14),
                  pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: _url, width: 230, height: 230, color: ink),
                ]),
              ),
              pw.SizedBox(height: 22),
              pw.Text(name.isEmpty ? 'Lena' : name,
                  textAlign: pw.TextAlign.center, maxLines: 2,
                  style: pw.TextStyle(font: latinBlack, fontSize: 30, color: ink, letterSpacing: -0.5)),
              pw.SizedBox(height: 4),
              pw.Text(shortUrl, style: pw.TextStyle(font: latinBold, fontSize: 14, color: blue)),
              pw.SizedBox(height: 22),
              pw.Row(children: [
                step('1', blue, 'Scannez le code', 'اسكاني الكود'),
                step('2', orange, 'Choisissez vos produits', 'اختار اللي تحب'),
                step('3', ink, 'Livré ou à retirer', 'توصيل ولا تهزّها'),
              ]),
              pw.Spacer(),
            ]),
          ),
        ),
        // Bandeau du bas
        pw.Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: pw.Container(
            color: ink,
            padding: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 16),
            child: pw.Row(children: [
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text('Les commerces, les pros et la livraison de votre quartier',
                      style: pw.TextStyle(font: latinBold, color: PdfColors.white, fontSize: 11.5)),
                  ar('الحوانت، الصنايعية والتوصيل في حومتك', size: 11, color: const PdfColor.fromInt(0xFFB9C3D3)),
                ]),
              ),
              pw.Text('lena.tn', style: pw.TextStyle(font: latinBlack, color: orange, fontSize: 18)),
            ]),
          ),
        ),
      ]),
    ));
    return doc.save();
  }

  Future<void> _poster({required bool share}) async {
    setState(() => _busy = true);
    try {
      final slug = '${_l?['slug'] ?? 'lena'}';
      if (share) {
        await Printing.sharePdf(bytes: await _posterBytes(), filename: 'affiche-lena-$slug.pdf');
      } else {
        await Printing.layoutPdf(onLayout: (_) => _posterBytes(), name: 'affiche-lena-$slug.pdf');
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('sg_page'))),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
              if (l['public'] != true)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    const Icon(Icons.info_outline_rounded),
                    const SizedBox(width: 10),
                    Expanded(child: Text(tr('sg_not_public'))),
                  ]),
                ),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(24)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('sg_your_link'), style: const TextStyle(color: Color(0xFFB4B4BA), fontSize: 13)),
                  const SizedBox(height: 6),
                  SelectableText(_url.replaceFirst('https://', ''),
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 14),
                  Text(tr('sg_link_hint'), style: const TextStyle(color: Color(0xFFB4B4BA), fontSize: 13.5)),
                ]),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 10, children: [
                _chipBtn(Icons.copy_rounded, tr('share_copy'), _copy),
                _chipBtn(Icons.chat_rounded, tr('share_whatsapp'), _whatsapp),
                _chipBtn(Icons.open_in_new_rounded, tr('sg_open'), _open),
                _chipBtn(Icons.edit_outlined, tr('sg_edit'), _busy ? null : _edit),
              ]),
              const SizedBox(height: 26),
              Text(tr('sg_poster_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(tr('sg_poster_sub'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 14),
              AppButton(label: tr('sg_poster_print'), icon: Icons.print_rounded, loading: _busy, onPressed: () => _poster(share: false)),
              const SizedBox(height: 10),
              AppButton(label: tr('sg_poster_share'), icon: Icons.ios_share_rounded, secondary: true, onPressed: _busy ? null : () => _poster(share: true)),
            ]),
    );
  }

  Widget _chipBtn(IconData icon, String label, VoidCallback? onTap) => OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      );
}

// ------------------------------------------------------------------ Reconquête des clients
class WinbackScreen extends StatefulWidget {
  const WinbackScreen({super.key});
  @override
  State<WinbackScreen> createState() => _WinbackScreenState();
}

class _WinbackScreenState extends State<WinbackScreen> {
  Map<String, dynamic>? _s;
  bool _enabled = false;
  int _days = 30;
  final _msg = TextEditingController();
  final _code = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await supabase.rpc('commerce_winback_get') as Map);
      if (!mounted) return;
      setState(() {
        _s = r;
        _enabled = r['enabled'] == true;
        _days = (r['days'] as num?)?.toInt() ?? 30;
        if (_msg.text.isEmpty) _msg.text = (r['message'] as String?)?.isNotEmpty == true ? r['message'] as String : tr('wb_default_msg');
        _code.text = (r['coupon_code'] as String?) ?? '';
      });
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final r = await supabase.rpc('commerce_winback_set', params: {
        'p_enabled': _enabled,
        'p_days': _days,
        'p_message': _msg.text.trim(),
        'p_coupon_code': _code.text.trim().isEmpty ? null : _code.text.trim(),
      });
      if (mounted) setState(() => _s = Map<String, dynamic>.from(r as Map));
      if (mounted) showMsg(context, tr('saved'));
    } on PostgrestException catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _stat(String v, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
          child: Column(children: [
            Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('sg_winback'))),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
              Text(tr('wb_intro'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 14),
              Row(children: [
                _stat('${s['eligible_now'] ?? 0}', tr('wb_eligible')),
                const SizedBox(width: 8),
                _stat('${s['sent_30d'] ?? 0}', tr('wb_sent')),
                const SizedBox(width: 8),
                _stat('${s['came_back_30d'] ?? 0}', tr('wb_back')),
              ]),
              const SizedBox(height: 16),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
                title: Text(tr('wb_enable'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(tr('wb_enable_sub')),
              ),
              const SizedBox(height: 8),
              Text(tr('wb_after'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final d in const [21, 30, 45, 60, 90])
                  ChoiceChip(
                    label: Text('$d ${tr('rem_days')}'),
                    selected: _days == d,
                    onSelected: (_) => setState(() => _days = d),
                  ),
              ]),
              const SizedBox(height: 18),
              TextField(
                controller: _msg,
                maxLength: 200,
                maxLines: 3,
                decoration: InputDecoration(labelText: tr('wb_message'), border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: tr('wb_code'), helperText: tr('wb_code_hint'), border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 20),
              AppButton(label: tr('save'), icon: Icons.check_rounded, loading: _saving, onPressed: _save),
              const SizedBox(height: 12),
              Text(tr('wb_rules'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ]),
    );
  }
}

// ------------------------------------------------------------------ Vente au comptoir (caisse)
class CounterSaleScreen extends StatefulWidget {
  const CounterSaleScreen({super.key});
  @override
  State<CounterSaleScreen> createState() => _CounterSaleScreenState();
}

class _CounterSaleScreenState extends State<CounterSaleScreen> {
  List<DbRow> _products = [];
  final Map<String, int> _cart = {};
  String _q = '';
  bool _loading = true;
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase
          .from('commerce_products')
          .select('id, title, price, stock, image_path')
          .eq('commerce_id', myUid)
          .eq('is_active', true)
          .isFilter('deleted_at', null)
          .order('title');
      if (mounted) setState(() {
        _products = List<DbRow>.from(r);
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  DbRow? _p(String id) => _products.where((p) => p['id'] == id).firstOrNull;
  num get _total => _cart.entries.fold<num>(0, (a, e) => a + ((_p(e.key)?['price'] as num?) ?? 0) * e.value);
  int get _count => _cart.values.fold(0, (a, b) => a + b);

  void _add(DbRow p) {
    final stock = p['stock'] as int?;
    final cur = _cart[p['id']] ?? 0;
    if (stock != null && cur >= stock) {
      showMsg(context, tr('cs_no_more'), error: true);
      return;
    }
    tapFeedback();
    setState(() => _cart[p['id'] as String] = cur + 1);
  }

  void _remove(String id) => setState(() {
        final v = (_cart[id] ?? 0) - 1;
        if (v <= 0) {
          _cart.remove(id);
        } else {
          _cart[id] = v;
        }
      });

  Future<void> _pay(String method) async {
    if (_cart.isEmpty) return;
    setState(() => _paying = true);
    try {
      final r = Map<String, dynamic>.from(await supabase.rpc('commerce_counter_sale', params: {
        'p_items': [for (final e in _cart.entries) {'product_id': e.key, 'quantity': e.value}],
        'p_payment': method,
      }) as Map);
      if (!mounted) return;
      setState(() => _cart.clear());
      await _load();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, size: 40),
          title: Text('${tr('cs_done')} · ${r['number']}'),
          content: Text(_money(r['total'] as num?), textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cs_next')))],
        ),
      );
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty
        ? _products
        : _products.where((p) => '${p['title']}'.toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('sg_counter')), actions: [
        IconButton(
          tooltip: tr('cs_history'),
          icon: const Icon(Icons.receipt_long_rounded),
          onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const CounterHistoryScreen())).then((_) => _load()),
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(
                    hintText: tr('cs_search'),
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(child: Text(tr('cs_empty'), style: TextStyle(color: AppColors.textSecondary)))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 170, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.25),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final p = list[i];
                          final n = _cart[p['id']] ?? 0;
                          final stock = p['stock'] as int?;
                          final out = stock != null && stock <= 0;
                          return Material(
                            color: n > 0 ? AppColors.primary : AppColors.card,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: out ? null : () => _add(p),
                              onLongPress: n > 0 ? () => _remove(p['id'] as String) : null,
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Expanded(
                                    child: Text('${p['title']}',
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: n > 0 ? AppColors.onPrimary : (out ? AppColors.textSecondary : AppColors.text))),
                                  ),
                                  Row(children: [
                                    Text(_money(p['price'] as num?),
                                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: n > 0 ? AppColors.onPrimary : AppColors.text)),
                                    const Spacer(),
                                    if (n > 0)
                                      CircleAvatar(
                                          radius: 12,
                                          backgroundColor: AppColors.onPrimary,
                                          child: Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)))
                                    else if (stock != null)
                                      Text(out ? tr('cs_out') : '$stock', style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                                  ]),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (_cart.isNotEmpty)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
                    child: Column(children: [
                      Row(children: [
                        Text('$_count ${tr('cs_items')}', style: TextStyle(color: AppColors.textSecondary)),
                        const Spacer(),
                        TextButton(onPressed: () => setState(() => _cart.clear()), child: Text(tr('cs_clear'))),
                        Text(_money(_total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                      ]),
                      Text(tr('cs_long_press'), style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                            child: AppButton(
                                label: tr('cs_cash'), icon: Icons.payments_rounded, loading: _paying, onPressed: () => _pay('cash'))),
                        const SizedBox(width: 10),
                        Expanded(
                            child: AppButton(
                                label: tr('cs_card'),
                                icon: Icons.credit_card_rounded,
                                secondary: true,
                                onPressed: _paying ? null : () => _pay('card'))),
                      ]),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

class CounterHistoryScreen extends StatefulWidget {
  const CounterHistoryScreen({super.key});
  @override
  State<CounterHistoryScreen> createState() => _CounterHistoryScreenState();
}

class _CounterHistoryScreenState extends State<CounterHistoryScreen> {
  List<DbRow>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('commerce_counter_sales_list');
      if (mounted) setState(() => _rows = List<DbRow>.from(r as List));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _cancel(DbRow s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('cs_cancel_q')),
        content: Text('${s['number']} · ${_money(s['total'] as num?)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('cs_cancel'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('commerce_counter_sale_cancel', params: {'p_sale': s['id']});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('cs_history'))),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : rows.isEmpty
              ? Center(child: Text(tr('cs_none_today'), style: TextStyle(color: AppColors.textSecondary)))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final s = rows[i];
                    final cancelled = s['cancelled_at'] != null;
                    final at = DateTime.tryParse('${s['created_at']}')?.toLocal();
                    final items = (s['items'] as List).map((e) => '${e['quantity']}× ${e['title']}').join(', ');
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                          color: AppColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(
                                '${s['number']} · ${at == null ? '' : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}'} · ${tr(s['payment'] == 'card' ? 'cs_card' : 'cs_cash')}',
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(items, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                          ]),
                        ),
                        const SizedBox(width: 10),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(_money(s['total'] as num?),
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, decoration: cancelled ? TextDecoration.lineThrough : null)),
                          if (cancelled)
                            Text(tr('cs_cancelled'), style: TextStyle(fontSize: 12, color: AppColors.textSecondary))
                          else
                            TextButton(onPressed: () => _cancel(s), child: Text(tr('cs_cancel'))),
                        ]),
                      ]),
                    );
                  },
                ),
    );
  }
}

// ------------------------------------------------------------------ Bilan du jour + réglages
class DailyReportScreen extends StatefulWidget {
  final DateTime? date;
  const DailyReportScreen({super.key, this.date});
  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen> {
  late DateTime _day = widget.date ?? DateTime.now();
  Map<String, dynamic>? _r;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String get _iso => '${_day.year}-${_day.month.toString().padLeft(2, '0')}-${_day.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await supabase.rpc('commerce_daily_report', params: {'p_date': _iso});
      if (mounted) setState(() => _r = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shift(int d) {
    final n = _day.add(Duration(days: d));
    if (n.isAfter(DateTime.now())) return;
    setState(() => _day = n);
    _load();
  }

  Future<void> _settings() async {
    Map<String, dynamic> s;
    try {
      s = Map<String, dynamic>.from(await supabase.rpc('commerce_tools_get') as Map);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
      return;
    }
    if (!mounted) return;
    var daily = s['daily_report'] != false;
    var thr = (s['low_stock_threshold'] as num?)?.toInt() ?? 3;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('dr_settings'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: daily,
                onChanged: (v) => set(() => daily = v),
                title: Text(tr('dr_evening')),
                subtitle: Text(tr('dr_evening_sub')),
              ),
              const SizedBox(height: 6),
              Text(tr('dr_threshold'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(tr('dr_threshold_sub'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              Row(children: [
                IconButton(onPressed: thr > 0 ? () => set(() => thr--) : null, icon: const Icon(Icons.remove_circle_outline)),
                Text(thr == 0 ? tr('dr_off') : '$thr', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                IconButton(onPressed: thr < 1000 ? () => set(() => thr++) : null, icon: const Icon(Icons.add_circle_outline)),
              ]),
              const SizedBox(height: 10),
              AppButton(
                label: tr('save'),
                icon: Icons.check_rounded,
                onPressed: () async {
                  try {
                    await supabase.rpc('commerce_tools_set', params: {'p_daily_report': daily, 'p_low_stock_threshold': thr});
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) showMsg(context, tr('saved'));
                    _load();
                  } catch (e) {
                    if (mounted) showMsg(context, proErrMsg(e), error: true);
                  }
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _kpi(String label, String value, {String? sub, bool big = false}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: big ? AppColors.ink : AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: big ? null : Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12.5, color: big ? const Color(0xFFB4B4BA) : AppColors.textSecondary)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: big ? 30 : 20, fontWeight: FontWeight.w900, color: big ? Colors.white : AppColors.text)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 12, color: big ? const Color(0xFFB4B4BA) : AppColors.textSecondary)),
          ],
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final today = DateUtils.isSameDay(_day, DateTime.now());
    final dateLabel = today ? tr('today') : MaterialLocalizations.of(context).formatMediumDate(_day);
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('sg_report')), actions: [
        IconButton(tooltip: tr('dr_settings'), icon: const Icon(Icons.tune_rounded), onPressed: _settings),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          Row(children: [
            IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(child: Text(dateLabel, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            IconButton(onPressed: today ? null : () => _shift(1), icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          const SizedBox(height: 8),
          if (_loading && r == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (r != null) ...[
            _kpi(tr('dr_revenue'), _money(r['revenue'] as num?), sub: tr('dr_revenue_sub'), big: true),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.55,
              children: [
                _kpi(tr('dr_orders'), '${r['orders']}', sub: '${r['completed']} ${tr('dr_completed')} · ${r['cancelled']} ${tr('dr_cancelled')}'),
                _kpi(tr('dr_counter'), '${r['counter_count']}', sub: _money(r['counter_total'] as num?)),
                _kpi(tr('dr_cash'), _money(((r['orders_cash'] as num?) ?? 0) + ((r['counter_cash'] as num?) ?? 0)), sub: tr('dr_cash_sub')),
                _kpi(tr('dr_online'), _money(((r['orders_online'] as num?) ?? 0) + ((r['counter_card'] as num?) ?? 0)), sub: tr('dr_online_sub')),
                _kpi(tr('dr_new_clients'), '${r['new_clients']}'),
                _kpi(tr('dr_in_progress'), '${r['in_progress']}'),
              ],
            ),
            const SizedBox(height: 18),
            Text(tr('dr_top'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if ((r['top_products'] as List).isEmpty)
              Text(tr('dr_no_sales'), style: TextStyle(color: AppColors.textSecondary))
            else
              for (final (i, t) in (r['top_products'] as List).indexed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(backgroundColor: AppColors.surface, child: Text('${i + 1}', style: TextStyle(color: AppColors.text))),
                  title: Text('${t['title']}'),
                  subtitle: Text('${(t['qty'] as num).toInt()} ${tr('cs_items')}'),
                  trailing: Text(_money(t['amount'] as num?), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            if (((r['low_stock'] as num?) ?? 0) > 0) ...[
              const SizedBox(height: 12),
              Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  leading: const Icon(Icons.inventory_2_outlined),
                  title: Text(tr('dr_low_stock').replaceAll('{n}', '${r['low_stock']}')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const CommerceProductsScreen())),
                ),
              ),
            ],
          ],
        ]),
      ),
    );
  }
}
