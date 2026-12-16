import 'package:ici_tunisie/core/lena_route.dart' show AccountOnly;
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/contact.dart';
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/price.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../requests/requests_common.dart';
import '../../core/glass.dart';

String _two(int v) => v.toString().padLeft(2, '0');
String _hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
DateTime? _dt(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;

String _dayName(DateTime d) {
  const fr = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
  const ar = ['الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  return (L10n.i.locale.languageCode == 'ar' ? ar : fr)[d.weekday - 1];
}

String _when(DateTime d) => '${_dayName(d)} ${_two(d.day)}/${_two(d.month)} · ${_hm(d)}';

Color _statusColor(String s) {
  switch (s) {
    case 'pending':
      return AppColors.warning;
    case 'confirmed':
      return AppColors.green;
    case 'done':
      return AppColors.primary;
    default:
      return AppColors.textSecondary;
  }
}

// ----------------------------------------------------------------------------------------------
// Le client réserve chez un commerce : prestation (optionnelle) → jour → heure → confirmer
// ----------------------------------------------------------------------------------------------
class CommerceBookingScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_booking';

  final DbRow pro;
  const CommerceBookingScreen({super.key, required this.pro});
  @override
  State<CommerceBookingScreen> createState() => _CommerceBookingScreenState();
}

class _CommerceBookingScreenState extends State<CommerceBookingScreen> {
  late final String _id = widget.pro['user_id'] as String;
  final _note = TextEditingController();
  List<DbRow> _services = [];
  late DateTime _day = DateTime.now();
  List<DbRow>? _slots;
  DateTime? _slot;
  String? _service;
  int _people = 1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadServices();
    _loadSlots();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    try {
      final s = await supabase.from('services').select().eq('user_id', _id).eq('is_active', true).order('created_at');
      if (mounted) setState(() => _services = List<DbRow>.from(s));
    } catch (_) {}
  }

  Future<void> _loadSlots() async {
    setState(() { _slots = null; _slot = null; });
    try {
      final d = '${_day.year}-${_two(_day.month)}-${_two(_day.day)}';
      final data = await supabase.rpc('commerce_slots', params: {'p_commerce': _id, 'p_date': d});
      if (mounted) setState(() => _slots = List<DbRow>.from(data as List));
    } catch (_) {
      if (mounted) setState(() => _slots = []);
    }
  }

  Future<void> _confirm() async {
    final slot = _slot;
    if (slot == null) return;
    tapFeedback();
    setState(() => _busy = true);
    try {
      await supabase.rpc('create_commerce_booking', params: {
        'p_commerce': _id,
        'p_starts_at': slot.toUtc().toIso8601String(),
        'p_service': _service,
        'p_people': _people,
        'p_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.check_circle_rounded, color: AppColors.green, size: 56),
          title: Text(tr('cb_sent_title')),
          content: Text('${widget.pro['business_name'] ?? ''}\n${_when(slot)}\n\n${tr('cb_sent_sub')}', textAlign: TextAlign.center),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('confirm')))],
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
      _loadSlots();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      );

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 14; i++) DateTime.now().add(Duration(days: i))];
    final slots = _slots;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('book_title'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: AppButton(
            label: _slot == null ? tr('cb_pick_time') : '${tr('cb_confirm')} · ${_hm(_slot!)}',
            icon: Icons.event_available_rounded,
            loading: _busy,
            onPressed: _slot == null ? null : _confirm,
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
        Row(children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.soft,
            backgroundImage: widget.pro['photo_path'] == null ? null : NetworkImage(publicPhotoUrl(widget.pro['photo_path'] as String)),
            child: widget.pro['photo_path'] == null ? const Text('🏪', style: TextStyle(fontSize: 22)) : null,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text((widget.pro['business_name'] as String?) ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
        ]),
        if (_services.isNotEmpty) ...[
          _title(tr('cb_service')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in _services)
              ChoiceChip(
                label: Text('${s['title']} · ${formatPrice(s['price_type'] as String, s['price'] as num?)}'),
                selected: _service == s['id'],
                onSelected: (v) => setState(() => _service = v ? s['id'] as String : null),
              ),
          ]),
        ],
        _title(tr('cb_day')),
        SizedBox(
          height: 78,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final d in days)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Pressable(
                  child: GestureDetector(
                    onTap: () {
                      tapFeedback();
                      setState(() => _day = d);
                      _loadSlots();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 64,
                      decoration: BoxDecoration(
                        color: _sameDay(d, _day) ? AppColors.primary : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(_dayName(d), maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _sameDay(d, _day) ? Colors.white70 : AppColors.textSecondary)),
                        const SizedBox(height: 4),
                        Text('${d.day}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: _sameDay(d, _day) ? Colors.white : AppColors.text)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        _title(tr('cb_time')),
        if (slots == null)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (slots.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
            child: Text(tr('cb_no_slot'), style: TextStyle(color: AppColors.textSecondary)),
          )
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in slots)
              () {
                final t = _dt(s['slot_start'])!;
                final free = (s['free'] as num? ?? 0) > 0;
                final sel = _slot != null && _slot!.isAtSameMomentAs(t);
                return Pressable(
                  child: ChoiceChip(
                    label: Text(_hm(t), style: TextStyle(fontWeight: FontWeight.w800, color: !free ? AppColors.textSecondary : (sel ? Colors.white : AppColors.text))),
                    selected: sel,
                    selectedColor: AppColors.primary,
                    showCheckmark: false,
                    onSelected: free ? (v) => setState(() => _slot = v ? t : null) : null,
                  ),
                );
              }(),
          ]),
        _title(tr('cb_people')),
        Row(children: [
          IconButton.filledTonal(onPressed: _people > 1 ? () => setState(() => _people--) : null, icon: const Icon(Icons.remove_rounded)),
          SizedBox(width: 56, child: Text('$_people', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
          IconButton.filledTonal(onPressed: _people < 20 ? () => setState(() => _people++) : null, icon: const Icon(Icons.add_rounded)),
        ]),
        _title(tr('cb_note')),
        TextField(controller: _note, maxLines: 3, maxLength: 500, decoration: InputDecoration(hintText: tr('cb_note_hint'))),
      ]),
    );
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

