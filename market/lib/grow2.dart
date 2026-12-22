// LENA – lot 2 : parrainage, import depuis des posts, signature, photo du colis, étiquettes en série, rapport PDF.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'core.dart';
import 'launch.dart' show appVisible;
import 'grow.dart';
import 'i18n.dart';
import 'more.dart' show kSiteUrl;
import 'trust.dart' show readLink, uploadDataImage;

// ================================================================ 3. Inviter un ami
/// Code ami reçu par lien (?ref=…), proposé dans l'écran « Inviter un ami »
String? pendingRef;

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  late Future<List<Object?>> _f = _load();
  Future<List<Object?>> _load() => Future.wait([sb.rpc('mk_my_referral'), sb.rpc('mk_my_codes')]);
  final _friend = TextEditingController(text: pendingRef ?? '');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('rf_title'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final r = asMap(s.data![0]), codes = asList(s.data![1]);
            final code = '${r['code'] ?? ''}';
            final msg = tf('rf_share_msg', {'code': code, 'v': r['reward'], 'url': '$kSiteUrl/?ref=$code'});
            return ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF1B3F72), cNavy], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.card_giftcard_rounded, color: cPeach, size: 34),
                  const SizedBox(height: 8),
                  Text(tf('rf_head', {'v': r['reward']}), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 20)),
                  const SizedBox(height: 4),
                  Text(t('rf_sub'), style: const TextStyle(color: Color(0xFFC9D7EC))),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      Expanded(child: Text(code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, letterSpacing: 3, color: cNavy))),
                      IconButton(tooltip: t('tt_copy'), onPressed: () { Clipboard.setData(ClipboardData(text: code)); toast(context, t('copied')); }, icon: const Icon(Icons.copy_rounded, color: cNavy)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: cGreen, minimumSize: const Size.fromHeight(48)),
                    onPressed: () => openUrl('https://wa.me/?text=${Uri.encodeComponent(msg)}'),
                    icon: const Icon(Icons.chat_rounded),
                    label: Text(t('rf_whatsapp')),
                  ),
                  const SizedBox(height: 8),
                  Text(tf('rf_stats', {'f': r['friends'], 'r': r['rewarded']}), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12.5)),
                ]),
              ),
              const SizedBox(height: 12),
              if (r['can_apply'] == true)
                Box(children: [
                  Text(t('rf_have_code'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: TextField(controller: _friend, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(hintText: t('rf_friend_code')))),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        if (await run(context, () => sb.rpc('mk_referral_apply', params: {'p_code': _friend.text}), done: t('rf_applied'))) {
                          setState(() => _f = _load());
                        }
                      },
                      child: Text(t('ok')),
                    ),
                  ]),
                ]),
              if (codes.isNotEmpty) ...[
                SectionTitle(t('rf_my_codes')),
                for (final c in codes)
                  Box(padding: const EdgeInsets.all(8), children: [
                    ListTile(
                      leading: Icon(c['used'] == true ? Icons.check_circle_rounded : Icons.local_offer_rounded, color: c['used'] == true ? cMuted : cOrange),
                      title: Text('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
                      subtitle: Text(c['used'] == true ? t('rf_used') : '-${money(c['value'])} · ${t('rf_valid_until')} ${'${c['ends_at'] ?? ''}'.split('T').first}'),
                      trailing: c['used'] == true ? null : IconButton(tooltip: t('tt_copy'), icon: const Icon(Icons.copy_rounded), onPressed: () {
                        Clipboard.setData(ClipboardData(text: '${c['code']}'));
                        toast(context, t('copied'));
                      }),
                    ),
                  ]),
              ],
            ]);
          },
        ),
      );
}

// ================================================================ 8. Importer des produits depuis des posts (plusieurs liens)
class ImportPostsScreen extends StatefulWidget {
  const ImportPostsScreen({super.key});
  @override
  State<ImportPostsScreen> createState() => _ImportPostsScreenState();
}

class _ImportPostsScreenState extends State<ImportPostsScreen> {
  final _links = TextEditingController();
  bool _busy = false;
  final List<(String, bool, String)> _log = [];

