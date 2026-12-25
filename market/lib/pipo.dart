// Pipo, la mascotte de LENA : il accompagne le commerçant (premiers pas, série de jours, objectif de la semaine, badges)
// et le client (commande envoyée). Images : assets/pipo/<pose>.webp (salut, sourire, colis, saut).
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'i18n.dart';
import 'more.dart' show shareLink;
import 'studio.dart' show openVisualStudio;

/// Pipo vivant : il flotte, cligne des yeux, apparaît avec un petit « pop » et saute quand on le touche.
/// (Tout s'arrête si l'appareil demande moins d'animations.)
class Pipo extends StatefulWidget {
  final String pose;
  final double size;
  final bool float;
  const Pipo(this.pose, {super.key, this.size = 110, this.float = true});
  @override
  State<Pipo> createState() => _PipoState();
}

class _PipoState extends State<Pipo> with TickerProviderStateMixin {
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _jump = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  Timer? _blinkT;
  bool _closed = false, _still = false;
  final _rnd = math.Random();

  bool get _canBlink => widget.pose == 'sourire';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_canBlink) precacheImage(const AssetImage('assets/pipo/clin.webp'), context);
    if (_still) {
      _float.stop();
      _pop.value = 1;
      _blinkT?.cancel();
      return;
    }
    if (widget.float && !_float.isAnimating) _float.repeat(reverse: true);
    if (_pop.value == 0 && !_pop.isAnimating) _pop.forward();
    if (_canBlink && _blinkT == null) _scheduleBlink();
  }

  void _scheduleBlink() {
    _blinkT = Timer(Duration(milliseconds: 2600 + _rnd.nextInt(2600)), () async {
      if (!mounted) return;
      setState(() => _closed = true);
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;
      setState(() => _closed = false);
      // parfois un double clignement, comme un vrai
      if (_rnd.nextInt(4) == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 160));
        if (!mounted) return;
        setState(() => _closed = true);
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (mounted) setState(() => _closed = false);
      }
      if (mounted) _scheduleBlink();
    });
  }

  void _tap() {
    if (_still) return;
    HapticFeedback.lightImpact();
    _jump.forward(from: 0);
    if (_canBlink) {
      setState(() => _closed = true);
      Future<void>.delayed(const Duration(milliseconds: 420), () { if (mounted) setState(() => _closed = false); });
    }
  }

  @override
  void dispose() {
    _blinkT?.cancel();
    _float.dispose();
    _pop.dispose();
    _jump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _closed && _canBlink ? 'clin' : widget.pose;
    final img = Image.asset('assets/pipo/$name.webp', width: widget.size, height: widget.size, fit: BoxFit.contain, gaplessPlayback: true,
        errorBuilder: (_, __, ___) => Icon(Icons.emoji_nature_rounded, size: widget.size * .6, color: cBlue));
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: Listenable.merge([_float, _pop, _jump]),
        builder: (_, child) {
          final f = Curves.easeInOut.transform(_float.value);
          final p = Curves.elasticOut.transform(_pop.value.clamp(0, 1).toDouble());
          final j = _jump.value;
          // saut : monte puis retombe, s'écrase un peu à l'atterrissage, et se dandine
          final up = j < .5 ? Curves.easeOut.transform(j * 2) : 1 - Curves.easeIn.transform((j - .5) * 2);
          final squash = j > .85 ? math.sin((j - .85) / .15 * math.pi) * .10 : 0.0;
          final wiggle = j == 0 ? 0.0 : math.sin(j * math.pi * 4) * .08 * (1 - j);
          return Transform.translate(
            offset: Offset(0, -6 * f - widget.size * .22 * up),
            child: Transform.rotate(
              angle: wiggle,
              child: Transform.scale(scaleX: p * (1 + squash), scaleY: p * (1 - squash), alignment: Alignment.bottomCenter, child: child),
            ),
          );
        },
        child: Semantics(label: 'Pipo', image: true, child: img),
      ),
    );
  }
}

