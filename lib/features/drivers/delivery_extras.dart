// Livraison avancée : icône selon le véhicule, zone de livraison dessinée, relevé hebdomadaire PDF,
// lien de suivi partageable.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/config.dart';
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
      final r = await supabase.rpc('commerce_delivery_zone', params: {'p_commerce': supabase.auth.currentUser!.id});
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
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Text('Houmti - Relevé livreur', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('${r['driver'] ?? ''} · ${r['vehicle'] ?? ''}'),
        pw.Text('Semaine du ${_d(choice)} au ${_d(choice.add(const Duration(days: 6)))}'),
        pw.SizedBox(height: 16),
        pw.Row(children: [
          for (final k in [
            ['Courses', '${r['count']}'],
            ['Kilomètres', '${r['km']} km'],
            ['Montant', _money(r['amount'] as num)],
            ['Commission Houmti', _money(r['commission'] as num)],
            ['Net', _money((r['amount'] as num) - (r['commission'] as num))],
          ])
            pw.Expanded(
              child: pw.Container(
                margin: const pw.EdgeInsets.only(right: 6),
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(6)),
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(k[0], style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                  pw.Text(k[1], style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                ]),
              ),
            ),
        ]),
        pw.SizedBox(height: 18),
        if (jobs.isEmpty)
          pw.Text('Aucune course livrée cette semaine.')
        else
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headers: ['Date', 'Départ', 'Arrivée', 'Km', 'Prix', 'Commission'],
            data: [
              for (final j in jobs)
                [
                  _d(DateTime.parse('${j['date']}').toLocal()),
                  '${j['from'] ?? ''}${j['order'] != null ? ' (#${j['order']})' : ''}',
                  '${j['to'] ?? ''}',
                  '${j['km']}',
                  _money((j['price'] as num?) ?? 0),
                  _money((j['commission'] as num?) ?? 0),
                ],
            ],
          ),
        pw.SizedBox(height: 14),
        pw.Text('Kilomètres calculés sur le trajet réel enregistré (ou la distance à vol d\'oiseau si le suivi était coupé).',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
      ],
    ));
    final bytes = await doc.save();
    await Printing.sharePdf(bytes: bytes, filename: 'Houmti-releve-$from.pdf');
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
  }
}
