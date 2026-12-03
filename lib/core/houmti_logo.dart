import 'dart:math' as math;
import 'package:flutter/material.dart';

// =====================================================================================
// Logo Houmti (H + maison + swoosh), dessiné en Flutter à partir du SVG officiel
// (assets/brand/logo_anim.svg) avec la même animation :
// piliers qui montent → maison qui tombe → fenêtres qui apparaissent → swoosh qui tournoie,
// puis le logo respire et les fenêtres scintillent.
// =====================================================================================

/// [withBg] : carré noir arrondi (icône) ; sinon le H seul (pour fond sombre).
/// [animate] : animation d'entrée + respiration ; sinon image fixe.
class HoumtiLogo extends StatefulWidget {
  final double size;
  final bool withBg;
  final bool animate;
  const HoumtiLogo({super.key, this.size = 48, this.withBg = true, this.animate = true});
  @override
  State<HoumtiLogo> createState() => _HoumtiLogoState();
}

class _HoumtiLogoState extends State<HoumtiLogo> with TickerProviderStateMixin {
  // Entrée : 3,3 s ; boucle : 5 s
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3300));
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 5000));

  @override
  void initState() {
    super.initState();
    if (widget.animate && !_reduceMotion()) {
      _intro.forward().whenComplete(() {
        if (mounted) _loop.repeat();
      });
    } else {
      _intro.value = 1;
    }
  }

  bool _reduceMotion() {
    final d = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures;
    return d.disableAnimations;
  }

  @override
  void dispose() {
    _intro.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: Listenable.merge([_intro, _loop]),
            builder: (_, __) => CustomPaint(
              painter: HoumtiLogoPainter(
                t: _intro.value * 3.3,
                loop: _loop.isAnimating ? _loop.value : 0,
                withBg: widget.withBg,
              ),
            ),
          ),
        ),
      );
}

class HoumtiLogoPainter extends CustomPainter {
  /// Temps de l'entrée en secondes (0 → 3,3)
  final double t;
  /// Avancement de la boucle (0 → 1) : respiration + scintillement
  final double loop;
  final bool withBg;
  HoumtiLogoPainter({required this.t, required this.loop, required this.withBg});

  static double _p(double t, double start, double dur) => ((t - start) / dur).clamp(0.0, 1.0);

  // cubic-bezier(.2,1.3,.4,1) et (.2,1.6,.4,1) : léger dépassement
  static const _rise = Cubic(0.2, 1.3, 0.4, 1);
  static const _pop = Cubic(0.2, 1.6, 0.4, 1);
  static const _spin = Cubic(0.2, 0.9, 0.3, 1);