  Future<void> _go() async {
    final links = RegExp(r'https?://\S+').allMatches(_links.text).map((m) => m.group(0)!).toSet().take(30).toList();
    if (links.isEmpty) return toast(context, t('se_no_link'), error: true);
    setState(() { _busy = true; _log.clear(); });
    for (final l in links) {
      try {
        final d = await readLink(context, l);
        if (d == null) throw Exception(t('read_fail'));
        final title = '${d['title'] ?? ''}'.trim();
        final text = '${d['text'] ?? ''}'.trim();
        final name = (title.isNotEmpty && title.length <= 120 ? title : text.split('\n').first).trim();
        if (name.length < 2) throw Exception(t('read_fail'));
        final img = await uploadDataImage(d['image'] as String?);
        final cur = '${d['currency'] ?? ''}'.toUpperCase();
        final price = d['price'] is num && (cur.isEmpty || cur == 'TND' || cur == 'DT') ? d['price'] as num : 1;
        await sb.rpc('mk_product_save', params: {
          'p_id': null, 'p_name': name.length > 120 ? name.substring(0, 120) : name, 'p_description': text.length > 1500 ? text.substring(0, 1500) : text,
          'p_category': null, 'p_price': price, 'p_old_price': null, 'p_stock': 1, 'p_images': [if (img != null) img],
          'p_specs': [], 'p_variants': [], 'p_active': false,
        });
        _log.add((name, true, price == 1 ? t('ip_check_price') : money(price)));
      } catch (e) {
        _log.add((l, false, errText(e)));
      }
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('ip_title'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Box(color: cSoft, children: [Text(t('ip_sub'))]),
          TextField(controller: _links, minLines: 5, maxLines: 12, keyboardType: TextInputType.multiline,
              decoration: InputDecoration(hintText: 'https://www.instagram.com/p/…\nhttps://www.facebook.com/…', labelText: t('ip_links'))),
          const SizedBox(height: 12),
          MainButton(t('ip_go'), busy: _busy, color: cOrange, icon: Icons.download_rounded, onPressed: _go),
          const SizedBox(height: 12),
          for (final (name, ok, info) in _log)
            ListTile(
              dense: true,
              leading: Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? cGreen : cRed),
              title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(info),
            ),
          if (_log.isNotEmpty && !_busy) Box(color: const Color(0xFFFFF3EC), children: [Text(t('ip_done'))]),
        ]),
      );
}

// ================================================================ 12. Signature à la livraison
class SignaturePad extends StatefulWidget {
  final ValueChanged<bool> onChanged;
  const SignaturePad({super.key, required this.onChanged});
  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  final List<List<Offset>> _lines = [];
  Size _size = Size.zero;

  bool get isEmpty => _lines.every((l) => l.length < 2);

  void clear() {
    setState(() => _lines.clear());
    widget.onChanged(false);
  }

  Future<Uint8List?> png() async {
    if (isEmpty) return null;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Offset.zero & _size, Paint()..color = Colors.white);
    _SigPainter(_lines).paint(c, _size);
    final img = await rec.endRecording().toImage(_size.width.ceil(), _size.height.ceil());
    final b = await img.toByteData(format: ui.ImageByteFormat.png);
    return b?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        _size = Size(c.maxWidth, 160);
        return Container(
          height: 160,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: cLine, width: 1.5)),
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              _DrawGesture: GestureRecognizerFactoryWithHandlers<_DrawGesture>(
                () => _DrawGesture(),
                (r) {
                  r.onStart = (d) => setState(() => _lines.add([d.localPosition]));
                  r.onUpdate = (d) {
                    if (_lines.isEmpty) _lines.add([d.localPosition]);
                    setState(() => _lines.last.add(d.localPosition));
                    widget.onChanged(true);
                  };
                },
              ),
            },
            child: ClipRRect(borderRadius: BorderRadius.circular(16), child: CustomPaint(painter: _SigPainter(_lines), size: Size.infinite)),
          ),
        );
      });
}

