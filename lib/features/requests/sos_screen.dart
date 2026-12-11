import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/contact.dart' show callPhone;
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_picker.dart' show GeoPicker;
import '../geo/location_controller.dart';
import 'client_requests.dart' show RequestDetailScreen;
import 'requests_common.dart' show rpcErrMsg;
import '../../core/glass.dart';

/// Phase 5 — SOS Houmti : une panne urgente à la maison (fuite, électricité, serrure…).
/// La demande part tout de suite à 5 pros maximum de la catégorie, les « en ligne » d'abord.
/// Ce n'est PAS un service d'urgence : en cas de danger, appeler le 190 / 197 / 198.

const _urgentWords = ['plomb', 'électri', 'electri', 'serrur', 'vitr', 'dépann', 'depann', 'chauff', 'clim', 'gaz', 'fuite'];

class SosScreen extends StatefulWidget {
  const SosScreen({super.key});
  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  List<DbRow> _cats = [];
  String? _cat;
  int? _gov = LocationController.i.governorateId;
  int? _del = LocationController.i.delegationId;
  final _desc = TextEditingController();
  final _street = TextEditingController();
  final _locality = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCats();
  }

  @override
  void dispose() {
    _desc.dispose();
    _street.dispose();
    _locality.dispose();
    super.dispose();
  }

  Future<void> _loadCats() async {
    try {
      final all = (await CatalogRepo.categories()).where((c) => (c['kind'] ?? 'service') == 'service').toList();
      bool urgent(DbRow c) => _urgentWords.any((w) => nameOf(c).toLowerCase().contains(w) || '${c['slug']}'.contains(w));
      all.sort((a, b) => (urgent(a) ? 0 : 1).compareTo(urgent(b) ? 0 : 1));
      if (mounted) setState(() => _cats = all);
    } catch (_) {}
  }

  Future<void> _send() async {
    if (_cat == null) {
      showMsg(context, tr('sos_pick_cat'), error: true);
      return;
    }
    if (_gov == null || _del == null) {
      showMsg(context, tr('sos_pick_zone'), error: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await supabase.rpc('create_sos_request', params: {
        'p_category': _cat,
        'p_description': _desc.text.trim(),
        'p_governorate': _gov,
        'p_delegation': _del,
        'p_locality': _locality.text.trim(),
        'p_street': _street.text.trim(),
      }) as Map);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('🆘 ${tr('sos_sent_title')}'),
          content: Text('${tr('sos_sent_body')} ${r['sent_to']} ${tr('sos_sent_pros')}'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ok')))],
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(
          context, LenaRoute(builder: (_) => RequestDetailScreen(requestId: r['request_id'] as String)));
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _emergency(String number, String label, IconData icon) => Expanded(
        child: Material(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => callPhone(context, number),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                Icon(icon, color: Colors.white),
                Text(number, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 11)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text('🆘 ${tr('sos_title')}')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.error.withValues(alpha: .4)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('⚠️ ${tr('sos_danger_title')}', style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.error)),
                const SizedBox(height: 4),
                Text(tr('sos_danger_body'), style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                Row(children: [
                  _emergency('190', tr('sos_samu'), Icons.local_hospital_rounded),
                  const SizedBox(width: 8),
                  _emergency('197', tr('sos_police'), Icons.local_police_rounded),
                  const SizedBox(width: 8),
                  _emergency('198', tr('sos_civil'), Icons.fire_truck_rounded),
                ]),
              ]),
            ),
            const SizedBox(height: 18),
            Text(tr('sos_what'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            if (_cats.isEmpty)
              const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
            else
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in _cats)
                  ChoiceChip(
                    label: Text(nameOf(c)),
                    selected: _cat == c['id'],
                    onSelected: (_) {
                      tapFeedback();
                      setState(() => _cat = c['id'] as String);
                    },
                  ),
              ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _desc,
              maxLength: 500,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(labelText: tr('sos_desc'), hintText: tr('sos_desc_hint'), alignLabelWithHint: true),
              validator: (v) => (v?.trim().length ?? 0) < 10 ? tr('sos_desc_short') : null,
            ),
            const SizedBox(height: 8),
            Text(tr('sos_where'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            GeoPicker(
              governorateId: _gov,
              delegationId: _del,
              onChanged: (g, d) => setState(() {
                _gov = g;
                _del = d;
              }),
            ),
            TextFormField(
              controller: _locality,
              decoration: InputDecoration(labelText: tr('sos_locality')),
            ),
            TextFormField(
              controller: _street,
              decoration: InputDecoration(labelText: tr('sos_street')),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? tr('required') : null,
            ),
            const SizedBox(height: 8),
            Text(tr('sos_how'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.error, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(54)),
              onPressed: _busy ? null : _send,
              icon: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.sos_rounded),
              label: Text(tr('sos_send'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
          ]),
        ),
      );
}

/// Bouton SOS rouge pour l'accueil client.
class SosEntryCard extends StatelessWidget {
  const SosEntryCard({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            tapFeedback();
            Navigator.push(context, LenaRoute(builder: (_) => const SosScreen()));
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const Text('🆘', style: TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('sos_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('sos_entry_sub'), style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.25)),
                ]),
              ),
              const Icon(Icons.arrow_forward_rounded, color: Colors.white),
            ]),
          ),
        ),
      );
}
