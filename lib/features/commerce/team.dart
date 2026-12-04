// Équipe de la boutique : le propriétaire ajoute gérants et caissiers (par leur numéro) ;
// chaque membre voit « Mes boutiques » dans son profil et entre dans la boutique avec SON compte.
import 'package:flutter/material.dart';
import '../../core/acting_shop.dart';
import '../../core/config.dart';
import '../../core/glass.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../core/contact.dart' show callPhone;
import '../pro/pro_errors.dart';

String staffRoleLabel(String? r) => tr(r == 'manager' ? 'team_manager' : 'team_cashier');

/// Propriétaire : gérer l'équipe
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});
  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  List<Map<String, dynamic>>? _staff;
  List<Map<String, dynamic>> _log = [];
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([supabase.rpc('commerce_staff_list'), supabase.rpc('commerce_staff_activity', params: {'p_limit': 60})]);
      if (!mounted) return;
      setState(() {
        _staff = List<Map<String, dynamic>>.from((r[0] as List).map((e) => Map<String, dynamic>.from(e as Map)));
        _log = List<Map<String, dynamic>>.from((r[1] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      });
    } catch (e) {
      if (mounted) setState(() => _err = proErrMsg(e));
    }
  }

  Future<void> _add() async {
    final phone = TextEditingController();
    var role = 'cashier';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('team_add')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('team_add_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              autofocus: true,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: tr('phone'), prefixText: '+216 '),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'cashier', label: Text(tr('team_cashier')), icon: const Icon(Icons.point_of_sale_rounded)),
                ButtonSegment(value: 'manager', label: Text(tr('team_manager')), icon: const Icon(Icons.badge_outlined)),
              ],
              selected: {role},
              onSelectionChanged: (s) => set(() => role = s.first),
            ),
            const SizedBox(height: 8),
            Text(tr(role == 'manager' ? 'team_manager_rights' : 'team_cashier_rights'),
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('team_add_btn'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final r = await supabase.rpc('commerce_staff_add', params: {'p_phone': phone.text, 'p_role': role});
      if (!mounted) return;
      showMsg(context, tr('team_added').replaceAll('{name}', '${(r as Map)['name'] ?? ''}'));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _memberMenu(Map<String, dynamic> s, String action) async {
    try {
      if (action == 'remove') {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('team_remove_q')),
            content: Text('${s['name']}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('team_remove'))),
            ],
          ),
        );
        if (ok != true) return;
        await supabase.rpc('commerce_staff_remove', params: {'p_id': s['id']});
      } else {
        await supabase.rpc('commerce_staff_set_role', params: {'p_id': s['id'], 'p_role': action});
      }
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _staff;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('team_title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('team_add')),
      ),
      body: _err != null
          ? EmptyState(icon: Icons.error_outline_rounded, message: _err!)
          : st == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 100), children: [
                    Text(tr('team_hint'), style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.verified_user_rounded),
                        title: Text(tr('team_owner'), style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text(tr('team_owner_rights')),
                      ),
                    ),
                    if (st.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(tr('team_empty'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    for (final s in st)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Icon(s['role'] == 'manager' ? Icons.badge_outlined : Icons.point_of_sale_rounded)),
                          title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${staffRoleLabel(s['role'] as String?)} · ${s['phone'] ?? ''}'),
                          trailing: PopupMenuButton<String>(
                            onSelected: (a) => a == 'call' ? callPhone(context, s['phone'] as String?) : _memberMenu(s, a),
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'call', child: Text(tr('call'))),
                              if (s['role'] != 'manager') PopupMenuItem(value: 'manager', child: Text(tr('team_make_manager'))),
                              if (s['role'] != 'cashier') PopupMenuItem(value: 'cashier', child: Text(tr('team_make_cashier'))),
                              PopupMenuItem(value: 'remove', child: Text(tr('team_remove'))),
                            ],
                          ),
                        ),
                      ),
                    if (_log.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(tr('team_activity'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      const SizedBox(height: 6),
                      for (final l in _log)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.history_rounded, size: 20),
                          title: Text('${l['name']} · ${_actionLabel('${l['action']}')}'),
                          subtitle: Text(_when(DateTime.tryParse('${l['at']}'))),
                        ),
                    ],
                  ]),
                ),
    );
  }
}

String _when(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)} ${two(l.hour)}:${two(l.minute)}';
}

/// « commerce_order_action » → texte lisible
String _actionLabel(String a) {
  const known = {
    'commerce_order_action': 'tl_order', 'commerce_order_mark_paid': 'tl_paid', 'set_product_availability': 'tl_avail',
    'credit_add_entry': 'tl_credit', 'credit_add_customer': 'tl_credit', 'create_commerce_invoice': 'tl_invoice',
    'send_commerce_message': 'tl_message', 'commerce_booking_action': 'tl_booking', 'delivery_create': 'tl_delivery',
    'commerce_driver_cash_confirm': 'tl_cash',
  };
  final k = known[a];
  if (k != null) return tr(k);
  if (a.contains('commerce_products')) return tr('tl_products');
  return a.replaceAll('_', ' ');
}

/// Membre d'équipe : « Mes boutiques » dans le profil (caché si on ne travaille pour personne)
class MyShopsCard extends StatefulWidget {
  final VoidCallback onEntered;
  const MyShopsCard({super.key, required this.onEntered});
  @override
  State<MyShopsCard> createState() => _MyShopsCardState();
}

class _MyShopsCardState extends State<MyShopsCard> {
  List<Map<String, dynamic>> _shops = [];

  @override
  void initState() {
    super.initState();
    supabase.rpc('my_shops').then((r) {
      if (mounted) setState(() => _shops = List<Map<String, dynamic>>.from((r as List).map((e) => Map<String, dynamic>.from(e as Map))));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_shops.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('team_my_shops'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            Text(tr('team_my_shops_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 6),
            for (final s in _shops)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.storefront_rounded)),
                title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(staffRoleLabel(s['role'] as String?)),
                trailing: FilledButton(
                  onPressed: () async {
                    await ActingShop.i.enter('${s['commerce_id']}', '${s['name']}', '${s['role']}');
                    widget.onEntered();
                  },
                  child: Text(tr('team_enter')),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Bandeau en haut quand on travaille pour une boutique
class ActingBanner extends StatelessWidget {
  final VoidCallback onExit;
  const ActingBanner({super.key, required this.onExit});
  @override
  Widget build(BuildContext context) {
    final a = ActingShop.i;
    return Material(
      color: AppColors.accent,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(children: [
            Icon(Icons.storefront_rounded, color: AppColors.onAccent, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${a.name} · ${staffRoleLabel(a.role)}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () async {
                await ActingShop.i.exit();
                onExit();
              },
              child: Text(tr('team_exit'), style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
      ),
    );
  }
}