// ----------------------------------------------------------------------------------------------
// Liste des réservations : côté client (mes réservations) ou côté commerce (à confirmer)
// ----------------------------------------------------------------------------------------------
class CommerceBookingsList extends StatefulWidget {
  final bool asCommerce;
  const CommerceBookingsList({super.key, required this.asCommerce});
  @override
  State<CommerceBookingsList> createState() => _CommerceBookingsListState();
}

String _countdown(DateTime at) {
  final d = at.difference(DateTime.now());
  if (d.inMinutes < 60) return '${tr('in_word')} ${d.inMinutes.clamp(0, 59)} min';
  if (d.inHours < 24) return '${tr('in_word')} ${d.inHours} h ${d.inMinutes % 60} min';
  return '${tr('in_word')} ${d.inDays} ${tr('days_word')}';
}

bool _cbFinished(String? s) => s == 'done' || s == 'cancelled' || s == 'declined' || s == 'no_show';

class _CommerceBookingsListState extends State<CommerceBookingsList> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.rpc('my_commerce_bookings', params: {'p_as': widget.asCommerce ? 'commerce' : 'client'});
      final hidden = await ClientHistory.hidden('cbooking');
      if (mounted) {
        setState(() {
          _items = List<DbRow>.from(data as List).where((b) => !hidden.contains(b['id'])).toList();
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _act(String id, String action) async {
    tapFeedback();
    try {
      await supabase.rpc('commerce_booking_action', params: {'p_id': id, 'p_action': action});
      if (mounted) showMsg(context, tr('done_ok'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: [SizedBox(height: 320, child: EmptyState(icon: Icons.event_available_outlined, message: tr('cb_none')))])
          : ListView.separated(
              padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
              itemCount: items.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, index) {
                if (index == 0) {
                  final anyDone = items.any((b) => _cbFinished(b['status'] as String?));
                  if (!anyDone) return const SizedBox.shrink();
                  return ClearHistoryBar(onClear: () async {
                    if (await ClientHistory.clear(context, 'cbooking')) _load();
                  });
                }
                final i = index - 1;
                final b = items[i];
                final status = b['status'] as String;
                final at = _dt(b['starts_at']) ?? DateTime.now();
                final future = at.isAfter(DateTime.now());
                final name = widget.asCommerce
                    ? (((b['client_name'] as String?) ?? '').isEmpty ? tr('client') : b['client_name'] as String)
                    : ((b['business_name'] as String?) ?? '');
                final phone = widget.asCommerce ? b['client_phone'] as String? : b['commerce_phone'] as String?;
                final service = b['service_title'] as String?;
                final note = (b['note'] as String?) ?? '';
                return FadeSlideIn(
                  delayMs: (i * 40).clamp(0, 300),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: status == 'pending' && widget.asCommerce ? AppColors.primary : AppColors.border, width: status == 'pending' && widget.asCommerce ? 1.6 : 1),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 56,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
                          child: Column(children: [
                            Text(_dayName(at), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary)),
                            Text('${at.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary)),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            const SizedBox(height: 2),
                            Text('🕘 ${_hm(at)} · 👥 ${b['people']}${service == null ? '' : ' · $service'}',
                                style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                            Text('${b['number']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                          ]),
                        ),
                        StatusBadge(label: tr('cbs_$status'), color: _statusColor(status)),
                      ]),
                      // Ce qui se passe maintenant, en clair (+ compte à rebours)
                      if (future && (status == 'pending' || status == 'confirmed')) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (status == 'confirmed' ? AppColors.green : AppColors.warning).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            status == 'pending'
                                ? (widget.asCommerce ? tr('cb_pending_shop') : tr('cb_pending_client'))
                                : '⏰ ${_countdown(at)} · ${widget.asCommerce ? tr('cb_confirmed_shop') : tr('cb_confirmed_client')}',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                      ],
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10)),
                          child: Text('📝 $note'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        if (phone != null && phone.isNotEmpty)
                          OutlinedButton.icon(onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_rounded, size: 18), label: Text(tr('call'))),
                        if (widget.asCommerce && status == 'pending') ...[
                          FilledButton.icon(onPressed: () => _act(b['id'] as String, 'confirm'), icon: const Icon(Icons.check_rounded, size: 18), label: Text(tr('cb_accept'))),
                          OutlinedButton(onPressed: () => _act(b['id'] as String, 'decline'), child: Text(tr('cb_refuse'))),
                        ],
                        if (widget.asCommerce && status == 'confirmed') ...[
                          FilledButton(onPressed: () => _act(b['id'] as String, 'done'), child: Text(tr('cb_done'))),
                          if (!future) OutlinedButton(onPressed: () => _act(b['id'] as String, 'no_show'), child: Text(tr('cb_no_show'))),
                        ],
                        if (!widget.asCommerce && status == 'confirmed' && future)
                          OutlinedButton.icon(
                            onPressed: () => addToCalendar(context,
                                title: '${service ?? tr('cb_booking_word')} · $name',
                                start: at,
                                end: _dt(b['ends_at']) ?? at.add(const Duration(minutes: 30)),
                                details: '${b['number']}'),
                            icon: const Icon(Icons.calendar_month_rounded, size: 18),
                            label: Text(tr('add_to_calendar')),
                          ),
                        if (!widget.asCommerce && (status == 'pending' || status == 'confirmed') && future)
                          OutlinedButton(onPressed: () => _act(b['id'] as String, 'cancel'), child: Text(tr('cancel'))),
                        if (_cbFinished(status))
                          TextButton.icon(
                            onPressed: () async {
                              if (await ClientHistory.hide(context, 'cbooking', b['id'] as String)) _load();
                            },
                            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                            label: Text(tr('hist_delete')),
                          ),
                      ]),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}

/// Écran plein (depuis une notification ou l'accueil du commerçant).
class CommerceBookingsScreen extends StatelessWidget {
  final bool asCommerce;
  const CommerceBookingsScreen({super.key, required this.asCommerce});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(asCommerce ? tr('cb_my_shop') : tr('cb_mine'))),
        body: CommerceBookingsList(asCommerce: asCommerce),
      );
}

