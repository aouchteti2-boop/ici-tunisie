import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'glass.dart';
import 'l10n.dart';
import 'motion.dart' show tapFeedback;
import 'theme.dart';

/// Une étape de la visite guidée : un élément à éclairer (clé, ou n-ième onglet de la barre du bas) + un texte.
class TourStep {
  final GlobalKey? target;

  /// Onglet de la barre du bas à éclairer (la barre est [target], découpée en [navCount] parts égales)
  final int? navIndex;
  final int navCount;
  final String emoji;
  final String title;
  final String body;
  const TourStep({this.target, this.navIndex, this.navCount = 4, required this.emoji, required this.title, required this.body});
}

/// Visite guidée de la première connexion : l'écran s'assombrit, l'élément expliqué est éclairé dans un « trou »
/// arrondi, et une carte en verre explique à quoi il sert. « Passer » à tout moment ; rejouable depuis le Profil.
class GuidedTour {
  GuidedTour._();

  // v2 : nouvelle visite des pages d'accueil, montrée une fois à tout le monde
  static String _key(String uid) => 'lena_tour_v2_done_$uid';

  /// Montre la visite si elle n'a jamais été vue par ce compte sur ce téléphone (ou si [force]).
  static Future<void> maybeShow(BuildContext context, String uid, List<TourStep> steps, {bool force = false}) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (!force && p.getBool(_key(uid)) == true) return;
      await p.setBool(_key(uid), true);
    } catch (_) {
      if (!force) return;
    }
    if (!context.mounted) return;
    await showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.transparent,
      barrierLabel: 'tour',
      transitionDuration: const Duration(milliseconds: 280),
      // Les éléments absents de l'écran (ex. : boutique pas encore validée) sont sautés
      pageBuilder: (_, __, ___) => _TourView(
          steps: [for (final s in steps) if (s.target == null || s.target!.currentContext != null) s]),
      transitionBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );
  }
}

class _TourView extends StatefulWidget {
  final List<TourStep> steps;
  const _TourView({required this.steps});
  @override
  State<_TourView> createState() => _TourViewState();
}

class _TourViewState extends State<_TourView> {
  int _i = 0;

  Rect? _rectOf(TourStep s) {
    final ctx = s.target?.currentContext;
    final box = ctx?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final o = box.localToGlobal(Offset.zero);
    final r = o & box.size;
    if (s.navIndex == null) return r.inflate(6);
    final w = r.width / s.navCount;
    return Rect.fromLTWH(r.left + w * s.navIndex!, r.top, w, r.height).deflate(4);
  }

  void _next() {
    tapFeedback();
    if (_i >= widget.steps.length - 1) {
      Navigator.of(context).pop();
      return;
    }
    final s = widget.steps[_i + 1];
    final ctx = s.target?.currentContext;
    // Élément plus bas dans la page : on fait défiler pour l'amener à l'écran, puis on l'éclaire
    if (ctx != null && s.navIndex == null) {
      Scrollable.ensureVisible(ctx,
          alignment: 0.3, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic)
          .catchError((_) {});
      Future.delayed(const Duration(milliseconds: 380), () {
        if (mounted) setState(() => _i++);
      });
    } else {
      setState(() => _i++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final step = widget.steps[_i];
    final hole = _rectOf(step);
    final last = _i == widget.steps.length - 1;
    // La carte se place au-dessus de l'élément s'il est en bas, sinon en dessous ; au centre s'il n'y a rien à éclairer
    final below = hole != null && hole.center.dy < size.height / 2;
    final card = Glass(
      borderRadius: BorderRadius.circular(28),
      opacity: AppTheme.dark ? 0.86 : 0.9,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(16)),
            child: Text(step.emoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(step.title,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.text, letterSpacing: -0.3)),
          ),
        ]),
        const SizedBox(height: 10),
        Text(step.body, style: TextStyle(fontSize: 14.5, height: 1.4, color: AppColors.text.withValues(alpha: 0.85))),
        const SizedBox(height: 14),
        Row(children: [
          // Points de progression
          for (var k = 0; k < widget.steps.length; k++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsetsDirectional.only(end: 5),
              width: k == _i ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: k == _i ? AppColors.accentDark : AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          const Spacer(),
          if (!last)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(tr('tour_skip'), style: TextStyle(color: AppColors.textSecondary)),
            ),
          const SizedBox(width: 4),
          FilledButton(onPressed: _next, child: Text(last ? tr('tour_done') : tr('tour_next'))),
        ]),
      ]),
    );
    return Material(
      type: MaterialType.transparency,
      child: Stack(children: [
        // Voile sombre avec un trou arrondi qui glisse d'un élément à l'autre
        Positioned.fill(
          child: TweenAnimationBuilder<Rect?>(
            tween: RectTween(end: hole ?? Rect.fromCenter(center: size.center(Offset.zero), width: 0, height: 0)),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            builder: (_, r, __) => CustomPaint(painter: _HolePainter(r)),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          top: hole == null ? size.height * 0.28 : (below ? hole.bottom + 16 : null),
          bottom: hole != null && !below ? size.height - hole.top + 16 : null,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: c),
                  ),
                  child: KeyedSubtree(key: ValueKey(_i), child: card),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _HolePainter extends CustomPainter {
  final Rect? hole;
  _HolePainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final h = hole;
    final path = h == null || h.width <= 1
        ? all
        : Path.combine(PathOperation.difference, all,
            Path()..addRRect(RRect.fromRectAndRadius(h, Radius.circular(h.height / 2 > 28 ? 28 : h.height / 2))));
    canvas.drawPath(path, Paint()..color = const Color(0xB30F0F0F));
    if (h != null && h.width > 1) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(h, Radius.circular(h.height / 2 > 28 ? 28 : h.height / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HolePainter old) => old.hole != hole;
}
