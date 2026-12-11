// Livraison avancée : icône selon le véhicule, zone de livraison dessinée, relevé hebdomadaire PDF,
// lien de suivi partageable.
import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:typed_data';
import '../../core/acting_shop.dart';
import 'dart:ui' as ui;
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/config.dart';
import '../../core/online_pay.dart';
import '../../core/contact.dart';
import '../../core/glass.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../map/base_map.dart';
import '../map/user_location.dart';
import '../pro/pro_errors.dart';

/// Icône du véhicule du livreur (marqueur de la carte, fiches)
IconData vehicleIcon(String? v) => switch (v) {
      'voiture' => Icons.directions_car_filled_rounded,
      'camionnette' => Icons.local_shipping_rounded,
      'velo' => Icons.pedal_bike_rounded,
      'pied' => Icons.directions_walk_rounded,
      _ => Icons.two_wheeler_rounded,
    };

// ───── Lien de suivi partageable (sans compte) ─────

Future<void> shareTracking(BuildContext context, String jobId) async {
  try {
    final t = await supabase.rpc('delivery_share_create', params: {'p_job': jobId});
    if (!context.mounted) return;
    await shareText(context, tr('share_track_text').replaceAll('{link}', '$houmtiSiteUrl/track.html?t=$t'));
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
  }
}

// ───── Zone de livraison dessinée sur la carte (commerce) ─────

class DeliveryZoneScreen extends StatefulWidget {
  final LatLng? shop;
  const DeliveryZoneScreen({super.key, this.shop});
  @override
  State<DeliveryZoneScreen> createState() => _DeliveryZoneScreenState();
}