  static final Path _swoosh = Path()
    ..moveTo(115, 820)
    ..cubicTo(150, 950, 600, 900, 900, 760)
    ..cubicTo(1100, 670, 1200, 500, 1160, 400)
    ..cubicTo(1130, 330, 1070, 305, 1035, 302)
    ..cubicTo(1170, 350, 1160, 470, 1050, 580)
    ..cubicTo(900, 720, 450, 880, 200, 850)
    ..cubicTo(150, 840, 120, 830, 115, 820)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 1024, size.height / 1024);

    if (withBg) {
      final bg = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 1024, 1024), const Radius.circular(230));
      canvas.drawRRect(
        bg,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1C1C1E), Color(0xFF050505)],
          ).createShader(const Rect.fromLTWH(0, 0, 1024, 1024)),
      );
    }

    // Respiration de l'ensemble
    final breathe = 1 + 0.02 * (0.5 - 0.5 * math.cos(loop * 2 * math.pi));
    canvas.translate(512, 512);
    canvas.scale(breathe);
    canvas.translate(-512, -512);

    canvas.translate(73, 102);
    canvas.scale(0.68);

    // ---- piliers du H (montent depuis le bas)
    void pillar(double x, double w, Color top, Color bottom, double start) {
      final k = _rise.transform(_p(t, start, 0.9));
      if (k <= 0) return;
      const y = 158.0, h = 887.0;
      final rect = Rect.fromLTWH(x, y, w, h);
      canvas.save();
      canvas.translate(0, y + h);
      canvas.scale(1, k);
      canvas.translate(0, -(y + h));
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(130)),
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, bottom])
              .createShader(rect),
      );
      canvas.restore();
    }

    pillar(238, 262, const Color(0xFFFFFFFF), const Color(0xFFC9C9CC), 0);
    pillar(752, 260, const Color(0xFF8E8E93), const Color(0xFF4A4A4E), 0.2);

    // ---- maison (tombe doucement)
    void drop(double start, void Function(Paint p) draw) {
      final k = Curves.easeOut.transform(_p(t, start, 0.7));
      if (k <= 0) return;
      canvas.save();
      canvas.translate(0, -40 * (1 - k));
      draw(Paint()..color = Colors.white.withValues(alpha: k));
      canvas.restore();
    }

    // corps
    drop(0.9, (p) {
      final path = Path()
        ..moveTo(500, 520)
        ..lineTo(633, 440)
        ..lineTo(872, 592)
        ..lineTo(752, 660)
        ..lineTo(500, 770)
        ..close();
      canvas.drawPath(path, Paint()..color = const Color(0xFF0A0A0A).withValues(alpha: p.color.a));
    });
    // toit
    drop(1.05, (p) {
      final path = Path()
        ..moveTo(633, 352)
        ..lineTo(940, 545)
        ..lineTo(872, 597)
        ..lineTo(633, 432)
        ..lineTo(250, 662)
        ..lineTo(250, 577)
        ..close();
      canvas.drawPath(path, Paint()..color = const Color(0xFFF2F2F4).withValues(alpha: p.color.a));
    });
    // cheminée
    drop(1.2, (p) {
      final paint = Paint()..color = const Color(0xFFF2F2F4).withValues(alpha: p.color.a);
      canvas.drawRect(const Rect.fromLTWH(800, 365, 105, 60), paint);
      canvas.drawRect(const Rect.fromLTWH(815, 425, 78, 120), paint);
    });

    // ---- fenêtres (pop une par une, puis scintillent)
    const wins = [Offset(555, 530), Offset(640, 530), Offset(555, 607), Offset(640, 607)];
    for (var i = 0; i < 4; i++) {
      final k = _pop.transform(_p(t, 1.6 + i * 0.15, 0.45));
      if (k <= 0) continue;
      // scintillement décalé pour chaque fenêtre (pendant la boucle)
      final tw = loop == 0 ? 1.0 : 0.725 + 0.275 * math.cos(((loop * 5 / 3) - i * 0.4 / 3) * 2 * math.pi);
      final c = wins[i] + const Offset(32.5, 32.5);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(k);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 65, height: 65), const Radius.circular(14)),
        Paint()..color = const Color(0xFFF2F2F4).withValues(alpha: (k.clamp(0.0, 1.0)) * tw),
      );
      canvas.restore();
    }

    // ---- swoosh (entre en tournoyant, puis flotte)
    final ks = _spin.transform(_p(t, 2.2, 1.0));
    if (ks > 0) {
      final b = _swoosh.getBounds();
      final float = loop == 0 ? 0.0 : (0.5 - 0.5 * math.cos(loop * 5 / 4 * 2 * math.pi));
      final angle = (-35 * (1 - ks) - 2.5 * float) * math.pi / 180;
      final sc = (0.6 + 0.4 * ks) * (1 + 0.015 * float);
      canvas.save();
      canvas.translate(b.center.dx, b.center.dy);
      canvas.rotate(angle);
      canvas.scale(sc);
      canvas.translate(-b.center.dx, -b.center.dy);
      final a = ks.clamp(0.0, 1.0);
      canvas.drawPath(
          _swoosh,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFF0A0A0A).withValues(alpha: a));
      canvas.drawPath(
          _swoosh,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [const Color(0xFFD8D8DC).withValues(alpha: a), Colors.white.withValues(alpha: a)],
            ).createShader(b));
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant HoumtiLogoPainter old) => old.t != t || old.loop != loop || old.withBg != withBg;
}