/// Le doigt dessine tout de suite : la feuille ne défile pas et ne se ferme pas pendant la signature.
class _DrawGesture extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _SigPainter extends CustomPainter {
  final List<List<Offset>> lines;
  _SigPainter(this.lines);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = cNavy
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final l in lines) {
      for (var i = 1; i < l.length; i++) {
        c.drawLine(l[i - 1], l[i], p);
      }
    }
  }

  @override
  bool shouldRepaint(_SigPainter old) => true;
}

Future<String?> uploadSignature(Uint8List bytes) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) return null;
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}-signature.png';
  await sb.storage.from('mk-private').uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/png'));
  return path;
}

// ================================================================ 6. Photo du colis (commerçant) + voir les preuves
class PackPhotoBox extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback onDone;
  const PackPhotoBox({super.key, required this.order, required this.onDone});
  @override
  Widget build(BuildContext context) {
    final viewer = '${order['viewer']}';
    final status = '${order['status']}';
    final photo = '${order['pack_photo'] ?? ''}';
    final sig = '${order['signature_path'] ?? ''}';
    final canAdd = viewer == 'merchant' && const ['accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver'].contains(status);
    if (!canAdd && photo.isEmpty && sig.isEmpty) return const SizedBox.shrink();
    return Box(children: [
      Row(children: [
        const Icon(Icons.inventory_2_outlined, color: cOrange),
        const SizedBox(width: 8),
        Expanded(child: Text(t('pp_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
      ]),
      if (canAdd && photo.isEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(t('pp_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (photo.isNotEmpty)
          OutlinedButton.icon(onPressed: () => openPrivate(photo), icon: const Icon(Icons.photo_rounded), label: Text(t('pp_see'))),
        if (canAdd)
          FilledButton.icon(
            onPressed: () async {
              final p = await pickAndUpload(context, bucket: 'mk-private');
              if (p == null || !context.mounted) return;
              if (await run(context, () => sb.rpc('mk_merchant_pack_photo', params: {'p_id': order['id'], 'p_path': p}), done: t('saved'))) onDone();
            },
            icon: const Icon(Icons.photo_camera_rounded),
            label: Text(photo.isEmpty ? t('pp_add') : t('pp_replace')),
          ),
        if (sig.isNotEmpty)
          OutlinedButton.icon(
              onPressed: () => openPrivate(sig),
              icon: Icon(const ['failed', 'refused', 'returned', 'return_requested'].contains(status) && order['cod_collected_at'] == null ? Icons.photo_camera_back_rounded : Icons.draw_rounded),
              label: Text(t(const ['failed', 'refused'].contains(status) ? 'pp_proof' : 'pp_signature'))),
      ]),
    ]);
  }
}

Future<void> openPrivate(String path) async {
  try {
    await openUrl(await sb.storage.from('mk-private').createSignedUrl(path, 600));
  } catch (e, st) { logError(e, 'grow2', st); }
}

// ================================================================ 10. Étiquettes en série + liste d'enlèvement
Future<void> parcelLabelsPdf(BuildContext context, List<String> orderIds) async {
  if (orderIds.isEmpty) return toast(context, t('empty'), error: true);
  try {
    final orders = [for (final id in orderIds) asMap(await sb.rpc('mk_order', params: {'p_id': id}))];
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final ar = await PdfGoogleFonts.notoSansArabicRegular();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [ar]));
    // Liste d'enlèvement pour le livreur
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Text('LENA · ${t('lb_pickup')}', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
        pw.Text('${asMap(orders.first['merchant'])['name']} · ${DateTime.now().toString().substring(0, 16)} · ${orders.length} ${t('lb_parcels')}'),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: ['N°', t('customer'), t('lb_gov'), t('lb_cod'), t('lb_check')],
          data: [
            for (final o in orders) ['${o['number']}', '${o['customer_name']}\n${o['phone']}', '${o['governorate'] ?? ''}', money(o['cod_expected'] ?? o['total']), '☐'],
          ],
          cellStyle: const pw.TextStyle(fontSize: 10),
          headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
        pw.Text('${t('lb_total_cod')} : ${money(orders.fold<num>(0, (a, o) => a + ((o['cod_expected'] ?? o['total']) as num? ?? 0)))}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 30),
        pw.Row(children: [pw.Expanded(child: pw.Text('${t('lb_sign_merchant')} : ______________')), pw.Expanded(child: pw.Text('${t('lb_sign_driver')} : ______________'))]),
      ],
    ));
    for (final o in orders) {
      final m = asMap(o['merchant']), c = asMap(o['company']);
      doc.addPage(pw.Page(
        pageFormat: const PdfPageFormat(100 * PdfPageFormat.mm, 150 * PdfPageFormat.mm, marginAll: 6 * PdfPageFormat.mm),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Row(children: [
            pw.Text('LENA', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF0B1F3A))),
            pw.Spacer(),
            pw.Text('${o['number']}', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          ]),
          pw.Divider(),
          pw.Center(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: '$kSiteUrl/?o=${o['id']}', width: 110, height: 110)),
          pw.SizedBox(height: 8),
          pw.Text('${o['customer_name']}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.Text('${o['phone']}'),
          pw.Text('${o['address']}, ${o['city'] ?? ''}'),
          pw.Text('${o['governorate'] ?? ''}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Divider(),
          pw.Text('${m['name']} · ${m['phone'] ?? ''}'),
          if (c.isNotEmpty) pw.Text('${c['name']}'),
          pw.Spacer(),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 2)),
            child: pw.Text('${t('lb_cod')} : ${money(o['cod_expected'] ?? o['total'])}', textAlign: pw.TextAlign.center,
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 4),
          pw.Text(asList(o['items']).map((i) => '${i['qty']}× ${i['name']}').join(' · '), style: const pw.TextStyle(fontSize: 8), maxLines: 3),
        ]),
      ));
    }
    await Printing.sharePdf(bytes: await doc.save(), filename: 'etiquettes-lena-${DateTime.now().millisecondsSinceEpoch}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ 13. Rapport admin (PDF de la semaine)
Future<void> adminReportPdf(BuildContext context) async {
  try {
    final r = await Future.wait([sb.rpc('mk_admin_insights'), sb.rpc('mk_admin_inbox'), sb.rpc('mk_admin_dashboard'), sb.rpc('mk_admin_billing')]);
    final ins = asMap(r[0]), inbox = asMap(r[1]), dash = asMap(r[2]), bill = asMap(r[3]);
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold));
    final days = asList(ins['days']);
    final last7 = days.length > 7 ? days.sublist(days.length - 7) : days;
    final sales7 = last7.fold<num>(0, (a, d) => a + (d['sales'] as num? ?? 0));
    final orders7 = last7.fold<num>(0, (a, d) => a + (d['orders'] as num? ?? 0));
    pw.Widget kv(String k, Object? v) => pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(children: [pw.Expanded(child: pw.Text(k)), pw.Text('$v', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))]));
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (_) => [
        pw.Text('LENA · ${t('rp_title')}', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF0B1F3A))),
        pw.Text(DateTime.now().toString().substring(0, 16)),
        pw.SizedBox(height: 14),
        pw.Text(t('rp_week'), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        kv(t('a_k_orders'), orders7),
        kv(t('wk_sales'), money(sales7)),
        kv(t('ai_commission30'), money(ins['commission_30d'])),
        kv(t('a_total_due'), money(bill['total_due'])),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(headers: ['Jour', t('a_k_orders'), t('wk_sales')],
            data: [for (final d in last7) ['${d['day']}', '${d['orders']}', money(d['sales'])]]),
        pw.SizedBox(height: 14),
        pw.Text(t('rp_platform'), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        kv(t('a_k_customers'), dash['customers']),
        kv(t('a_k_merchants'), dash['merchants']),
        kv(t('a_k_companies'), dash['companies']),
        kv(t('a_k_drivers'), dash['drivers']),
        kv(t('a_k_delivered'), dash['delivered']),
        kv(t('a_k_refused'), dash['refused']),
        pw.SizedBox(height: 14),
        pw.Text(t('ax_todo'), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        kv(t('ax_todo_merchants'), inbox['merchants']),
        kv(t('ax_todo_disputes'), inbox['disputes']),
        kv(t('ax_todo_reports'), inbox['reports']),
        kv(t('ax_todo_stuck_a'), inbox['stuck_assign']),
        kv(t('ax_todo_stuck_d'), inbox['stuck_delivery']),
        if (asList(ins['most_refused']).isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text(t('ai_most_refused'), style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          for (final m in asList(ins['most_refused'])) kv('${m['name']}', '${m['refused']} / ${m['total']}'),
        ],
      ],
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'rapport-lena-${DateTime.now().toIso8601String().substring(0, 10)}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ 11. Livreur : partager sa position ; client : carte en direct
class LiveShare extends ChangeNotifier {
  static final i = LiveShare();
  Timer? _t;
  bool get on => _t != null;
  String? error;

  Future<void> toggle(bool v) async {
    if (!v) {
      _t?.cancel();
      _t = null;
      error = null;
      notifyListeners();
      await sb.rpc('mk_driver_location_stop').catchError((_) => null);
      return;
    }
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        error = t('live_perm');
        notifyListeners();
        return;
      }
      error = null;
      await _send();
      _t = Timer.periodic(const Duration(seconds: 45), (_) => _send());
      notifyListeners();
    } catch (e) {
      error = errText(e);
      notifyListeners();
    }
  }

  Future<void> _send() async {
    try {
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      await sb.rpc('mk_driver_location', params: {'p_lat': p.latitude, 'p_lng': p.longitude});
    } catch (e, st) { logError(e, 'grow2', st); }
  }
}

class LiveShareTile extends StatelessWidget {
  const LiveShareTile({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: LiveShare.i,
        builder: (context, _) => Box(color: LiveShare.i.on ? const Color(0xFFEFFAF3) : null, children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: LiveShare.i.on,
            onChanged: (v) => LiveShare.i.toggle(v),
            secondary: Icon(Icons.my_location_rounded, color: LiveShare.i.on ? cGreen : cMuted),
            title: Text(t('live_share'), style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(LiveShare.i.error ?? (LiveShare.i.on ? t('live_on') : t('live_off'))),
          ),
        ]),
      );
}

class LiveDriverMap extends StatefulWidget {
  final String orderId;
  const LiveDriverMap({super.key, required this.orderId});
  @override
  State<LiveDriverMap> createState() => _LiveDriverMapState();
}

class _LiveDriverMapState extends State<LiveDriverMap> {
  Map<String, dynamic>? _pos;
  Timer? _t;
  final _map = MapController();

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) { if (appVisible) _load(); });
  }

  Future<void> _load() async {
    try {
      final r = await sb.rpc('mk_order_live', params: {'p_order': widget.orderId});
      if (!mounted) return;
      final p = r == null ? null : asMap(r);
      setState(() => _pos = p);
      if (p != null) {
        try { _map.move(LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()), _map.camera.zoom); } catch (e, st) { logError(e, 'grow2', st); }
      }
    } catch (e, st) { logError(e, 'grow2', st); }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _pos;
    if (p == null) {
      return Box(children: [
        Row(children: [
          const Icon(Icons.location_searching_rounded, color: cMuted),
          const SizedBox(width: 8),
          Expanded(child: Text(t('live_wait'), style: const TextStyle(color: cMuted))),
        ]),
      ]);
    }
    final pt = LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble());
    final mins = DateTime.now().difference(DateTime.tryParse('${p['at']}')?.toLocal() ?? DateTime.now()).inMinutes;
    return Box(padding: const EdgeInsets.all(10), children: [
      Row(children: [
        const Icon(Icons.delivery_dining_rounded, color: cOrange),
        const SizedBox(width: 8),
        Expanded(child: Text(t('live_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
        Text(mins <= 0 ? t('live_now') : tf('live_ago', {'n': mins}), style: const TextStyle(color: cMuted, fontSize: 12)),
      ]),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 220,
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(initialCenter: pt, initialZoom: 14),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'tn.lena.lena_market'),
              MarkerLayer(markers: [
                Marker(
                  point: pt,
                  width: 46,
                  height: 46,
                  child: Container(
                    decoration: BoxDecoration(color: cOrange, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)]),
                    child: const Icon(Icons.two_wheeler_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ]),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
            ],
          ),
        ),
      ),
    ]);
  }
}

