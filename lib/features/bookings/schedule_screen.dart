import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/weekdays.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart';
import 'booking_screens.dart';
import 'bookings_common.dart';
import '../../core/glass.dart';

// C22 / C28 — Choix du rendez-vous parmi les créneaux réellement disponibles
class ScheduleScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_booking';

  final String? requestId;
  final String? bookingId;
  final String proId;
  final String proName;
  const ScheduleScreen({
    super.key,
    this.requestId,
    this.bookingId,
    required this.proId,
    required this.proName,
  }) : assert(requestId != null || bookingId != null);
  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  final Map<String, List<DateTime>> _byDay = {};
  List<String> _days = [];
  String? _day;
  DateTime? _slot;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    try {
      final slots = await BookingsRepo.slots(widget.proId);
      _byDay.clear();
      for (final s in slots) {
        _byDay.putIfAbsent(_key(s), () => []).add(s);
      }
      final days = _byDay.keys.toList()..sort();
      if (mounted) setState(() { _days = days; _day = days.isEmpty ? null : days.first; _loading = false; _failed = false; });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  String _dayLabel(String key) {
    final d = _byDay[key]!.first;
    return '${weekdayName(d.weekday)} ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  Future<void> _confirm() async {
    final slot = _slot;
    if (slot == null) return;
    setState(() => _busy = true);
    try {
      if (widget.bookingId != null) {
        await BookingsRepo.requestReschedule(widget.bookingId!, slot);
        if (!mounted) return;
        showMsg(context, tr('reschedule_requested'));
        Navigator.pop(context, true);
        return;
      }
      final id = await BookingsRepo.create(widget.requestId!, slot);
      if (!mounted) return;
      showMsg(context, tr('booking_created'));
      Navigator.pushReplacement(context, LenaRoute(builder: (_) => BookingDetailScreen(bookingId: id)));
    } catch (e) {
      if (mounted) {
        showMsg(context, rpcErrMsg(e), error: true);
        _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(
        title: Text(tr(widget.bookingId == null
            ? 'schedule_visit'
            : 'reschedule_booking')));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: () { setState(() { _loading = true; _failed = false; }); _load(); }, child: Text(tr('retry')))));
    if (_days.isEmpty) return Scaffold(appBar: bar, body: EmptyState(icon: Icons.event_busy_outlined, message: tr('no_slots')));
    final times = _byDay[_day] ?? <DateTime>[];
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(widget.proName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 4),
          Text(tr('estimated_duration'), style: TextStyle(color: AppColors.textSecondary)),
          sectionTitle(context, tr('pick_date')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in _days) ChoiceChip(label: Text(_dayLabel(k)), selected: _day == k, onSelected: (_) => setState(() { _day = k; _slot = null; })),
          ]),
          sectionTitle(context, tr('pick_time')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in times) ChoiceChip(label: Text(fmtHm(s)), selected: _slot == s, onSelected: (_) => setState(() => _slot = s)),
          ]),
          const SizedBox(height: 24),
          AppButton(label: tr('confirm_booking'), loading: _busy, onPressed: _slot == null ? null : _confirm),
        ]),
      ),
    );
  }
}
