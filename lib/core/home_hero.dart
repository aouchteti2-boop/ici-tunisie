import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
import 'glass.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

/// Repères de la visite guidée sur les pages d'accueil (une seule page d'accueil est affichée à la fois).
class HomeTourKeys {
  HomeTourKeys._();
  // Client
  static final choices = GlobalKey(debugLabel: 'tour_choices');
  static final offers = GlobalKey(debugLabel: 'tour_offers');
  static final map = GlobalKey(debugLabel: 'tour_map');
  // Commerçant / pro
  static final proTodo = GlobalKey(debugLabel: 'tour_pro_todo');
  static final proTools = GlobalKey(debugLabel: 'tour_pro_tools');
  // Livreur
  static final drvSwitch = GlobalKey(debugLabel: 'tour_drv_switch');
  static final drvMap = GlobalKey(debugLabel: 'tour_drv_map');
  static final drvStats = GlobalKey(debugLabel: 'tour_drv_stats');
}

/// « Bonjour » ou « Bonsoir » selon l'heure
String helloWord() {
  final h = DateTime.now().hour;
  return h >= 18 || h < 4 ? tr('good_evening') : tr('hello');
}

/// En-tête vivant des pages d'accueil : dégradé de la marque, bulles de couleur qui flottent doucement,
/// main qui fait coucou, titre, phrase et un contenu facultatif dessous (statut, bouton…).
class LenaHero extends StatefulWidget {
  final String title;
  final String? subtitle;
  final String wave;
  final Widget? trailing;
  final Widget? bottom;
  final Gradient gradient;
  const LenaHero({
    super.key,
    required this.title,
    this.subtitle,
    this.wave = '👋',
    this.trailing,
    this.bottom,
    this.gradient = brandGradient,
  });

  @override
  State<LenaHero> createState() => _LenaHeroState();
}

class _LenaHeroState extends State<LenaHero> with TickerProviderStateMixin {
  late final _float = AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  late final _hand = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();

  @override
  void dispose() {
    _float.dispose();
    _hand.dispose();
    super.dispose();
  }

  Widget _bubble(double size, Color color) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      );

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: widget.gradient),
          child: Stack(children: [
            // Bulles de couleur qui bougent lentement (orange, bleu clair)
            AnimatedBuilder(
              animation: _float,
              builder: (_, __) {
                final a = _float.value * 2 * math.pi;
                return Stack(children: [
                  PositionedDirectional(
                    end: -40 + math.sin(a) * 12,
                    top: -50 + math.cos(a) * 10,
                    child: _bubble(150, const Color(0xFFF2551D).withValues(alpha: 0.9)),
                  ),
                  PositionedDirectional(
                    end: 70 + math.cos(a) * 8,
                    bottom: -36 + math.sin(a) * 8,
                    child: _bubble(70, Colors.white.withValues(alpha: 0.12)),
                  ),
                  PositionedDirectional(
                    start: -30 + math.sin(a + 1) * 6,
                    bottom: -60,
                    child: _bubble(120, const Color(0xFF0B1F3A).withValues(alpha: 0.35)),
                  ),
                ]);
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${widget.title} '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: AnimatedBuilder(
                            animation: _hand,
                            builder: (_, child) => Transform.rotate(
                              angle: math.sin(_hand.value * math.pi * 4) * 0.45 * (1 - _hand.value),
                              alignment: const Alignment(0.3, 0.8),
                              child: child,
                            ),
                            child: Text(widget.wave, style: const TextStyle(fontSize: 26)),
                          ),
                        ),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 26, height: 1.15, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: Colors.white),
                    ),
                  ),
                  if (widget.trailing != null) ...[const SizedBox(width: 10), widget.trailing!],
                ]),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(widget.subtitle!,
                      style: const TextStyle(fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFFDCE8FB))),
                ],
                if (widget.bottom != null) ...[const SizedBox(height: 16), widget.bottom!],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Une action d'une grille d'accueil
class HomeAction {
  final String emoji;
  final IconData? icon;
  final Color? color;
  final String label;
  final String? badge;
  final VoidCallback onTap;
  const HomeAction({this.emoji = '', this.icon, this.color, required this.label, this.badge, required this.onTap});
}

/// Grille compacte d'outils (4 par ligne) : tuile de couleur + nom court. Remplace les longues listes de cartes.
class HomeActionGrid extends StatelessWidget {
  final List<HomeAction> actions;
  final int columns;
  const HomeActionGrid({super.key, required this.actions, this.columns = 4});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const gap = 10.0;
        final w = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: 14, children: [
          for (final (n, a) in actions.indexed)
            SizedBox(
              width: w,
              child: Pressable(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    tapFeedback();
                    a.onTap();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Stack(clipBehavior: Clip.none, children: [
                        Builder(builder: (_) {
                          final m = a.icon != null ? (a.icon!, a.color ?? lenaCycle(n)) : ArtIcon.lookEmoji(a.emoji);
                          return m == null
                              ? SizedBox(
                                  width: 54,
                                  height: 54,
                                  child: Center(child: Text(a.emoji, style: const TextStyle(fontSize: 28))))
                              : IosTile(icon: m.$1, color: a.color ?? lenaCycle(n), size: 54);
                        }),
                        if (a.badge != null)
                          PositionedDirectional(
                            top: -5,
                            end: -6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                  color: AppColors.red,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.bg, width: 2)),
                              child: Text(a.badge!,
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                            ),
                          ),
                      ]),
                      const SizedBox(height: 7),
                      Text(a.label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.text)),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// Grande carte « à faire maintenant » : chiffre + libellé, orange quand quelque chose attend
class HomeCountCard extends StatelessWidget {
  final IconData icon;
  final int count;
  final String label;
  final VoidCallback? onTap;
  const HomeCountCard({super.key, required this.icon, required this.count, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final hot = count > 0;
    return Expanded(
      child: Pressable(
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: hot ? warmGradient : null,
              color: hot ? null : AppColors.card,
              borderRadius: BorderRadius.circular(22),
              border: hot ? null : Border.all(color: AppColors.border),
              boxShadow: hot
                  ? [BoxShadow(color: const Color(0xFFF2551D).withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 8))]
                  : null,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onTap == null
                  ? null
                  : () {
                      tapFeedback();
                      onTap!();
                    },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(icon, size: 24, color: hot ? Colors.white : AppColors.primary),
                    const Spacer(),
                    Icon(Icons.arrow_forward_rounded, size: 18, color: hot ? Colors.white70 : AppColors.textSecondary),
                  ]),
                  const SizedBox(height: 10),
                  Text('$count',
                      style: TextStyle(
                          fontSize: 32, height: 1, fontWeight: FontWeight.w900, color: hot ? Colors.white : AppColors.text)),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700, color: hot ? Colors.white : AppColors.textSecondary)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
