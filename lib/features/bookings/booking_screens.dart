import 'package:flutter/material.dart';
import '../../core/commerce_caps.dart';
import '../../core/config.dart';
import '../commerce/commerce_bookings.dart';
import '../commerce/commerce_orders.dart' show CommerceOrdersScreen;
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../geo/geo_repo.dart';
import '../pro/price.dart';
import '../reviews/dispute_screens.dart';
import '../reviews/review_screens.dart';
import '../reviews/reviews_common.dart';
import '../requests/client_requests.dart';
import '../requests/pro_requests.dart';
import '../requests/requests_common.dart';
import 'bookings_common.dart';
import 'next_appointment.dart';
import 'schedule_screen.dart';
import '../../core/glass.dart';

/// Onglet « Demandes / Réservations » (client ou professionnel).
class RequestsHub extends StatefulWidget {
  final bool pro;
  const RequestsHub({super.key, required this.pro});

  /// L'accueil client peut demander d'ouvrir une section (0 Commandes, 1 Réservations, 2 Devis, 3 Rendez-vous).
  static final openSection = ValueNotifier<int?>(null);
  @override
  State<RequestsHub> createState() => _RequestsHubState();
}

class _RequestsHubState extends State<RequestsHub> {
  int _section = 0;
  bool _isCommerce = false;
  List<int> _counts = const [0, 0, 0, 0];
  CommerceCaps _caps = const CommerceCaps();

  @override
  void initState() {
    super.initState();
    if (widget.pro) _checkKind();
    if (!widget.pro) _loadCounts();
    _takeSection();
    RequestsHub.openSection.addListener(_takeSection);
  }

  void _takeSection() {
    final v = RequestsHub.openSection.value;
    if (v == null) return;
    RequestsHub.openSection.value = null;
    if (mounted) setState(() => _section = v);
  }

  @override
  void dispose() {
    RequestsHub.openSection.removeListener(_takeSection);
    super.dispose();
  }

  /// Ce qui est en cours dans chaque case (commandes, réservations, devis reçus, rendez-vous)
  Future<void> _loadCounts() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = [0, 0, 0, 0];
    try {
      final rows = await supabase.rpc('my_commerce_orders', params: {'p_as': 'client'}) as List;
      const live = {'pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way'};
      c[0] = rows.where((o) => live.contains(o['status'])).length;
    } catch (_) {}
    try {
      final rows = await supabase.rpc('my_commerce_bookings', params: {'p_as': 'client'}) as List;
      c[1] = rows.where((b) => b['status'] == 'pending' || b['status'] == 'confirmed').length;
    } catch (_) {}
    try {
      final rows = await supabase.from('requests').select('id').eq('client_id', uid).eq('status', 'offers_received');
      c[2] = (rows as List).length;
    } catch (_) {}
    try {
      final rows = await supabase
          .from('bookings')
          .select('id')
          .eq('client_id', uid)
          .inFilter('status', ['scheduled', 'pro_on_way', 'in_progress']);
      c[3] = (rows as List).length;
    } catch (_) {}
    if (mounted) setState(() => _counts = c);
  }

  Future<void> _checkKind() async {
    try {
      final p = await supabase.from('professional_profiles').select('account_kind').eq('user_id', supabase.auth.currentUser!.id).maybeSingle();
      if (p?['account_kind'] == 'commerce') {
        final caps = await CommerceCaps.mine();
        if (mounted) {
          setState(() {
            _isCommerce = true;
            _caps = caps;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // Commerçant : pas de devis. Tout ce qui arrive des clients : commandes et réservations
    if (widget.pro && _isCommerce) {
      // Un seul module : on l'affiche directement ; aucun : on explique
      if (!_caps.any) {
        return EmptyState(icon: Icons.call_outlined, message: tr('no_online_modules'));
      }
      if (!_caps.bookings) {
        return const CommerceOrdersScreen(merchant: true, embedded: true);
      }
      if (!_caps.orders) return const CommerceBookingsList(asCommerce: true);
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(tr('seg_orders'))),
                ButtonSegment(value: 1, label: Text(tr('seg_bookings'))),
              ],
              selected: {_section > 1 ? 0 : _section},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
        ),
        Expanded(
          child: _section == 1
              ? const CommerceBookingsList(asCommerce: true)
              : const CommerceOrdersScreen(merchant: true, embedded: true),
        ),
      ]);
    }
    if (widget.pro) {
      // Pro (services) : demandes de devis + rendez-vous
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text(tr('seg_requests'))),
                ButtonSegment(value: 1, label: Text(tr('seg_bookings'))),
              ],
              selected: {_section > 1 ? 0 : _section},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
        ),
        Expanded(
          child: _section == 1
              ? const BookingsList(key: ValueKey('b-true'), pro: true)
              : const ProRequestsTab(),
        ),
      ]);
    }
    // Client : tout ce qu'il a demandé au même endroit — 4 cases claires avec le nombre en cours
    final tabs = [
      ('🛍️', tr('seg_orders'), tr('seg_orders_hint')),
      ('📅', tr('seg_bookings'), tr('seg_bookings_hint')),
      ('📝', tr('seg_quotes'), tr('seg_quotes_hint')),
      ('🛠️', tr('seg_appointments'), tr('seg_appointments_hint')),
    ];
    final section = _section.clamp(0, tabs.length - 1);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Column(children: [
          // Le prochain rendez-vous en grand, avec le chrono
          NextAppointmentCard(onTap: () => setState(() => _section = 1)),
          for (final row in const [
            [0, 1],
            [2, 3]
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                for (final i in row) ...[
                  Expanded(
                    child: Material(
                      color: section == i ? AppColors.accent : AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          tapFeedback();
                          setState(() => _section = i);
                        },
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: section == i ? AppColors.accent : AppColors.border),
                          ),
                          child: Row(children: [
                            Text(tabs[i].$1, style: const TextStyle(fontSize: 22)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(tabs[i].$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: section == i ? AppColors.onAccent : AppColors.text)),
                                Text(tabs[i].$3,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: section == i
                                            ? AppColors.onAccent.withValues(alpha: 0.75)
                                            : AppColors.textSecondary)),
                              ]),
                            ),
                            if (_counts[i] > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                    color: section == i ? AppColors.ink : AppColors.accent,
                                    borderRadius: BorderRadius.circular(20)),
                                child: Text('${_counts[i]}',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12,
                                        color: section == i ? AppColors.accent : AppColors.onAccent)),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  if (i == row.first) const SizedBox(width: 8),
                ],
              ]),
            ),
        ]),
      ),
      Expanded(
        child: switch (section) {
          0 => const CommerceOrdersScreen(merchant: false, embedded: true),
          1 => const CommerceBookingsList(asCommerce: false),
          2 => const RequestsTab(),
          _ => const BookingsList(key: ValueKey('b-false'), pro: false),
        },
      ),
    ]);
  }
}

