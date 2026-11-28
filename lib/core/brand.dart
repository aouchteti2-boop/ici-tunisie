import 'package:flutter/material.dart';
import 'theme.dart';

/// Le logo Houmti : un H noir et vert citron avec un toit (la maison = les services de la 7ouma).
/// [color] blanc = version pour fond sombre ; [badge] = logo sur un carré blanc arrondi (comme l'icône de l'application).
class IciMark extends StatelessWidget {
  final double size;
  final Color color;
  final bool badge;
  const IciMark({super.key, this.size = 48, this.color = AppColors.accent, this.badge = true});
  @override
  Widget build(BuildContext context) {
    final onDark = !badge && color == Colors.white;
    final img = Image.asset(onDark ? 'assets/brand/logo_white.png' : 'assets/brand/logo.png',
        width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
    if (!badge) return SizedBox(width: size, height: size, child: img);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: size * 0.2, offset: Offset(0, size * 0.05))],
      ),
      child: Image.asset('assets/brand/logo.png', fit: BoxFit.contain, filterQuality: FilterQuality.medium),
    );
  }
}

/// Vague vert citron et noire en bas de l'écran d'ouverture.
class RedWave extends StatelessWidget {
  final double height;
  const RedWave({super.key, this.height = 140});
  @override
  Widget build(BuildContext context) => SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _WavePainter()));
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final back = Path()
      ..moveTo(0, s.height * 0.55)
      ..quadraticBezierTo(s.width * 0.55, s.height * 0.05, s.width, s.height * 0.25)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(back, Paint()..color = AppColors.accent.withValues(alpha: 0.85));
    final front = Path()
      ..moveTo(0, s.height * 0.75)
      ..quadraticBezierTo(s.width * 0.45, s.height * 0.35, s.width, s.height * 0.45)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(front, Paint()..color = AppColors.primary);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