/// Fenêtre de fête : Pipo saute de joie (badge gagné, commande envoyée…).
Future<void> showPipo(BuildContext context, {String pose = 'saut', required String title, required String text, String? button}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x990B1F3A),
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (c, _, __) => Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 320,
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
          decoration: BoxDecoration(color: Theme.of(c).colorScheme.surface, borderRadius: BorderRadius.circular(28)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Pipo(pose, size: 150),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: cMuted, height: 1.4)),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: cOrange, padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: () => Navigator.pop(c),
                child: Text(button ?? t('pp_ok'), style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ),
      ),
    ),
    transitionBuilder: (_, a, __, child) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: a, child: child),
    ),
  );
}

const _badgeEmoji = {
  'products3': '🛍️', 'sale1': '🎉', 'sale10': '🔟', 'sale50': '🚀', 'sale100': '🏆', 'reviews5': '⭐', 'streak7': '🔥', 'streak30': '💎',
};

String _badgeName(String b) => b.startsWith('goal_') ? t('pp_b_goal') : t('pp_b_$b');

/// Carte Pipo en haut de « Ma page » du commerçant.
class PipoMerchantCard extends StatefulWidget {
  final Map<String, dynamic> merchant;
  final VoidCallback onReload;
  const PipoMerchantCard({super.key, required this.merchant, required this.onReload});
  @override
  State<PipoMerchantCard> createState() => _PipoMerchantCardState();
}

