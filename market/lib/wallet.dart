// LENA – argent des livraisons : compte du livreur, reçus de remise d'argent, argent pas encore remis (société).
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'core.dart';
import 'i18n.dart';

String _iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Reçu PDF d'une remise d'argent (société ou livreur)
Future<void> cashReceiptPdf(BuildContext context, String driverId, String day) async {
  try {
    final r = asMap(await sb.rpc('mk_cash_receipt', params: {'p_driver': driverId, 'p_day': day}));
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold));
    final co = asMap(r['company']), dr = asMap(r['driver']);
    final diff = (r['diff'] as num? ?? 0);
    pw.Widget kv(String k, String v, {bool strong = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(children: [pw.Expanded(child: pw.Text(k)), pw.Text(v, style: strong ? pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14) : null)]),
        );
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a5,
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(children: [
          pw.Expanded(child: pw.Text('${co['name'] ?? ''}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF0B1F3A)))),
          pw.Text('LENA', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFFF2551D))),
        ]),
        if ('${co['phone'] ?? ''}'.isNotEmpty) pw.Text('${co['phone']}  ${co['address'] ?? ''}'),
        pw.SizedBox(height: 12),
        pw.Text('${t('rc_title')} N° ${r['receipt_no'] ?? ''}', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        pw.Text('${t('rc_day')} : ${r['day']}   ·   ${t('rc_at')} : ${'${r['confirmed_at'] ?? ''}'.replaceFirst('T', ' ').split('.').first}'),
        pw.SizedBox(height: 10),
        kv(t('rc_driver'), '${dr['name'] ?? ''} ${dr['phone'] ?? ''}'),
        kv(t('rc_by'), '${r['by'] ?? ''}'),
        pw.SizedBox(height: 10),
        pw.TableHelper.fromTextArray(
          headers: [t('rc_parcel'), t('rc_customer'), t('rc_city'), t('rc_amount')],
          data: [for (final o in asList(r['orders'])) ['${o['number']}', '${o['customer'] ?? ''}', '${o['city'] ?? ''}', money(o['cod'])]],
          cellStyle: const pw.TextStyle(fontSize: 9),
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 10),
        kv(t('rc_expected'), money(r['expected'])),
        kv(t('rc_received'), money(r['amount']), strong: true),
        if (diff.abs() >= .01) kv(diff < 0 ? t('rc_missing') : t('rc_extra'), money(diff.abs()), strong: true),
        pw.Spacer(),
        pw.Row(children: [
          pw.Expanded(child: pw.Column(children: [pw.Text(t('rc_sign_company')), pw.SizedBox(height: 30), pw.Container(height: .5, color: PdfColors.grey)])),
          pw.SizedBox(width: 20),
          pw.Expanded(child: pw.Column(children: [pw.Text(t('rc_sign_driver')), pw.SizedBox(height: 30), pw.Container(height: .5, color: PdfColors.grey)])),
        ]),
      ]),
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'recu-${r['receipt_no']}-${r['day']}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ Livreur : mon compte
class DriverWalletScreen extends StatefulWidget {
  const DriverWalletScreen({super.key});
  @override
  State<DriverWalletScreen> createState() => _DriverWalletScreenState();
}

class _DriverWalletScreenState extends State<DriverWalletScreen> {
  int _days = 30;
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_driver_wallet', params: {'p_days': _days}).then(asMap);