class _DeliveryZoneScreenState extends State<DeliveryZoneScreen> {
  final _map = MapController();
  final List<LatLng> _pts = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('commerce_delivery_zone', params: {'p_commerce': myUid});
      if (r is List) {
        for (final p in r) {
          final x = p as List;
          _pts.add(LatLng((x[0] as num).toDouble(), (x[1] as num).toDouble()));
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save({bool clear = false}) async {
    if (!clear && _pts.length < 3) {
      showMsg(context, tr('dz_min'), error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await supabase.rpc('set_commerce_delivery_zone', params: {
        'p_polygon': clear
            ? null
            : [
                for (final p in _pts) [double.parse(p.latitude.toStringAsFixed(6)), double.parse(p.longitude.toStringAsFixed(6))]
              ],
      });
      if (!mounted) return;
      showMsg(context, clear ? tr('dz_cleared') : tr('dz_saved'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final center = _pts.isNotEmpty ? _pts.first : (widget.shop ?? tunisiaCenter);
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('dz_title')), actions: [
        IconButton(
          tooltip: tr('dz_undo'),
          onPressed: _pts.isEmpty ? null : () => setState(() => _pts.removeLast()),
          icon: const Icon(Icons.undo_rounded),
        ),
        IconButton(
          tooltip: tr('dz_clear'),
          onPressed: _pts.isEmpty ? null : () => setState(_pts.clear),
          icon: const Icon(Icons.delete_sweep_outlined),
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Stack(children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: _pts.isEmpty && widget.shop == null ? 7 : 14,
                  initialCameraFit: _pts.length > 2
                      ? CameraFit.coordinates(coordinates: _pts, padding: const EdgeInsets.all(40))
                      : null,
                  onTap: (_, p) => setState(() => _pts.add(p)),
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                ),
                children: [
                  const BaseMapLayer(),
                  if (_pts.length > 2)
                    PolygonLayer(polygons: [
                      Polygon(
                        points: _pts,
                        color: AppColors.red.withValues(alpha: 0.18),
                        borderColor: AppColors.red,
                        borderStrokeWidth: 3,
                      ),
                    ])
                  else if (_pts.length == 2)
                    PolylineLayer(polylines: [Polyline(points: _pts, color: AppColors.red, strokeWidth: 3)]),
                  MarkerLayer(markers: [
                    if (widget.shop != null)
                      Marker(
                          point: widget.shop!,
                          width: 36,
                          height: 36,
                          child: const CircleAvatar(
                              backgroundColor: Color(0xFF1C1C1E),
                              child: Icon(Icons.storefront_rounded, color: Colors.white, size: 18))),
                    for (var i = 0; i < _pts.length; i++)
                      Marker(
                        point: _pts[i],
                        width: 26,
                        height: 26,
                        child: GestureDetector(
                          onLongPress: () => setState(() => _pts.removeAt(i)),
                          child: Container(
                            decoration: BoxDecoration(
                                color: Colors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.red, width: 3)),
                            alignment: Alignment.center,
                            child: Text('${i + 1}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                          ),
                        ),
                      ),
                  ]),
                ],
              ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: Glass(
                  borderRadius: BorderRadius.circular(16),
                  padding: const EdgeInsets.all(12),
                  child: Text(tr('dz_hint'), style: TextStyle(color: AppColors.text, fontSize: 13)),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 20 + MediaQuery.paddingOf(context).bottom,
                child: Row(children: [
                  Expanded(
                    child: AppButton(
                        label: '${tr('save')} (${_pts.length})',
                        icon: Icons.check_rounded,
                        loading: _saving,
                        onPressed: () => _save()),
                  ),
                  const SizedBox(width: 8),
                  TextButton(onPressed: _saving ? null : () => _save(clear: true), child: Text(tr('dz_none'))),
                ]),
              ),
            ]),
    );
  }
}

/// Carte de la zone d'un commerce (lecture) + point du client
class ZonePreview extends StatelessWidget {
  final List<LatLng> zone;
  final LatLng? point;
  const ZonePreview({super.key, required this.zone, this.point});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 170,
          child: IgnorePointer(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: point ?? zone.first,
                initialCameraFit: CameraFit.coordinates(
                    coordinates: [...zone, if (point != null) point!], padding: const EdgeInsets.all(24)),
              ),
              children: [
                const BaseMapLayer(),
                PolygonLayer(polygons: [
                  Polygon(
                      points: zone,
                      color: AppColors.red.withValues(alpha: 0.15),
                      borderColor: AppColors.red,
                      borderStrokeWidth: 2),
                ]),
                if (point != null)
                  MarkerLayer(markers: [
                    Marker(
                        point: point!,
                        width: 34,
                        height: 34,
                        alignment: Alignment.topCenter,
                        child: const Icon(Icons.location_on_rounded, color: Color(0xFF1C1C1E), size: 34)),
                  ]),
              ],
            ),
          ),
        ),
      );
}

/// Zone de livraison d'un commerce (null si aucune zone dessinée)
Future<List<LatLng>?> loadDeliveryZone(String commerceId) async {
  try {
    final r = await supabase.rpc('commerce_delivery_zone', params: {'p_commerce': commerceId});
    if (r is! List || r.length < 3) return null;
    return [for (final p in r) LatLng(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble())];
  } catch (_) {
    return null;
  }
}

/// Ma position actuelle (GPS) pour la livraison
Future<LatLng?> myDeliveryPoint(BuildContext context) => getUserLocation(context);

// ───── Relevé hebdomadaire du livreur (PDF) ─────

String _d(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
String _money(num v) => '${v.toStringAsFixed(3)} TND';

Future<void> showWeekReport(BuildContext context) async {
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  final choice = await showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('wr_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 8),
        for (var w = 0; w < 6; w++)
          ListTile(
            leading: const Icon(Icons.calendar_month_rounded),
            title: Text(w == 0
                ? tr('wr_this_week')
                : w == 1
                    ? tr('wr_last_week')
                    : '${_d(monday.subtract(Duration(days: 7 * w)))} → ${_d(monday.subtract(Duration(days: 7 * w - 6)))}'),
            onTap: () => Navigator.pop(ctx, monday.subtract(Duration(days: 7 * w))),
          ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  try {
    final from = '${choice.year}-${choice.month.toString().padLeft(2, '0')}-${choice.day.toString().padLeft(2, '0')}';
    final r = Map<String, dynamic>.from(await supabase.rpc('driver_week_report', params: {'p_from': from}) as Map);
    if (!context.mounted) return;
    final jobs = List<Map<String, dynamic>>.from((r['jobs'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
    final ar = L10n.i.locale.languageCode == 'ar';
    // Police avec l'arabe (téléchargée une fois puis gardée en cache) ; sans réseau : police par défaut
    pw.ThemeData? theme;
    try {
      final base = await PdfGoogleFonts.notoSansRegular();
      final bold = await PdfGoogleFonts.notoSansBold();
      final arab = await PdfGoogleFonts.notoNaskhArabicRegular();
      final arabBold = await PdfGoogleFonts.notoNaskhArabicBold();
      theme = ar
          ? pw.ThemeData.withFont(base: arab, bold: arabBold, fontFallback: [base, bold])
          : pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [arab, arabBold]);
    } catch (_) {}
    num n(Object? v) => (v as num?) ?? 0;
    final doc = pw.Document(theme: theme);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      textDirection: ar ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      build: (_) => [
        pw.Text(tr('wr_pdf_title'), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('${r['driver'] ?? ''} · ${r['vehicle'] ?? ''}'),
        pw.Text(tr('wr_pdf_week').replaceAll('{a}', _d(choice)).replaceAll('{b}', _d(choice.add(const Duration(days: 6))))),
        pw.SizedBox(height: 16),
        pw.Row(children: [
          for (final k in [
            [tr('wr_pdf_jobs'), '${r['count']}'],
            [tr('wr_pdf_km'), '${r['km']} km'],
            [tr('wr_pdf_amount'), _money(n(r['amount']))],
            [tr('wr_pdf_commission'), _money(n(r['commission']))],
            [tr('wr_pdf_net'), _money(n(r['amount']) - n(r['commission']))],
          ])
            pw.Expanded(
              child: pw.Container(
                margin: const pw.EdgeInsets.symmetric(horizontal: 3),
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(k[0], style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                  pw.Text(k[1], style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                ]),
              ),
            ),
        ]),
        pw.SizedBox(height: 8),
        pw.Text('${tr('wr_pdf_collected')} : ${_money(n(r['collected']))} · ${tr('wr_pdf_to_shops')} : ${_money(n(r['to_shops']))}',
            style: const pw.TextStyle(fontSize: 10)),
        pw.SizedBox(height: 14),
        if (jobs.isEmpty)
          pw.Text(tr('wr_pdf_empty'))
        else
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: [tr('wr_pdf_date'), tr('wr_pdf_from'), tr('wr_pdf_to'), 'Km', tr('wr_pdf_price'), tr('wr_pdf_cash'), tr('wr_pdf_commission')],
            data: [
              for (final j in jobs)
                [
                  _d(DateTime.parse('${j['date']}').toLocal()),
                  '${j['from'] ?? ''}${j['order'] != null ? ' (#${j['order']})' : ''}',
                  '${j['to'] ?? ''}',
                  '${j['km']}',
                  _money(n(j['price'])),
                  _money(n(j['collected'])),
                  _money(n(j['commission'])),
                ],
            ],
          ),
        pw.SizedBox(height: 14),
        pw.Text(tr('wr_pdf_note'), style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ));
    final bytes = await doc.save();
    await Printing.sharePdf(bytes: bytes, filename: 'releve-$from.pdf');
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
  }
}

// ============================================================ Signature du destinataire

/// Écran plein pour signer avec le doigt. Renvoie une image PNG (fond blanc).
Future<Uint8List?> captureSignature(BuildContext context) =>
    Navigator.push<Uint8List>(context, LenaRoute(fullscreenDialog: true, builder: (_) => const _SignatureScreen()));

class _SignatureScreen extends StatefulWidget {
  const _SignatureScreen();
  @override
  State<_SignatureScreen> createState() => _SignatureScreenState();
}

class _SignatureScreenState extends State<_SignatureScreen> {
  final List<List<Offset>> _strokes = [];
  Size _size = Size.zero;
  bool _saving = false;

  int get _points => _strokes.fold(0, (a, s) => a + s.length);

  Future<void> _save() async {
    if (_points < 12) {
      showMsg(context, tr('sig_empty'), error: true);
      return;
    }
    setState(() => _saving = true);
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.drawRect(Offset.zero & _size, Paint()..color = Colors.white);
    _SignaturePainter(_strokes, Colors.black).paint(c, _size);
    final img = await rec.endRecording().toImage(_size.width.round(), _size.height.round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (!mounted) return;
    Navigator.pop(context, data?.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('sig_title')), actions: [
          IconButton(
            tooltip: tr('dz_clear'),
            onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ]),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text(tr('sig_hint'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: LayoutBuilder(builder: (context, box) {
                    _size = Size(box.maxWidth, box.maxHeight);
                    return GestureDetector(
                      onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                      child: CustomPaint(size: _size, painter: _SignaturePainter(_strokes, Colors.black)),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 12),
              AppButton(label: tr('sig_done'), icon: Icons.check_rounded, loading: _saving, onPressed: _save),
            ]),
          ),
        ),
      );
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  final Color color;
  _SignaturePainter(this.strokes, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.6, p..style = PaintingStyle.fill);
        p.style = PaintingStyle.stroke;
        continue;
      }
      final path = ui.Path()..moveTo(s.first.dx, s.first.dy);
      for (final o in s.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ============================================================ Caisse

String _cash(num v) => '${v.toStringAsFixed(3)} DT';

/// Livreur : argent encaissé aujourd'hui, argent à remettre à chaque boutique, commission Houmti.
class DriverCashScreen extends StatefulWidget {
  const DriverCashScreen({super.key});
  @override
  State<DriverCashScreen> createState() => _DriverCashScreenState();
}

class _DriverCashScreenState extends State<DriverCashScreen> {
  Map<String, dynamic>? _c;
  List<Map<String, dynamic>> _st = [];
  bool _online = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
    OnlinePay.enabled().then((v) {
      if (mounted) setState(() => _online = v);
    });
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([supabase.rpc('driver_cash'), supabase.rpc('my_driver_statements')]);
      if (mounted) {
        setState(() {
          _c = Map<String, dynamic>.from(r[0] as Map);
          _st = List<Map<String, dynamic>>.from((r[1] as List).map((e) => Map<String, dynamic>.from(e as Map)));
        });
      }
    } catch (e) {
      if (mounted) setState(() => _err = proErrMsg(e));
    }
  }

  /// Relevés hebdomadaires de commission (créés chaque lundi)
  List<Widget> _statements() {
    if (_st.isEmpty) return const [];
    String d(String? iso) {
      final x = DateTime.tryParse(iso ?? '');
      return x == null ? '' : '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}';
    }
    return [
      const SizedBox(height: 18),
      Text(tr('st_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 6),
      for (final s in _st.take(12))
        Card(
          child: ListTile(
            leading: Icon(s['status'] == 'paid' ? Icons.check_circle_rounded : Icons.receipt_long_rounded,
                color: s['status'] == 'paid' ? AppColors.green : AppColors.text),
            title: Text('${tr('st_week')} ${d(s['week_start'] as String?)} · ${_cash((s['commission'] as num?) ?? 0)}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(s['status'] == 'paid'
                ? '${tr('st_paid')} (${tr('st_m_${s['paid_method'] ?? 'cash'}')})'
                : '${s['jobs']} ${tr('cash_jobs').toLowerCase()} · ${s['number']}'),
            trailing: s['status'] == 'due' && _online
                ? FilledButton(
                    onPressed: () => OnlinePay.start(context, kind: 'commission', id: '${s['id']}'),
                    child: Text(tr('st_pay')),
                  )
                : null,
          ),
        ),
      if (_st.any((s) => s['status'] == 'due'))
        Text(_online ? tr('st_hint_online') : tr('st_hint_cash'),
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
    ];
  }

  Widget _stat(String label, String value, {bool strong = false}) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: strong ? AppColors.accent : AppColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(fontSize: 12, color: strong ? AppColors.onAccent : AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w900, color: strong ? AppColors.onAccent : AppColors.text)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = _c;
    num n(Object? v) => (v as num?) ?? 0;
    final shops = c == null ? const [] : (c['shops'] as List);
    final toGive = c == null ? 0 : n(c['to_shops_total']) + n(c['commission_due']);
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('cash_title'))),
      body: _err != null
          ? EmptyState(icon: Icons.error_outline_rounded, message: _err!)
          : c == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
                    Text(tr('cash_today'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 8),
                    Row(children: [
                      _stat(tr('cash_collected'), _cash(n(c['collected_today']))),
                      _stat(tr('cash_earned'), _cash(n(c['earned_today']))),
                      _stat(tr('cash_jobs'), '${c['jobs_today']}'),
                    ]),
                    const SizedBox(height: 16),
                    Row(children: [
                      _stat(tr('cash_to_give'), _cash(toGive), strong: true),
                      if (n(c['from_shops_total']) > 0) _stat(tr('cash_to_receive'), _cash(n(c['from_shops_total']))),
                    ]),
                    const SizedBox(height: 6),
                    Text(tr('cash_rule'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                    const SizedBox(height: 18),
                    Text(tr('cash_shops'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 6),
                    if (shops.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(tr('cash_none'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    for (final s in shops.map((e) => Map<String, dynamic>.from(e as Map)))
                      Card(
                        child: ExpansionTile(
                          leading: const Icon(Icons.storefront_rounded),
                          title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(n(s['amount']) >= 0
                              ? '${tr('cash_give_shop')} ${_cash(n(s['amount']))} · ${s['jobs']} ${tr('cash_orders')}'
                              : '${tr('cash_shop_owes')} ${_cash(-n(s['amount']))} · ${s['jobs']} ${tr('cash_orders')}'),
                          trailing: IconButton(
                            tooltip: tr('call'),
                            icon: const Icon(Icons.call_rounded),
                            onPressed: () => callPhone(context, s['phone'] as String?),
                          ),
                          children: [
                            for (final o in (s['list'] as List).map((e) => Map<String, dynamic>.from(e as Map)))
                              ListTile(
                                dense: true,
                                title: Text('#${o['order'] ?? ''} · ${tr('cash_collected')} ${_cash(n(o['collected']))}'),
                                subtitle: Text('${tr('cash_my_price')} ${_cash(n(o['price']))}'),
                                trailing: Text(_cash(n(o['amount'])), style: const TextStyle(fontWeight: FontWeight.w900)),
                              ),
                          ],
                        ),
                      ),
                    if (n(c['commission_due']) > 0) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.account_balance_rounded),
                          title: Text(tr('cash_commission'), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(tr('cash_commission_hint')),
                          trailing: Text(_cash(n(c['commission_due'])), style: const TextStyle(fontWeight: FontWeight.w900)),
                        ),
                      ),
                    ],
                    ..._statements(),
                  ]),
                ),
    );
  }
}

/// Boutique : argent que les livreurs ont encaissé pour ses commandes, à confirmer à la réception.
class CommerceDriverCashScreen extends StatefulWidget {
  const CommerceDriverCashScreen({super.key});
  @override
  State<CommerceDriverCashScreen> createState() => _CommerceDriverCashScreenState();
}

class _CommerceDriverCashScreenState extends State<CommerceDriverCashScreen> {
  List<Map<String, dynamic>>? _l;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('commerce_driver_cash');
      if (mounted) setState(() => _l = List<Map<String, dynamic>>.from((r as List).map((e) => Map<String, dynamic>.from(e as Map))));
    } catch (e) {
      if (mounted) setState(() => _err = proErrMsg(e));
    }
  }

  Future<void> _confirm(Map<String, dynamic> d) async {
    final amount = (d['amount'] as num?) ?? 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(amount >= 0 ? tr('cash_confirm_q') : tr('cash_paid_q')),
        content: Text('${d['name']} · ${_cash(amount.abs())}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('confirm'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('commerce_driver_cash_confirm', params: {'p_driver': d['driver_id']});
      if (!mounted) return;
      showMsg(context, tr('cash_done'));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Export « Excel » (CSV, s'ouvre dans Excel / Google Sheets) de la caisse d'un mois
  Future<void> _export() async {
    final now = DateTime.now();
    final months = [for (var i = 0; i < 6; i++) DateTime(now.year, now.month - i, 1)];
    final m = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('exp_pick_month')),
        children: [
          for (final x in months)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, x),
              child: Text('${x.month.toString().padLeft(2, '0')}/${x.year}'),
            ),
        ],
      ),
    );
    if (m == null || !mounted) return;
    try {
      final rows = await supabase.rpc('commerce_cash_export', params: {'p_month': '${m.year}-${m.month.toString().padLeft(2, '0')}-01'}) as List;
      if (rows.isEmpty) {
        if (mounted) showMsg(context, tr('exp_empty'));
        return;
      }
      final cols = ['date', 'order', 'driver', 'driver_phone', 'payment', 'order_total', 'driver_price', 'collected', 'to_shop', 'received'];
      final bytes = csvBytes([for (final c in cols) tr('exp_c_$c')],
          [for (final r in rows.map((e) => Map<String, dynamic>.from(e as Map))) [for (final c in cols) r[c]]]);
      final name = 'caisse-${m.year}-${m.month.toString().padLeft(2, '0')}.csv';
      await FilePicker.platform.saveFile(fileName: name, bytes: bytes, type: FileType.custom, allowedExtensions: ['csv']);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('cash_shop_title')), actions: [
        IconButton(tooltip: tr('exp_excel'), onPressed: _export, icon: const Icon(Icons.table_view_rounded)),
      ]),
      body: _err != null
          ? EmptyState(icon: Icons.error_outline_rounded, message: _err!)
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
                    Text(tr('cash_shop_hint'), style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 12),
                    if (l.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EmptyState(icon: Icons.check_circle_outline_rounded, message: tr('cash_shop_none')),
                      ),
                    for (final d in l)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              const Icon(Icons.two_wheeler_rounded),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${d['name']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                              IconButton(
                                tooltip: tr('call'),
                                icon: const Icon(Icons.call_rounded),
                                onPressed: () => callPhone(context, d['phone'] as String?),
                              ),
                            ]),
                            Text(((d['amount'] as num?) ?? 0) >= 0
                                ? '${tr('cash_driver_has')} ${_cash((d['amount'] as num?) ?? 0)}'
                                : '${tr('cash_you_owe')} ${_cash(-((d['amount'] as num?) ?? 0))}',
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Text([
                              for (final o in (d['orders'] as List).map((e) => Map<String, dynamic>.from(e as Map)))
                                '#${o['order'] ?? ''} : ${_cash((o['amount'] as num?) ?? 0)}'
                            ].join(' · '), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: () => _confirm(d),
                              icon: const Icon(Icons.task_alt_rounded),
                              label: Text(((d['amount'] as num?) ?? 0) >= 0 ? tr('cash_received') : tr('cash_paid')),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ),
    );
  }
}


/// Fichier CSV lisible par Excel (point-virgule + BOM UTF-8 pour les accents et l'arabe)
Uint8List csvBytes(List<String> header, List<List<Object?>> rows) {
  String cell(Object? v) {
    final t = v == null ? '' : (v is num ? v.toString().replaceAll('.', ',') : v.toString());
    return (t.contains(';') || t.contains('"') || t.contains('\n')) ? '"${t.replaceAll('"', '""')}"' : t;
  }
  final b = StringBuffer()..writeln(header.map(cell).join(';'));
  for (final r in rows) {
    b.writeln(r.map(cell).join(';'));
  }
  return Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(b.toString())]);
}