// ----------------------------------------------------------------------------------------------
// Réglages des réservations (commerçant)
// ----------------------------------------------------------------------------------------------
class BookingSettingsScreen extends StatefulWidget {
  const BookingSettingsScreen({super.key});
  @override
  State<BookingSettingsScreen> createState() => _BookingSettingsScreenState();
}

class _BookingSettingsScreenState extends State<BookingSettingsScreen> {
  bool _accepts = false;
  int _minutes = 30;
  int _capacity = 1;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await supabase
          .from('professional_profiles')
          .select('accepts_bookings, booking_minutes, booking_capacity')
          .eq('user_id', myUid)
          .single();
      if (mounted) {
        setState(() {
          _accepts = p['accepts_bookings'] == true;
          _minutes = (p['booking_minutes'] as num? ?? 30).toInt();
          _capacity = (p['booking_capacity'] as num? ?? 1).toInt();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('set_booking_settings', params: {'p_accepts': _accepts, 'p_minutes': _minutes, 'p_capacity': _capacity});
      if (mounted) {
        showMsg(context, tr('saved'));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('cb_settings'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _accepts,
                  onChanged: (v) => setState(() => _accepts = v),
                  title: Text(tr('cb_accept_toggle'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(tr('cb_accept_sub')),
                ),
                const SizedBox(height: 16),
                Text(tr('cb_slot_length'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in [15, 20, 30, 45, 60, 90, 120])
                    ChoiceChip(label: Text('$m min'), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
                ]),
                const SizedBox(height: 20),
                Text(tr('cb_capacity'), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(tr('cb_capacity_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 8),
                Row(children: [
                  IconButton.filledTonal(onPressed: _capacity > 1 ? () => setState(() => _capacity--) : null, icon: const Icon(Icons.remove_rounded)),
                  SizedBox(width: 56, child: Text('$_capacity', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
                  IconButton.filledTonal(onPressed: _capacity < 50 ? () => setState(() => _capacity++) : null, icon: const Icon(Icons.add_rounded)),
                ]),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(12)),
                  child: Text(tr('cb_hours_hint'), style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 24),
                AppButton(label: tr('save'), loading: _busy, onPressed: _save),
              ]),
      );
}
