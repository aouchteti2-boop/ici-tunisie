import 'package:flutter/material.dart';
import 'houmti_logo.dart';
import 'theme.dart';
export 'houmti_logo.dart';

/// Le logo Houmti (H + maison + swoosh). Image fixe.
/// [color] clair (blanc) = H seul pour fond sombre ; sinon l'icône complète (carré noir arrondi).
class IciMark extends StatelessWidget {
  final double size;
  final Color color;
  final bool badge;
  const IciMark({super.key, this.size = 48, this.color = AppColors.accent, this.badge = true});
  @override
  Widget build(BuildContext context) =>
      HoumtiLogo(size: size, withBg: color.computeLuminance() <= 0.5, animate: false);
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
