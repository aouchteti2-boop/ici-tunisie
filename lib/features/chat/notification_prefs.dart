import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/art.dart';

/// « Mes notifications » : ce que je veux recevoir, et des heures calmes sans son sur le téléphone.
class NotificationPrefsScreen extends StatefulWidget {
  final bool isPro;
  const NotificationPrefsScreen({super.key, this.isPro = false});
  @override
  State<NotificationPrefsScreen> createState() => _NotificationPrefsScreenState();
}

class _NotificationPrefsScreenState extends State<NotificationPrefsScreen> {
  Map<String, dynamic>? _p;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await supabase.rpc('my_notification_preferences');
      if (mounted) setState(() => _p = Map<String, dynamic>.from(v as Map));
    } catch (_) {
      if (mounted) setState(() => _p = {});
    }
  }

  Future<void> _save(Map<String, dynamic> change) async {
    final old = Map<String, dynamic>.from(_p ?? {});
    final next = {...old, ...change};
    setState(() {
      _p = next;
      _saving = true;
    });
    try {
      await supabase.rpc('save_notification_preferences', params: {
        'p_abandoned': next['abandoned_cart'] != false,
        'p_nearby': next['promotions_nearby'] != false,
        'p_loyalty': next['loyalty_reminders'] != false,
        'p_community': next['community_updates'] != false,
        'p_quiet_start': next['quiet_hours_start'],
        'p_quiet_end': next['quiet_hours_end'],
        'p_max_per_day': (next['max_per_day'] as num?)?.toInt() ?? 5,
      });
    } catch (_) {
      if (mounted) {
        setState(() => _p = old);
        showMsg(context, tr('error_generic'), error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickQuiet() async {
    final p = _p ?? {};
    int start = (p['quiet_hours_start'] as num?)?.toInt() ?? 22;
    int end = (p['quiet_hours_end'] as num?)?.toInt() ?? 7;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('quiet_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(tr('quiet_hint'), style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: start,
                  decoration: InputDecoration(labelText: tr('quiet_from')),
                  items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))],
                  onChanged: (v) => set(() => start = v ?? start),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: end,
                  decoration: InputDecoration(labelText: tr('quiet_to')),
                  items: [for (var h = 0; h < 24; h++) DropdownMenuItem(value: h, child: Text('${h.toString().padLeft(2, '0')}:00'))],
                  onChanged: (v) => set(() => end = v ?? end),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            AppButton(label: tr('save'), onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    if (ok == true && start != end) await _save({'quiet_hours_start': start, 'quiet_hours_end': end});
  }

  Widget _switch(String key, IconData icon, String title, String sub) => SwitchListTile(
        secondary: Icon(icon, color: AppColors.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(sub),
        value: (_p ?? {})[key] != false,
        onChanged: _saving ? null : (v) => _save({key: v}),
      );

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final qs = (p?['quiet_hours_start'] as num?)?.toInt();
    final qe = (p?['quiet_hours_end'] as num?)?.toInt();
    String hh(int h) => '${h.toString().padLeft(2, '0')}:00';
    return Scaffold(
      appBar: AppBar(title: Text(tr('notif_prefs_title'))),
      body: p == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(tr('notif_prefs_hint'), style: TextStyle(color: AppColors.textSecondary)),
              ),
              if (!widget.isPro)
                _switch('promotions_nearby', Icons.local_offer_outlined, tr('offers_nearby_switch'), tr('offers_nearby_switch_sub')),
              _switch('community_updates', Icons.campaign_outlined, tr('pref_community'), tr('pref_community_sub')),
              if (!widget.isPro)
                _switch('loyalty_reminders', Icons.stars_outlined, tr('pref_loyalty'), tr('pref_loyalty_sub')),
              const Divider(height: 24),
              ListTile(
                leading: const ArtIcon(Icons.bedtime_outlined),
                title: Text(tr('quiet_title'), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(qs == null || qe == null ? tr('quiet_off') : '${hh(qs)} → ${hh(qe)}'),
                trailing: qs == null
                    ? const Icon(CupertinoIcons.chevron_forward)
                    : TextButton(
                        onPressed: _saving ? null : () => _save({'quiet_hours_start': null, 'quiet_hours_end': null}),
                        child: Text(tr('quiet_disable')),
                      ),
                onTap: _saving ? null : _pickQuiet,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(tr('notif_prefs_always'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ),
            ]),
    );
  }
}
