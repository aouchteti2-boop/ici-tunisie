import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'config.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

const _blue = Color(0xFF1565D8);
const _orange = Color(0xFFF2551D);
const _green = Color(0xFF16A34A);

/// Profil complété : une jauge (pourcentage) et la liste des points à remplir.
/// Chaque point manquant ouvre l'écran où on le remplit ; la carte se recharge au retour.
/// [actions] : clé du point → action (ouvrir un écran). Clés : photo, cover, description, hours, position,
/// products, product_photos, phone, services, zones, portfolio, drv_vehicle, drv_zone, drv_price, drv_bio,
/// drv_cin, drv_license, drv_license_exp.
class ProfileCompletionCard extends StatefulWidget {
  final Map<String, Future<void> Function()> actions;

  /// N'afficher que pour ce rôle (ex. « client » sur l'accueil client, pas pour un livreur en mode client)
  final String? onlyRole;

  /// Cacher la carte quand le profil est complet
  final bool hideWhenFull;
  const ProfileCompletionCard({super.key, required this.actions, this.onlyRole, this.hideWhenFull = false});
  @override
  State<ProfileCompletionCard> createState() => _ProfileCompletionCardState();
}

class _ProfileCompletionCardState extends State<ProfileCompletionCard> {
  Map<String, dynamic>? _data;
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_profile_completion');
      if (mounted) setState(() => _data = r is Map ? Map<String, dynamic>.from(r) : null);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) return const SizedBox.shrink();
    if (widget.onlyRole != null && d['role'] != widget.onlyRole) return const SizedBox.shrink();
    if (widget.hideWhenFull && ((d['pct'] as num?) ?? 0) >= 100) return const SizedBox.shrink();
    final pct = ((d['pct'] as num?) ?? 0).toInt();
    final items = [for (final i in (d['items'] as List? ?? const [])) Map<String, dynamic>.from(i as Map)];
    final missing = items.where((i) => i['done'] != true).toList();
    final done = items.where((i) => i['done'] == true).toList();
    final full = missing.isEmpty;
    final color = full ? _green : (pct >= 60 ? _blue : _orange);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: const Color(0xFF0B1F3A).withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: full
              ? null
              : () {
                  tapFeedback();
                  setState(() => _open = !_open);
                },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              _Gauge(pct: pct, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(full ? tr('pc_full') : tr('pc_title').replaceAll('{p}', '$pct'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.text)),
                  const SizedBox(height: 2),
                  Text(
                      full
                          ? tr('pc_full_sub')
                          : tr('pc_sub').replaceAll('{n}', '${missing.length}'),
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  if (!full) ...[
                    const SizedBox(height: 8),
                    // Petite barre de progression par points
                    Row(children: [
                      for (var k = 0; k < items.length; k++) ...[
                        Expanded(
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: k < done.length ? color : AppColors.surface,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        if (k < items.length - 1) const SizedBox(width: 3),
                      ],
                    ]),
                  ],
                ]),
              ),
              if (!full) ...[
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(Icons.expand_more_rounded, color: AppColors.textSecondary),
                ),
              ],
            ]),
          ),
        ),
        if (!full)
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _open ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: _missingPreview(missing),
            secondChild: Column(children: [
              Divider(height: 1, color: AppColors.border),
              for (final i in [...missing, ...done]) _row(i),
              const SizedBox(height: 6),
            ]),
          ),
      ]),
    );
  }

  /// Fermé : le prochain point à remplir, en un bouton
  Widget _missingPreview(List<Map<String, dynamic>> missing) {
    final next = missing.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Material(
        color: _orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _go('${next['key']}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              const Icon(Icons.add_circle_rounded, color: _orange, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${tr('pc_next')} ${tr('pc_${next['key']}')}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: AppColors.text)),
              ),
              const Icon(Icons.chevron_right_rounded, color: _orange),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _go(String key) async {
    final a = widget.actions[key];
    if (a == null) return;
    tapFeedback();
    await a();
    await _load();
  }

  Widget _row(Map<String, dynamic> i) {
    final ok = i['done'] == true;
    final key = '${i['key']}';
    return InkWell(
      onTap: ok || widget.actions[key] == null ? null : () => _go(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ok ? _green : Colors.transparent,
              border: ok ? null : Border.all(color: _orange, width: 2),
            ),
            child: ok ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(tr('pc_$key'),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: ok ? FontWeight.w500 : FontWeight.w700,
                  color: ok ? AppColors.textSecondary : AppColors.text,
                  decoration: ok ? TextDecoration.lineThrough : null,
                )),
          ),
          if (!ok) Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
        ]),
      ),
    );
  }
}

/// Jauge ronde avec le pourcentage au milieu
class _Gauge extends StatelessWidget {
  final int pct;
  final Color color;
  const _Gauge({required this.pct, required this.color});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: pct / 100),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => SizedBox(
          width: 64,
          height: 64,
          child: CustomPaint(
            painter: _GaugePainter(v, color, AppColors.surface),
            child: Center(
              child: Text('${(v * 100).round()}%',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.text)),
            ),
          ),
        ),
      );
}

class _GaugePainter extends CustomPainter {
  final double v;
  final Color color;
  final Color track;
  _GaugePainter(this.v, this.color, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(4, 4, size.width - 8, size.height - 8);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(r, math.pi * 0.75, math.pi * 1.5, false, base);
    if (v > 0) {
      canvas.drawArc(r, math.pi * 0.75, math.pi * 1.5 * v.clamp(0.0, 1.0), false, base..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter o) => o.v != v || o.color != color;
}