// C34 / P15 — Mes réservations
class BookingsList extends StatefulWidget {
  final bool pro;
  const BookingsList({super.key, required this.pro});
  @override
  State<BookingsList> createState() => _BookingsListState();
}

class _BookingsListState extends State<BookingsList> {
  List<DbRow>? _items;
  Map<String, String> _names = {};
  bool _failed = false;
  String _filter = 'active';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase
          .from('bookings')
          .select('*, requests(number, categories(name_fr, name_ar))')
          .eq(widget.pro ? 'professional_id' : 'client_id', supabase.auth.currentUser!.id)
          .order('starts_at');
      final hidden = await ClientHistory.hidden('booking');
      final list = List<DbRow>.from(data).where((b) => !hidden.contains(b['id'])).toList();
      final names = widget.pro ? <String, String>{} : await proNames([for (final b in list) b['professional_id'] as String]);
      if (mounted) setState(() { _items = list; _names = names; _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  bool _match(String s) {
    switch (_filter) {
      case 'done':
        return s == 'completed' || s == 'payment_pending' || s == 'paid' || s == 'refunded' || s == 'disputed';
      case 'cancelled':
        return s == 'cancelled';
      default:
        return s == 'scheduled' || s == 'pro_on_way' || s == 'in_progress' || s == 'awaiting_confirmation';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final all = _items;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final list = all.where((b) => _match(b['status'] as String)).toList();
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          for (final f in ['active', 'done', 'cancelled'])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(label: Text(tr('bf_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
            ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: list.isEmpty
              ? ListView(children: [SizedBox(height: 320, child: EmptyState(icon: Icons.event_available_outlined, message: tr('no_bookings')))])
              : ListView.separated(
                  padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    if (index == 0) {
                      if (!list.any((b) => _bkFinished(b['status'] as String?))) return const SizedBox.shrink();
                      return ClearHistoryBar(onClear: () async {
                        if (await ClientHistory.clear(context, 'booking')) _load();
                      });
                    }
                    final b = list[index - 1];
                    final req = Map<String, dynamic>.from(b['requests'] as Map);
                    final who = widget.pro ? '' : ' · ${(_names[b['professional_id']] ?? '').isEmpty ? tr('professional') : _names[b['professional_id']]!}';
                    return Container(
                      decoration: cardBox(),
                      child: ListTile(
                        title: Row(children: [
                          Expanded(child: Text('${b['number']} · ${nameOf(Map<String, dynamic>.from(req['categories'] as Map))}', style: const TextStyle(fontWeight: FontWeight.w600))),
                          bookingChip(b['status'] as String),
                        ]),
                        subtitle: Text('${fmtDateTime(b['starts_at'] as String?)}$who · ${fmtNum(b['price'] as num)} ${tr('tnd')}'),
                        trailing: _bkFinished(b['status'] as String?)
                            ? HistoryDeleteButton(onPressed: () async {
                                if (await ClientHistory.hide(context, 'booking', b['id'] as String)) _load();
                              })
                            : null,
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => BookingDetailScreen(bookingId: b['id'] as String)));
                          _load();
                        },
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

bool _bkFinished(String? s) => s == 'completed' || s == 'paid' || s == 'cancelled' || s == 'refunded';

// C29 / C30 / C31 — Détail d'une réservation, suivi et actions selon le rôle
class BookingDetailScreen extends StatefulWidget {
  final String bookingId;
  const BookingDetailScreen({super.key, required this.bookingId});
  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  final String _uid = supabase.auth.currentUser!.id;
  DbRow? _b;
  DbRow? _private;
  DbRow? _review;
  DbRow? _reschedule;
  List<DbRow> _history = [];
  String _proName = '';
  String _place = '';
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await supabase
          .from('bookings')
          .select('*, requests(number, description, service_type, governorate_id, delegation_id, categories(name_fr, name_ar))')
          .eq('id', widget.bookingId)
          .single();
      final priv = await supabase.from('request_private').select().eq('request_id', b['request_id']).maybeSingle();
      final review = await supabase.from('reviews').select('id, rating').eq('booking_id', widget.bookingId).maybeSingle();
      final reschedule = await supabase
          .from('booking_reschedule_requests')
          .select()
          .eq('booking_id', widget.bookingId)
          .eq('status', 'pending')
          .maybeSingle();
      final hist = await supabase.from('booking_status_history').select().eq('booking_id', widget.bookingId).order('changed_at');
      final names = await proNames([b['professional_id'] as String]);
      final req = Map<String, dynamic>.from(b['requests'] as Map);
      final place = await GeoRepo.placeLabel(req['governorate_id'] as int?, req['delegation_id'] as int?);
      if (!mounted) return;
      setState(() {
        _b = b;
        _private = priv;
        _review = review;
        _reschedule = reschedule;
        _history = List<DbRow>.from(hist);
        _proName = names[b['professional_id']] ?? '';
        _place = place;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _do(String action, {String? reason}) async {
    setState(() => _busy = true);
    try {
      await BookingsRepo.action(widget.bookingId, action, reason: reason);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rescheduleAction(String action) async {
    final request = _reschedule;
    if (request == null) return;
    setState(() => _busy = true);
    try {
      await BookingsRepo.rescheduleAction(request['id'] as String, action);
      await _load();
      if (mounted && action == 'accept') showMsg(context, tr('reschedule_accepted'));
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestReschedule(DbRow booking) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ScheduleScreen(
          bookingId: widget.bookingId,
          proId: booking['professional_id'] as String,
          proName: _proName.isEmpty ? tr('professional') : _proName,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('cancel_booking_confirm')),
        content: TextField(controller: reason, decoration: InputDecoration(labelText: tr('cancel_reason'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('no'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('yes'), style: const TextStyle(color: AppColors.error))),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (ok == true) await _do('cancel', reason: text.isEmpty ? null : text);
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    final bar = GlassAppBar(title: Text(b == null ? tr('seg_bookings') : b['number'] as String));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    if (b == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final req = Map<String, dynamic>.from(b['requests'] as Map);
    final status = b['status'] as String;
    final isPro = b['professional_id'] == _uid;
    final isClient = b['client_id'] == _uid;
    final cancelledBy = b['cancelled_by'] as String?;
    final canReschedule = isClient &&
        status == 'scheduled' &&
        DateTime.parse(b['starts_at'] as String)
                .isAfter(DateTime.now().add(const Duration(hours: 24))) &&
        _reschedule == null;
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          Row(children: [
            Expanded(child: Text(nameOf(Map<String, dynamic>.from(req['categories'] as Map)), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark))),
            bookingChip(status),
          ]),
          const SizedBox(height: 16),
          kv(tr('appointment'), fmtDateTime(b['starts_at'] as String?)),
          if (_reschedule != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('reschedule_pending'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(fmtDateTime(_reschedule!['requested_start'] as String?)),
                    if (isPro) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, children: [
                        TextButton(
                          onPressed: _busy ? null : () => _rescheduleAction('accept'),
                          child: Text(tr('reschedule_accept')),
                        ),
                        TextButton(
                          onPressed: _busy ? null : () => _rescheduleAction('decline'),
                          child: Text(tr('reschedule_decline')),
                        ),
                      ]),
                    ],
                    if (isClient)
                      TextButton(
                        onPressed: _busy ? null : () => _rescheduleAction('withdraw'),
                        child: Text(tr('withdraw_request')),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (canReschedule) ...[
            const SizedBox(height: 10),
            AppButton(
              label: tr('reschedule_booking'),
              secondary: true,
              onPressed: _busy ? null : () => _requestReschedule(b),
            ),
          ],
          if (isClient) kv(tr('professional'), _proName.isEmpty ? tr('professional') : _proName),
          kv(tr('agreed_price'), '${fmtNum(b['price'] as num)} ${tr('tnd')}'),
          kv(tr('need_description'), req['description'] as String),
          kv(tr('intervention_address'), '${_private?['street'] ?? ''}${_place.isEmpty ? '' : ', $_place'}'),
          if (_private?['instructions'] != null) kv(tr('instructions'), _private!['instructions'] as String),
          if (status == 'cancelled') ...[
            kv(tr('bs_cancelled'), cancelledBy == 'professional' ? tr('cancelled_by_professional') : tr('cancelled_by_client')),
            if (((b['cancel_reason'] as String?) ?? '').isNotEmpty) kv(tr('cancel_reason'), b['cancel_reason'] as String),
          ],
          if (status == 'completed') Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('booking_note_pay'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          if (isPro && status == 'scheduled') ...[const SizedBox(height: 16), AppButton(label: tr('act_on_way'), loading: _busy, onPressed: () => _do('on_way'))],
          if (isPro && (status == 'scheduled' || status == 'pro_on_way')) ...[const SizedBox(height: 10), AppButton(label: tr('act_start'), loading: _busy, onPressed: () => _do('start'))],
          if (isPro && status == 'in_progress') ...[const SizedBox(height: 16), AppButton(label: tr('act_finish'), loading: _busy, onPressed: () => _do('finish'))],
          if (isPro && status == 'completed') ...[const SizedBox(height: 16), AppButton(label: tr('act_mark_paid'), loading: _busy, onPressed: () => _do('mark_paid'))],
          if (isClient && status == 'awaiting_confirmation') ...[const SizedBox(height: 16), AppButton(label: tr('act_confirm'), loading: _busy, onPressed: () => _do('confirm'))],
          if ((isClient && status == 'scheduled') || (isPro && (status == 'scheduled' || status == 'pro_on_way'))) ...[
            const SizedBox(height: 10),
            AppButton(label: tr('act_cancel'), secondary: true, onPressed: _busy ? null : _cancel),
          ],
          if (status != 'cancelled') ...[
            const SizedBox(height: 10),
            AppButton(
              label: tr('write_message'),
              secondary: true,
              onPressed: () => openChat(context, b['request_id'] as String, b['professional_id'] as String, isPro ? tr('client') : (_proName.isEmpty ? tr('professional') : _proName)),
            ),
          ],
          if (isClient && const ['completed', 'payment_pending', 'paid'].contains(status)) ...[
            const SizedBox(height: 10),
            if (_review == null)
              AppButton(
                label: tr('rate_service'),
                onPressed: () async {
                  final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ReviewFormScreen(bookingId: widget.bookingId, proName: _proName.isEmpty ? tr('professional') : _proName)));
                  if (done == true) _load();
                },
              )
            else
              Row(children: [Text('${tr('your_rating')} : '), Stars(value: (_review!['rating'] as num).toDouble(), size: 20)]),
          ],
          if (const ['in_progress', 'awaiting_confirmation', 'completed', 'payment_pending', 'paid', 'disputed'].contains(status)) ...[
            const SizedBox(height: 10),
            AppButton(
              label: status == 'disputed' ? tr('view_dispute') : tr('report_problem'),
              secondary: true,
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => DisputeScreen(bookingId: widget.bookingId)));
                _load();
              },
            ),
          ],
          sectionTitle(context, tr('history')),
          for (final h in _history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.circle, size: 10, color: AppColors.primary),
              title: Text(tr('bs_${h['to_status']}')),
              trailing: Text(fmtDateTime(h['changed_at'] as String?), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
        ]),
      ),
    );
  }
}
