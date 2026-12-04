import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../../core/glass.dart';

/// Profil client : centres d'intérêt (pour mettre en avant ce qui l'intéresse dans Daily) et confidentialité.

class InterestsScreen extends StatefulWidget {
  const InterestsScreen({super.key});
  @override
  State<InterestsScreen> createState() => _InterestsScreenState();
}

class _InterestsScreenState extends State<InterestsScreen> {
  List<DbRow> _cats = const [];
  final Set<String> _sel = {};
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final cats = await CatalogRepo.categories();
      final mine = await supabase.from('client_interests').select('category_id');
      if (!mounted) return;
      setState(() {
        _cats = cats;
        _sel
          ..clear()
          ..addAll((mine as List).map((e) => e['category_id'] as String));
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('set_my_interests', params: {'p_categories': _sel.toList()});
      if (!mounted) return;
      showMsg(context, tr('saved'));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _group(String title, Iterable<DbRow> cats) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in cats)
            FilterChip(
              label: Text(nameOf(c)),
              selected: _sel.contains(c['id']),
              onSelected: (v) => setState(() {
                final id = c['id'] as String;
                if (v) {
                  if (_sel.length >= 15) return;
                  _sel.add(id);
                } else {
                  _sel.remove(id);
                }
              }),
            ),
        ]),
      ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('interests_title'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                Text(tr('interests_hint'), style: TextStyle(color: AppColors.textSecondary)),
                _group(tr('commerces_word'), _cats.where((c) => c['kind'] == 'commerce')),
                _group(tr('services_word'), _cats.where((c) => c['kind'] != 'commerce')),
                const SizedBox(height: 20),
                AppButton(label: tr('save'), loading: _busy, onPressed: _save),
              ]),
      );
}

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  bool _hideName = false;
  bool _noCampaigns = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase
          .from('profiles')
          .select('privacy_hide_name, privacy_no_campaigns')
          .eq('id', myUid)
          .single();
      if (!mounted) return;
      setState(() {
        _hideName = r['privacy_hide_name'] == true;
        _noCampaigns = r['privacy_no_campaigns'] == true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    try {
      await supabase.rpc('set_my_privacy', params: {'p_hide_name': _hideName, 'p_no_campaigns': _noCampaigns});
      if (mounted) showMsg(context, tr('saved'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('privacy_title'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _hideName,
                  onChanged: (v) {
                    setState(() => _hideName = v);
                    _save();
                  },
                  title: Text(tr('privacy_hide_name')),
                  subtitle: Text(tr('privacy_hide_name_sub')),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _noCampaigns,
                  onChanged: (v) {
                    setState(() => _noCampaigns = v);
                    _save();
                  },
                  title: Text(tr('privacy_no_campaigns')),
                  subtitle: Text(tr('privacy_no_campaigns_sub')),
                ),
                const Divider(height: 32),
                Text(tr('privacy_info'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ]),
      );
}