class _PipoMerchantCardState extends State<PipoMerchantCard> {
  Map<String, dynamic>? _d;
  bool _celebrating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_pipo_merchant'));
      if (!mounted) return;
      setState(() => _d = d);
      final fresh = [for (final e in (d['new'] is List ? d['new'] as List : const [])) '$e'];
      if (fresh.isNotEmpty && !_celebrating) {
        _celebrating = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final b = fresh.last;
          await showPipo(context,
              title: '${_badgeEmoji[b] ?? '🎯'} ${_badgeName(b)}',
              text: fresh.length > 1 ? tf('pp_new_many', {'n': fresh.length}) : t('pp_new_one'));
          await sb.rpc('mk_pipo_seen').catchError((_) => null);
          _celebrating = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _d = const {});
    }
  }

  Future<void> _goal() async {
    final cur = (_d?['goal'] as num?)?.toInt() ?? 5;
    final ctl = TextEditingController(text: '$cur');
    final v = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('pp_goal_t')),
        content: TextField(controller: ctl, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: t('pp_orders'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, int.tryParse(ctl.text.trim())), child: Text(t('save'))),
        ],
      ),
    );
    if (v == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_pipo_goal', params: {'p_goal': v}))) _load();
  }

  void _step(String k) {
    final m = widget.merchant;
    switch (k) {
      case 'logo':
        openVisualStudio(context, tab: 'settings');
      case 'products':
        openVisualStudio(context, tab: 'products');
      case 'site':
        openVisualStudio(context);
      default:
        shareLink(context, 's', '${m['id']}', '${m['name']} – LENA');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const Skeleton(height: 150);
    if (d.isEmpty) return const SizedBox.shrink();
    final steps = asList(d['steps']);
    final done = steps.where((s) => s['done'] == true).length;
    final onboarded = d['onboarded'] == true;
    final streak = (d['streak'] as num?)?.toInt() ?? 0;
    final goal = (d['goal'] as num?)?.toInt() ?? 5;
    final week = (d['week'] as num?)?.toInt() ?? 0;
    final badges = [for (final e in (d['badges'] is List ? d['badges'] as List : const [])) '$e'];

    final m = widget.merchant;
    final hour = DateTime.now().hour;
    final closed = '${m['closed_until'] ?? ''}'.isNotEmpty;
    final night = hour >= 23 || hour < 6;
    final bubble = closed
        ? t('pp_say_closed')
        : night
        ? t('pp_say_night')
        : onboarded
        ? (week >= goal ? t('pp_say_goal') : streak >= 3 ? tf('pp_say_streak', {'n': streak}) : t('pp_say_hi'))
        : tf('pp_say_start', {'n': steps.length - done});

    return Box(color: const Color(0xFFFFF6EF), padding: const EdgeInsets.fromLTRB(14, 14, 14, 10), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Pipo(closed || night ? 'dodo' : onboarded ? (week >= goal ? 'saut' : 'sourire') : 'salut', size: 84),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x110B1F3A), blurRadius: 10, offset: Offset(0, 3))]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pipo', style: TextStyle(fontWeight: FontWeight.w900, color: cOrange, fontSize: 12.5)),
              const SizedBox(height: 2),
              Text(bubble, style: const TextStyle(fontWeight: FontWeight.w700, height: 1.35)),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      if (!onboarded) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: steps.isEmpty ? 0 : done / steps.length, minHeight: 8, backgroundColor: const Color(0xFFFFE2CF), color: cOrange),
        ),
        const SizedBox(height: 6),
        for (final s in steps)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            visualDensity: const VisualDensity(vertical: -2),
            leading: Icon(s['done'] == true ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: s['done'] == true ? cGreen : cMuted),
            title: Text(
              s['k'] == 'products' && s['done'] != true ? '${t('pp_s_products')} (${s['n'] ?? 0}/${s['of'] ?? 3})' : t('pp_s_${s['k']}'),
              style: TextStyle(fontWeight: FontWeight.w700, decoration: s['done'] == true ? TextDecoration.lineThrough : null, color: s['done'] == true ? cMuted : null),
            ),
            trailing: s['done'] == true ? null : const Icon(Icons.chevron_right_rounded),
            onTap: s['done'] == true ? null : () => _step('${s['k']}'),
          ),
      ] else ...[
        Row(children: [
          Expanded(child: _stat('🔥', '$streak', t(streak == 1 ? 'pp_day' : 'pp_days'))),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _goal,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('🎯 $week / $goal', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
                    const Icon(Icons.edit_rounded, size: 16, color: cMuted),
                  ]),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(value: goal == 0 ? 0 : (week / goal).clamp(0, 1).toDouble(), minHeight: 7, backgroundColor: const Color(0xFFEDEFF3), color: week >= goal ? cGreen : cOrange),
                  ),
                  const SizedBox(height: 4),
                  Text(t('pp_week'), style: const TextStyle(color: cMuted, fontSize: 12)),
                ]),
              ),
            ),
          ),
        ]),
        if (badges.isNotEmpty) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 34,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final b in badges)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFFFFD9C2)),
                    label: Text('${_badgeEmoji[b] ?? '🎯'} ${_badgeName(b)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ),
                ),
            ]),
          ),
        ],
      ],
    ]);
  }

  Widget _stat(String emoji, String value, String label) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$emoji $value', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: cMuted, fontSize: 12)),
        ]),
      );
}

/// Pipo explique où en est la commande, en une phrase (écran de suivi du client).
class PipoOrderNote extends StatelessWidget {
  final String status;
  const PipoOrderNote({super.key, required this.status});
  @override
  Widget build(BuildContext context) {
    final (pose, key) = switch (status) {
      'pending_merchant' => ('sourire', 'pc_o_wait'),
      'accepted' || 'awaiting_assignment' || 'assigned_company' || 'assigned_driver' => ('colis', 'pc_o_prep'),
      'picked_up' || 'in_transit' || 'out_for_delivery' => ('colis', 'pc_o_road'),
      'delivered' => ('saut', 'pc_o_done'),
      _ => ('dodo', 'pc_o_stop'),
    };
    return Box(color: const Color(0xFFFFF6EF), padding: const EdgeInsets.fromLTRB(12, 10, 14, 10), children: [
      Row(children: [
        Pipo(pose, size: 64),
        const SizedBox(width: 10),
        Expanded(child: Text(t(key), style: const TextStyle(fontWeight: FontWeight.w800, height: 1.35))),
      ]),
    ]);
  }
}
