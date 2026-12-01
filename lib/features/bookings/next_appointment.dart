import 'dart:async';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';

/// Le prochain rendez-vous du client (réservation en boutique ou pro à domicile).
class NextAppointment {
  final String id;
  final String kind; // 'shop' (coiffeur, lavage…) | 'pro' (plombier…)
  final String name;
  final String? service;
  final DateTime at;
  final String status;
  const NextAppointment(
      {required this.id, required this.kind, required this.name, this.service, required this.at, required this.status});

  bool get confirmed => status == 'confirmed' || status == 'scheduled' || status == 'pro_on_way';

  static Future<NextAppointment?> load() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return null;
    final now = DateTime.now();
    final list = <NextAppointment>[];
    try {
      final rows = await supabase.rpc('my_commerce_bookings', params: {'p_as': 'client'}) as List;
      for (final b in rows) {
        final at = DateTime.tryParse('${b['starts_at']}')?.toLocal();
        if (at == null || at.isBefore(now.subtract(const Duration(minutes: 15)))) continue;
        if (b['status'] != 'pending' && b['status'] != 'confirmed') continue;
        list.add(NextAppointment(
            id: '${b['id']}',
            kind: 'shop',
            name: '${b['business_name'] ?? ''}',
            service: b['service_title'] as String?,
            at: at,
            status: '${b['status']}'));
      }
    } catch (_) {}
    try {
      final rows = await supabase
          .from('bookings')
          .select('id, starts_at, status, professional_id, professional_profiles(business_name)')
          .eq('client_id', uid)
          .inFilter('status', ['scheduled', 'pro_on_way'])
          .gte('starts_at', now.subtract(const Duration(minutes: 15)).toUtc().toIso8601String())
          .order('starts_at')
          .limit(5);
      for (final b in rows as List) {
        final at = DateTime.tryParse('${b['starts_at']}')?.toLocal();
        if (at == null) continue;
        final pro = b['professional_profiles'] as Map?;
        list.add(NextAppointment(
            id: '${b['id']}', kind: 'pro', name: '${pro?['business_name'] ?? ''}', at: at, status: '${b['status']}'));
      }
    } catch (_) {}
    if (list.isEmpty) return null;
    list.sort((a, b) => a.at.compareTo(b.at));
    return list.first;
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Chrono : « 02:15:33 » le jour même, sinon « 3 j 4 h ».
String chronoText(DateTime at) {
  final d = at.difference(DateTime.now());
  if (d.isNegative) return tr('appt_now');
  if (d.inHours >= 24) return '${d.inDays} ${tr('days_short')} ${d.inHours % 24} h';
  return '${_two(d.inHours)}:${_two(d.inMinutes % 60)}:${_two(d.inSeconds % 60)}';
}

/// Grande carte « Prochain rendez-vous » avec le chrono qui tourne.
class NextAppointmentCard extends StatefulWidget {
  final VoidCallback? onTap;
  const NextAppointmentCard({super.key, this.onTap});
  @override
  State<NextAppointmentCard> createState() => _NextAppointmentCardState();
}

class _NextAppointmentCardState extends State<NextAppointmentCard> {
  NextAppointment? _next;
  Timer? _tick;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _next != null) setState(() {});
    });
    _reload = Timer.periodic(const Duration(minutes: 2), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _reload?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final n = await NextAppointment.load();
    if (mounted) setState(() => _next = n);
  }

  @override
  Widget build(BuildContext context) {
    final n = _next;
    if (n == null) return const SizedBox.shrink();
    final d = n.at.difference(DateTime.now());
    final soon = d.inMinutes <= 30;
    final today = d.inHours < 24;
    final bg = soon ? AppColors.error : (n.confirmed ? AppColors.accent : AppColors.card);
    final fg = soon ? Colors.white : (n.confirmed ? AppColors.onAccent : AppColors.text);
    final hm = '${_two(n.at.hour)}:${_two(n.at.minute)}';
    final date = today && n.at.day == DateTime.now().day ? tr('today') : '${_two(n.at.day)}/${_two(n.at.month)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: n.confirmed || soon ? null : Border.all(color: AppColors.warning, width: 1.5),
            ),
            child: Row(children: [
              Text(soon ? '⏰' : (n.kind == 'shop' ? '📅' : '🛠️'), style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n.confirmed ? tr('appt_next') : tr('appt_waiting'),
                      style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 12, fontWeight: FontWeight.w700)),
                  Text([n.service, n.name].where((e) => e != null && e.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text('$date · $hm', style: TextStyle(color: fg.withValues(alpha: 0.85), fontWeight: FontWeight.w600)),
                ]),
              ),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(tr('appt_in'), style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 11)),
                Text(chronoText(n.at),
                    style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.w900,
                        fontSize: today ? 20 : 16,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Alerte dans l'application (en plus des notifications) : 2 h puis 30 min avant le rendez-vous.
class AppointmentAlarm {
  AppointmentAlarm._();
  static Timer? _timer;

  static void start(BuildContext context) {
    _timer?.cancel();
    _check(context);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (context.mounted) _check(context);
    });
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> _check(BuildContext context) async {
    final n = await NextAppointment.load();
    if (n == null || !n.confirmed || !context.mounted) return;
    final mins = n.at.difference(DateTime.now()).inMinutes;
    final step = mins <= 30 && mins >= -5 ? '30m' : (mins <= 120 && mins > 30 ? '2h' : null);
    if (step == null) return;
    final key = 'appt_alarm_${n.id}_$step';
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool(key) == true || !context.mounted) return;
    await sp.setBool(key, true);
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
    final hm = '${_two(n.at.hour)}:${_two(n.at.minute)}';
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Text('⏰', style: TextStyle(fontSize: 40)),
        title: Text(step == '30m' ? tr('appt_alarm_30') : tr('appt_alarm_2h'), textAlign: TextAlign.center),
        content: Text('${[n.service, n.name].where((e) => e != null && e.isNotEmpty).join(' · ')}\n${tr('appt_at')} $hm',
            textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ok_word')))],
      ),
    );
  }
}

/// Petit calendrier sous le logo Houmti : prochain rendez-vous + chrono (rien s'il n'y en a pas).
class NextAppointmentChip extends StatefulWidget {
  final VoidCallback? onTap;
  const NextAppointmentChip({super.key, this.onTap});
  @override
  State<NextAppointmentChip> createState() => _NextAppointmentChipState();
}

class _NextAppointmentChipState extends State<NextAppointmentChip> {
  NextAppointment? _next;
  Timer? _tick;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _next != null) setState(() {});
    });
    _reload = Timer.periodic(const Duration(minutes: 2), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _reload?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final n = await NextAppointment.load();
    if (mounted) setState(() => _next = n);
  }

  @override
  Widget build(BuildContext context) {
    final n = _next;
    if (n == null) return const SizedBox.shrink();
    final mins = n.at.difference(DateTime.now()).inMinutes;
    final soon = mins <= 30;
    final bg = soon ? AppColors.error : (n.confirmed ? AppColors.accent : AppColors.soft);
    final fg = soon ? Colors.white : (n.confirmed ? AppColors.onAccent : AppColors.text);
    final hm = '${_two(n.at.hour)}:${_two(n.at.minute)}';
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(soon ? Icons.alarm_rounded : CupertinoIcons.calendar, size: 13, color: fg),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text('${n.service ?? n.name} · $hm',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
            ),
            const SizedBox(width: 6),
            Text(chronoText(n.at),
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
      ),
    );
  }
}
