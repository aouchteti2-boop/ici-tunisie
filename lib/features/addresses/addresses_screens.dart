import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart';
import '../geo/geo_repo.dart';

// C09 — Mes adresses
class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});
  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final data = await supabase
          .from('addresses')
          .select('*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
          .eq('user_id', supabase.auth.currentUser!.id)
          .order('is_default', ascending: false)
          .order('created_at');
      if (mounted) setState(() => _items = List<DbRow>.from(data));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _edit([DbRow? a]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => AddressFormScreen(address: a)));
    if (saved == true) _load();
  }

  Future<void> _delete(DbRow a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(tr('delete_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('delete'), style: const TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.from('addresses').delete().eq('id', a['id']);
      _load();
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_addresses'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr('add_address')),
      ),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? EmptyState(icon: Icons.home_outlined, message: tr('no_addresses'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final a = items[i];
                        final place = '${nameOf(Map<String, dynamic>.from(a['delegations'] as Map))}, ${nameOf(Map<String, dynamic>.from(a['governorates'] as Map))}';
                        return Card(
                          elevation: 0,
                          color: AppColors.card,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE2E2E2))),
                          child: ListTile(
                            title: Row(children: [
                              Flexible(child: Text((a['label'] as String).isEmpty ? place : a['label'] as String, style: const TextStyle(fontWeight: FontWeight.w600))),
                              if (a['is_default'] == true) ...[const SizedBox(width: 8), StatusBadge(label: tr('default_badge'))],
                            ]),
                            subtitle: Text('${a['street']}\n$place'),
                            isThreeLine: true,
                            onTap: () => _edit(a),
                            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _delete(a)),
                          ),
                        );
                      },
                    ),
    );
  }
}

// Ajout / modification d'une adresse
class AddressFormScreen extends StatefulWidget {
  final DbRow? address;
  const AddressFormScreen({super.key, this.address});
  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.address?['label'] ?? '');
  late final _locality = TextEditingController(text: widget.address?['locality'] ?? '');
  late final _street = TextEditingController(text: widget.address?['street'] ?? '');
  late final _complement = TextEditingController(text: widget.address?['complement'] ?? '');
  late final _instructions = TextEditingController(text: widget.address?['instructions'] ?? '');
  late int? _gov = widget.address?['governorate_id'] as int?;
  late int? _del = widget.address?['delegation_id'] as int?;
  late bool _default = widget.address?['is_default'] == true;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_label, _locality, _street, _complement, _instructions]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    String? orNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final data = {
      'label': _label.text.trim(),
      'governorate_id': _gov,
      'delegation_id': _del,
      'locality': _locality.text.trim(),
      'street': _street.text.trim(),
      'complement': orNull(_complement),
      'instructions': orNull(_instructions),
      'is_default': _default,
    };
    try {
      final id = widget.address?['id'];
      if (id == null) {
        await supabase.from('addresses').insert({...data, 'user_id': supabase.auth.currentUser!.id});
      } else {
        await supabase.from('addresses').update(data).eq('id', id);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.address == null ? tr('add_address') : tr('edit_address'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Form(
              key: _form,
              child: Column(children: [
                AppField(controller: _label, label: tr('address_label')),
                GeoPicker(governorateId: _gov, delegationId: _del, onChanged: (g, d) { _gov = g; _del = d; }),
                AppField(controller: _locality, label: tr('locality')),
                AppField(controller: _street, label: tr('street'), validator: vRequired),
                AppField(controller: _complement, label: tr('complement')),
                AppField(controller: _instructions, label: tr('instructions')),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('default_address')), value: _default, onChanged: (v) => setState(() => _default = v)),
                const SizedBox(height: 8),
                AppButton(label: tr('save'), loading: _loading, onPressed: _save),
              ]),
            ),
          ]),
        ),
      );
}
