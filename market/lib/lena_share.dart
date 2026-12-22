// Part LENA sur chaque colis livré : la société de livraison encaisse et reverse 3 DT par colis à LENA.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

/// Encadré dans la caisse de la société : ce qu'elle doit à LENA et le bouton « J'ai versé ».
class CompanyLenaShare extends StatefulWidget {
  const CompanyLenaShare({super.key});
  @override
  State<CompanyLenaShare> createState() => _CompanyLenaShareState();
}

class _CompanyLenaShareState extends State<CompanyLenaShare> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_company_lena').then(asMap);

  Future<void> _declare(num due) async {
    final v = await askText(context, t('ls_declare'), label: t('ju_amount'), initial: due > 0 ? '$due' : '');
    if (v == null || !mounted) return;
    final note = await askText(context, t('ls_declare'), label: t('ls_ref'), required: false);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_company_lena_declare', params: {'p_amount': num.tryParse(v.replaceAll(',', '.')), 'p_note': note}),
        done: t('ls_declared'))) {
      setState(() => _f = _load());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          if (s.hasError) return const SizedBox.shrink();
          final d = s.data ?? {};
          final due = d['due'] as num? ?? 0;
          final blocked = d['blocked'] == true;
          final hist = asList(d['history']);
          return Box(color: blocked ? const Color(0xFFFEF2F2) : null, children: [
            Row(children: [
              const Icon(Icons.handshake_rounded, color: cOrange),
              const SizedBox(width: 8),
              Expanded(child: Text(t('ls_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ]),
            const SizedBox(height: 6),
            Text(tf('ls_rule', {'p': money(d['per_parcel']), 'd': d['days'], 'l': money(d['limit'])}), style: const TextStyle(color: Colors.black54)),
            const SizedBox(height: 10),
            KpiGrid([
              Kpi(money(due), t('ls_due'), color: due > 0 ? cOrange : cGreen),
              Kpi('${d['parcels'] ?? 0}', t('ls_parcels')),
              Kpi(money(d['paid']), t('ls_paid'), color: cGreen),
            ]),
            if ((d['pending'] as num? ?? 0) > 0)
              Padding(padding: const EdgeInsets.only(top: 6), child: Pill(tf('ls_pending', {'m': money(d['pending'])}))),
            if (blocked)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(t('ls_blocked'), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800)),
              ),
            if ('${d['pay_info'] ?? ''}'.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t('ls_pay_to'), style: const TextStyle(fontWeight: FontWeight.w800)),
              SelectableText('${d['pay_info']}'),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(onPressed: () => _declare(due), icon: const Icon(Icons.check_circle_rounded), label: Text(t('ls_declare'))),
            if (hist.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final h in hist.take(5))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(money(h['amount'])),
                  subtitle: Text('${h['declared_at']}'.substring(0, 10)),
                  trailing: Pill(h['confirmed_at'] != null ? t('ls_ok') : h['rejected_at'] != null ? t('ls_no') : t('ls_wait')),
                ),
            ],
          ]);
        },
      );
}

/// Administration : part LENA due par chaque société, versements à confirmer, réglages.
class AdminLenaShare extends StatefulWidget {
  const AdminLenaShare({super.key});
  @override
  State<AdminLenaShare> createState() => _AdminLenaShareState();
}

class _AdminLenaShareState extends State<AdminLenaShare> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_admin_company_lena').then(asMap);
  void _reload() => setState(() => _f = _load());

  Future<void> _settings(Map<String, dynamic> s) async {
    final p = await askText(context, t('ls_settings'), label: t('ls_s_parcel'), initial: '${s['per_parcel'] ?? 3}');
    if (p == null || !mounted) return;
    final d = await askText(context, t('ls_settings'), label: t('ls_s_days'), initial: '${s['days'] ?? 15}');
    if (d == null || !mounted) return;
    final l = await askText(context, t('ls_settings'), label: t('ls_s_limit'), initial: '${s['limit'] ?? 150}');
    if (l == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_lena_share_save', params: {
          'p_per_parcel': num.tryParse(p.replaceAll(',', '.')), 'p_days': int.tryParse(d), 'p_limit': num.tryParse(l.replaceAll(',', '.'))}),
        done: t('saved'))) _reload();
  }

  Future<void> _confirm(Map<String, dynamic> p, bool ok) async {
    if (await run(context, () => sb.rpc('mk_admin_company_lena_confirm', params: {'p_id': p['id'], 'p_ok': ok}), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('ls_admin'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final d = s.data ?? {};
            final st = asMap(d['settings']);
            final comps = asList(d['companies']);
            final pend = asList(d['pending']);
            final total = comps.fold<num>(0, (a, c) => a + (c['due'] as num? ?? 0));
            return ListView(padding: const EdgeInsets.all(16), children: [
              KpiGrid([
                Kpi(money(total), t('ls_total_due'), color: cOrange),
                Kpi('${pend.length}', t('ls_to_confirm'), color: cBlue),
              ]),
              Box(children: [
                Text(tf('ls_rule', {'p': money(st['per_parcel']), 'd': st['days'], 'l': money(st['limit'])})),
                const SizedBox(height: 8),
                OutlinedButton.icon(onPressed: () => _settings(st), icon: const Icon(Icons.tune_rounded), label: Text(t('ls_settings'))),
              ]),
              if (pend.isNotEmpty) SectionTitle(t('ls_to_confirm')),
              for (final p in pend)
                Box(children: [
                  Text('${p['company']} · ${money(p['amount'])}', style: const TextStyle(fontWeight: FontWeight.w900)),
                  if ('${p['note'] ?? ''}'.isNotEmpty) Text('${p['note']}'),
                  Text('${p['declared_at']}'.substring(0, 16).replaceFirst('T', ' '), style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: FilledButton(onPressed: () => _confirm(p, true), child: Text(t('ls_ok')))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(onPressed: () => _confirm(p, false), child: Text(t('ls_no')))),
                  ]),
                ]),
              SectionTitle(t('a_companies')),
              for (final c in comps)
                Box(children: [
                  Row(children: [
                    Expanded(child: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                    if (c['blocked'] == true) Pill(t('ls_blocked_short')),
                  ]),
                  Text(tf('ls_line', {'n': c['parcels'] ?? 0, 'o': money(c['owed']), 'p': money(c['paid']), 'd': money(c['due'])})),
                ]),
            ]);
          },
        ),
      );
}
