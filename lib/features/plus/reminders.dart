import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../search/search_screens.dart' show SearchScreen;
import '../../core/art.dart';

/// Les types de rappels (voiture et maison) : icône + mot à chercher pour trouver le bon pro.
const reminderKinds = <String, (IconData, String)>{
  'oil_change': (Icons.oil_barrel_rounded, 'vidange'),
  'insurance': (Icons.shield_rounded, 'assurance'),
  'technical_visit': (Icons.fact_check_rounded, 'visite technique'),
  'vignette': (Icons.receipt_long_rounded, 'vignette'),
  'tires': (Icons.tire_repair_rounded, 'pneus'),
  'air_conditioner': (Icons.ac_unit_rounded, 'climatisation'),
  'water_heater': (Icons.water_drop_rounded, 'chauffe-eau'),
  'plumbing': (Icons.plumbing_rounded, 'plombier'),
  'other': (Icons.event_note_rounded, ''),
};
const _carKinds = ['oil_change', 'insurance', 'technical_visit', 'vignette', 'tires'];

String _date(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

int _daysLeft(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso);
  if (d == null) return 0;
  final now = DateTime.now();
  return DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// « Mes rappels » : voiture (vidange, assurance, visite technique, vignette, pneus) et maison (climatiseur, chauffe-eau…).
/// Houmti prévient 7 jours avant et le jour même ; « C'est fait » passe à la prochaine échéance.
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  List<DbRow>? _items;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase
          .from('care_reminders')
          .select()
          .eq('user_id', supabase.auth.currentUser!.id)
          .order('due_date');
      if (mounted) setState(() => _items = List<DbRow>.from(rows));
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _done(DbRow r) async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('care_reminder_done', params: {'p_id': r['id']});
      await _load();
      if (mounted) showMsg(context, tr('rem_done_msg'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(DbRow r) async {
    try {
      await supabase.from('care_reminders').delete().eq('id', r['id']);
      await _load();
    } catch (_) {}
  }

  void _findPro(DbRow r) {
    tapFeedback();
    final word = reminderKinds[r['kind']]?.$2 ?? '';
    Navigator.push(context, MaterialPageRoute(builder: (_) => SearchScreen(initial: word.isEmpty ? (r['title'] as String) : word)));
  }

  Future<void> _edit([DbRow? r]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReminderForm(reminder: r),
    );
    if (saved == true) await _load();
  }

  Widget _tile(DbRow r) {
    final kind = (r['kind'] as String?) ?? 'other';
    final days = _daysLeft(r['due_date'] as String?);
    final late = days < 0;
    final soon = days >= 0 && days <= 7;
    final color = late ? AppColors.error : (soon ? AppColors.warning : AppColors.textSecondary);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: late || soon ? color : AppColors.border, width: late || soon ? 1.5 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
            child: Icon(reminderKinds[kind]?.$1 ?? Icons.event_note_rounded, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((r['title'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              Text(
                  late
                      ? '${tr('rem_late')} · ${_date(r['due_date'] as String?)}'
                      : days == 0
                          ? tr('rem_today')
                          : '${tr('rem_in')} $days ${tr('rem_days')} · ${_date(r['due_date'] as String?)}',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5)),
              if (r['every_months'] != null)
                Text('${tr('rem_every')} ${r['every_months']} ${tr('rem_months')}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'edit' ? _edit(r) : _delete(r),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
              PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
            ],
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _findPro(r),
              icon: const Icon(CupertinoIcons.search, size: 18),
              label: Text(tr('rem_find_pro'), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _done(r),
              icon: const Icon(CupertinoIcons.checkmark, size: 18),
              label: Text(tr('rem_done'), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final car = items?.where((r) => _carKinds.contains(r['kind'])).toList() ?? const <DbRow>[];
    final home = items?.where((r) => !_carKinds.contains(r['kind'])).toList() ?? const <DbRow>[];
    return Scaffold(
      appBar: AppBar(title: Text(tr('rem_title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(CupertinoIcons.add),
        label: Text(tr('rem_add')),
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
                Text(tr('rem_intro'), style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: EmptyState(icon: Icons.notifications_active_outlined, message: tr('rem_empty')),
                  ),
                if (car.isNotEmpty) ...[
                  Text('🚗 ${tr('rem_car')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 8),
                  for (final r in car) Padding(padding: const EdgeInsets.only(bottom: 10), child: _tile(r)),
                ],
                if (home.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('🏠 ${tr('rem_home')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                  const SizedBox(height: 8),
                  for (final r in home) Padding(padding: const EdgeInsets.only(bottom: 10), child: _tile(r)),
                ],
              ]),
            ),
    );
  }
}

class _ReminderForm extends StatefulWidget {
  final DbRow? reminder;
  const _ReminderForm({this.reminder});
  @override
  State<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<_ReminderForm> {
  late String _kind = (widget.reminder?['kind'] as String?) ?? 'oil_change';
  late final _title = TextEditingController(text: (widget.reminder?['title'] as String?) ?? '');
  late DateTime _due = DateTime.tryParse((widget.reminder?['due_date'] as String?) ?? '') ??
      DateTime.now().add(const Duration(days: 30));
  late int? _every = (widget.reminder?['every_months'] as num?)?.toInt() ?? 12;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim().isEmpty ? tr('rk_$_kind') : _title.text.trim();
    setState(() => _saving = true);
    final row = {
      'kind': _kind,
      'title': title,
      'due_date': '${_due.year.toString().padLeft(4, '0')}-${_due.month.toString().padLeft(2, '0')}-${_due.day.toString().padLeft(2, '0')}',
      'every_months': _every,
      'notified_on': null,
    };
    try {
      if (widget.reminder == null) {
        await supabase.from('care_reminders').insert({...row, 'user_id': supabase.auth.currentUser!.id});
      } else {
        await supabase.from('care_reminders').update(row).eq('id', widget.reminder!['id']);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.reminder == null ? tr('rem_add') : tr('edit'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in reminderKinds.keys)
                ChoiceChip(
                  avatar: Icon(reminderKinds[k]!.$1, size: 18),
                  label: Text(tr('rk_$k')),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: _title,
              maxLength: 80,
              decoration: InputDecoration(labelText: tr('rem_name'), hintText: tr('rem_name_hint')),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const ArtIcon(Icons.event_rounded),
              title: Text(tr('rem_date')),
              subtitle: Text('${_due.day.toString().padLeft(2, '0')}/${_due.month.toString().padLeft(2, '0')}/${_due.year}'),
              trailing: const Icon(CupertinoIcons.calendar_badge_plus),
              onTap: () async {
                final now = DateTime.now();
                final d = await showDatePicker(
                  context: context,
                  initialDate: _due,
                  firstDate: DateTime(now.year - 1),
                  lastDate: DateTime(now.year + 6),
                );
                if (d != null) setState(() => _due = d);
              },
            ),
            DropdownButtonFormField<int?>(
              initialValue: _every,
              decoration: InputDecoration(labelText: tr('rem_repeat')),
              items: [
                DropdownMenuItem<int?>(value: null, child: Text(tr('rem_once'))),
                for (final m in const [1, 3, 6, 12, 24])
                  DropdownMenuItem<int?>(value: m, child: Text('${tr('rem_every')} $m ${tr('rem_months')}')),
              ],
              onChanged: (v) => setState(() => _every = v),
            ),
            const SizedBox(height: 16),
            AppButton(label: tr('save'), loading: _saving, onPressed: _save),
          ]),
        ),
      );
}