  @override
  Widget build(BuildContext context) {
    final me = sb.auth.currentUser?.id ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(t('wl_title'))),
      body: FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errText(s.error!), textAlign: TextAlign.center)));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final d = s.data!, today = asMap(d['today']), p = asMap(d['period']);
          final held = d['held'] as num? ?? 0;
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Text('${d['company'] ?? ''}', style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [cNavy, Color(0xFF1565D8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('wl_held'), style: const TextStyle(color: Color(0xFFC9D7EC), fontWeight: FontWeight.w800, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text(money(held), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white)),
                  Text(held > 0 ? t('wl_held_sub') : t('wl_held_zero'), style: const TextStyle(fontSize: 12.5, color: Color(0xFFC9D7EC))),
                ]),
              ),
              const SizedBox(height: 4),
              SectionTitle(t('wl_today')),
              KpiGrid([
                Kpi('${today['delivered'] ?? 0}', t('wl_delivered'), color: cGreen),
                Kpi(money(today['collected']), t('wl_collected'), color: cOrange),
                Kpi('${d['in_progress'] ?? 0}', t('wl_in_progress'), color: cBlue),
              ]),
              Row(children: [
                Expanded(child: SectionTitle(t('wl_period'))),
                DropdownButton<int>(
                  value: _days,
                  underline: const SizedBox.shrink(),
                  items: [for (final n in const [7, 30, 90]) DropdownMenuItem(value: n, child: Text(tf('wl_days', {'n': n})))],
                  onChanged: (v) => setState(() {
                    _days = v ?? 30;
                    _f = _load();
                  }),
                ),
              ]),
              KpiGrid([
                Kpi('${p['delivered'] ?? 0}', t('wl_delivered'), color: cGreen),
                Kpi('${p['refused'] ?? 0}', t('wl_refused'), color: cRed),
                Kpi('${p['returned'] ?? 0}', t('wl_returned'), color: const Color(0xFF7C3AED)),
                Kpi(money(p['collected']), t('wl_collected'), color: cOrange),
                Kpi(p['earnings'] == null ? '—' : money(p['earnings']), t('wl_earnings'), color: cBlue),
              ]),
              if (d['rate'] == null) Text(t('wl_no_rate'), style: const TextStyle(color: cMuted, fontSize: 12))
              else Text(tf('wl_rate', {'m': money(d['rate'])}), style: const TextStyle(color: cMuted, fontSize: 12)),
              SectionTitle(t('wl_handovers')),
              if (asList(d['days']).isEmpty) Text(t('wl_no_days'), style: const TextStyle(color: cMuted)),
              for (final x in asList(d['days']))
                Box(children: [
                  Row(children: [
                    Expanded(child: Text('${x['day']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                    if (x['confirmed_at'] != null && (x['left'] as num? ?? 0) < .01)
                      Pill('✅ ${t('wl_handed_ok')}', fg: cGreen, bg: const Color(0xFFEAF7EF))
                    else
                      Pill('${t('wl_left')} ${money(x['left'])}', fg: cOrange, bg: const Color(0xFFFFF4EC)),
                  ]),
                  Text(tf('wl_day_line', {'n': x['parcels'], 'm': money(x['collected'])}), style: const TextStyle(color: cMuted)),
                  if (x['handed'] != null) Text('${t('wl_handed')} : ${money(x['handed'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (x['receipt_no'] != null)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: () => cashReceiptPdf(context, me, '${x['day']}'),
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: Text('${t('rc_title')} N° ${x['receipt_no']}'),
                      ),
                    ),
                ]),
              SectionTitle(t('wl_recent')),
              for (final o in asList(d['recent']))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${o['number']} · ${o['city'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${t('s_${o['status']}')} · ${when(o['at'])}'),
                  trailing: o['cod'] == null ? null : Text(money(o['cod']), style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
            ]),
          );
        },
      ),
    );
  }
}

class DriverWalletTile extends StatelessWidget {
  const DriverWalletTile({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_driver_wallet:${{'p_days': 30}}',
        load: () => sb.rpc('mk_driver_wallet', params: {'p_days': 30}).then(asMap),        builder: (_, s) {
          final d = s.data ?? {};
          final held = d['held'] as num?;
          return Box(padding: const EdgeInsets.all(6), children: [
            ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFFFF4EC), child: Icon(Icons.account_balance_wallet_rounded, color: cOrange)),
              title: Text(t('wl_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text(held == null ? t('wl_tile_sub') : '${t('wl_held')} : ${money(held)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DriverWalletScreen())),
            ),
          ]);
        },
      );
}

// ================================================================ Société : argent pas encore remis
class CompanyCashPending extends StatefulWidget {
  final void Function(Map<String, dynamic> row) onConfirm;
  const CompanyCashPending({super.key, required this.onConfirm});
  @override
  State<CompanyCashPending> createState() => CompanyCashPendingState();
}

class CompanyCashPendingState extends State<CompanyCashPending> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_company_cash_pending').then(asList);
  void reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          if (l.isEmpty) return const SizedBox.shrink();
          final total = l.fold<num>(0, (a, r) => a + (r['left'] as num? ?? 0));
          return Box(color: const Color(0xFFFFF4EC), children: [
            Text(tf('cp_title', {'m': money(total)}), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(t('cp_sub'), style: const TextStyle(fontSize: 12.5)),
            for (final r in l)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.two_wheeler_rounded, color: cOrange),
                title: Text('${r['name']} · ${r['day']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(tf('cp_line', {'n': r['parcels'], 'm': money(r['expected']), 'h': money(r['handed'] ?? 0)})),
                trailing: FilledButton.tonal(onPressed: () => widget.onConfirm(r), child: Text(money(r['left']))),
              ),
          ]);
        },
      );
}

/// Société : tarif par livraison d'un livreur
Future<bool> editDriverRate(BuildContext context, Map<String, dynamic> driver) async {
  final c = TextEditingController(text: driver['rate'] == null ? '' : '${driver['rate']}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('${driver['name']}'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('rt_rate_sub'), style: const TextStyle(fontSize: 12.5)),
        const SizedBox(height: 8),
        TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('rt_rate'), suffixText: 'DT')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return run(context, () => sb.rpc('mk_company_driver_rate', params: {'p_user': driver['user_id'], 'p_rate': num.tryParse(c.text.replaceAll(',', '.'))}), done: t('saved'));
}

String isoDay(DateTime d) => _iso(d);