// ================================================================ 14. Facture PDF (commande livrée)
const kInvoiceStatuses = ['delivered', 'return_requested', 'returning', 'returned', 'disputed'];

class InvoiceButton extends StatelessWidget {
  final Map<String, dynamic> order;
  const InvoiceButton(this.order, {super.key});
  @override
  Widget build(BuildContext context) {
    if (!const ['client', 'merchant', 'admin'].contains('${order['viewer']}') || !kInvoiceStatuses.contains('${order['status']}')) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
        onPressed: () => invoicePdf(context, '${order['id']}'),
        icon: const Icon(Icons.receipt_long_rounded, color: cOrange),
        label: Text(t('inv_button')),
      ),
    );
  }
}

Future<void> invoicePdf(BuildContext context, String orderId) async {
  try {
    final v = asMap(await sb.rpc('mk_order_invoice', params: {'p_id': orderId}));
    final s = asMap(v['seller']), c = asMap(v['customer']), pf = asMap(v['platform']);
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold));
    String d(Object? iso) {
      final x = DateTime.tryParse('${iso ?? ''}')?.toLocal();
      return x == null ? '—' : '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}/${x.year}';
    }
    String dt(num? n) => '${(n ?? 0).toStringAsFixed(3)} DT';
    pw.Widget line(String k, Object? val) => '${val ?? ''}'.isEmpty
        ? pw.SizedBox()
        : pw.Text('$k : $val', style: const pw.TextStyle(fontSize: 9.5));
    pw.Widget tot(String k, num? n, {bool strong = false}) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
          pw.SizedBox(width: 160, child: pw.Text(k, style: pw.TextStyle(fontWeight: strong ? pw.FontWeight.bold : null))),
          pw.SizedBox(width: 90, child: pw.Text(dt(n), textAlign: pw.TextAlign.right, style: pw.TextStyle(fontWeight: strong ? pw.FontWeight.bold : null))),
        ]);
    final items = asList(v['items']);
    final pay = '${v['payment_method']}' == 'cod' ? 'Paiement à la livraison (espèces)' : '${v['payment_method'] ?? ''}';
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('FACTURE', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF0B1F3A))),
            pw.Text('N° ${v['invoice_no']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            pw.Text('Commande ${v['number']} du ${d(v['ordered_at'])}'),
            pw.Text('Livrée le ${d(v['delivered_at'])}'),
          ])),
          pw.Text('LENA', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFFF26B21))),
        ]),
        pw.SizedBox(height: 18),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('VENDEUR', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700, fontWeight: pw.FontWeight.bold)),
              pw.Text('${s['legal_name'] ?? s['name']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              if (s['legal_name'] != null) line('Boutique', s['name']),
              if (s['individual'] == true) pw.Text('Vendeur particulier', style: const pw.TextStyle(fontSize: 9.5)),
              line('RNE', s['rne']),
              line('Matricule fiscal', s['tax_id']),
              line('Adresse', s['address']),
              line('Tél.', s['phone']),
            ]),
          )),
          pw.SizedBox(width: 12),
          pw.Expanded(child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('CLIENT', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700, fontWeight: pw.FontWeight.bold)),
              pw.Text('${c['name'] ?? ''}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              line('Adresse', c['address']),
              line('Tél.', c['phone']),
            ]),
          )),
        ]),
        pw.SizedBox(height: 16),
        pw.TableHelper.fromTextArray(
          headers: ['Article', 'Qté', 'Prix unitaire', 'Total'],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF0B1F3A)),
          cellAlignments: {1: pw.Alignment.center, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
          columnWidths: {0: const pw.FlexColumnWidth(4), 1: const pw.FlexColumnWidth(1), 2: const pw.FlexColumnWidth(2), 3: const pw.FlexColumnWidth(2)},
          data: [
            for (final it in items)
              [
                '${it['name']}${'${it['variant'] ?? ''}'.isEmpty ? '' : ' (${it['variant']})'}',
                '${it['qty'] ?? 1}',
                dt(it['unit_price'] as num?),
                dt((it['total'] ?? ((it['unit_price'] as num? ?? 0) * (it['qty'] as num? ?? 1))) as num?),
              ],
          ],
        ),
        pw.SizedBox(height: 10),
        tot('Sous-total', v['subtotal'] as num?),
        if ((v['discount'] as num? ?? 0) > 0) tot('Remise${'${v['promo_code'] ?? ''}'.isEmpty ? '' : ' (${v['promo_code']})'}', -(v['discount'] as num)),
        tot('Livraison', v['delivery_fee'] as num?),
        pw.Divider(),
        tot('TOTAL TTC', v['total'] as num?, strong: true),
        pw.SizedBox(height: 8),
        pw.Text(pay, style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 24),
        pw.Text(
          'Vente conclue entre le vendeur et le client via la plateforme ${pf['name'] ?? 'LENA'}, qui agit comme intermédiaire. '
          'Droit de rétractation : 10 jours ouvrables après la livraison, sauf exceptions légales (voir les conditions d\'utilisation). '
          'Conservez cette facture : elle sert de preuve d\'achat pour la garantie.',
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 4),
        pw.Text([
          '${pf['name'] ?? 'LENA'}',
          if ('${pf['rne'] ?? ''}'.isNotEmpty) 'RNE ${pf['rne']}',
          if ('${pf['tax_id'] ?? ''}'.isNotEmpty) 'MF ${pf['tax_id']}',
          if ('${pf['address'] ?? ''}'.isNotEmpty) '${pf['address']}',
          if ('${pf['email'] ?? ''}'.isNotEmpty) '${pf['email']}',
        ].join(' · '), style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      ],
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'facture-${v['invoice_no']}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ 15. Remboursement après retour (délai)
class RefundBox extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback onDone;
  const RefundBox({super.key, required this.order, required this.onDone});
  @override
  Widget build(BuildContext context) {
    if (order['refund_due'] == null) return const SizedBox.shrink();
    final viewer = '${order['viewer']}';
    final done = order['refunded_at'] != null;
    final due = DateTime.tryParse('${order['refund_due']}')?.toLocal();
    final late = !done && due != null && due.isBefore(DateTime.now());
    final days = due == null ? 0 : due.difference(DateTime.now()).inHours / 24;
    return Box(color: done ? const Color(0xFFEFFAF3) : late ? const Color(0xFFFEF2F2) : const Color(0xFFFFF7F2), children: [
      Row(children: [
        Icon(done ? Icons.check_circle_rounded : Icons.payments_rounded, color: done ? cGreen : late ? cRed : cOrange),
        const SizedBox(width: 8),
        Expanded(child: Text(t('rf_box_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
        Text(money(order['refund_amount']), style: const TextStyle(fontWeight: FontWeight.w900)),
      ]),
      const SizedBox(height: 6),
      if (done)
        Text(tf('rf_done_on', {'d': when(order['refunded_at']), 'n': '${order['refund_note'] ?? ''}'}))
      else ...[
        Text(late
            ? t(viewer == 'client' ? 'rf_late_client' : 'rf_late_merchant')
            : tf(viewer == 'client' ? 'rf_wait_client' : 'rf_wait_merchant', {'n': '${days.ceil()}', 'd': when(order['refund_due'])}),
            style: TextStyle(color: late ? cRed : null, fontWeight: late ? FontWeight.w800 : null)),
        if (viewer == 'merchant' || viewer == 'admin')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              onPressed: () async {
                final note = await askText(context, t('rf_mark'), label: t('rf_how'));
                if (note == null || !context.mounted) return;
                if (await run(context, () => sb.rpc('mk_merchant_refund_done', params: {'p_id': order['id'], 'p_note': note}), done: t('saved'))) onDone();
              },
              icon: const Icon(Icons.check_rounded),
              label: Text(t('rf_mark')),
            ),
          ),
        if (viewer == 'client') Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('rf_client_help'), style: const TextStyle(color: cMuted, fontSize: 12))),
      ],
    ]);
  }
}
