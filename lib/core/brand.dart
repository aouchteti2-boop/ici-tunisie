import 'package:flutter/material.dart';
import 'theme.dart';

/// Le logo Houmti : le H noir et vert citron avec un toit, sans fond.
/// [color] : blanc = version pour fond noir, AppColors.onAccent = version toute noire pour fond vert citron,
/// sinon les couleurs d'origine. [badge] est gardé pour compatibilité (plus de carré blanc).
class IciMark extends StatelessWidget {
  final double size;
  final Color color;
  final bool badge;
  const IciMark({super.key, this.size = 48, this.color = AppColors.accent, this.badge = true});
  @override
  Widget build(BuildContext context) {
    // Logo noir sur fond clair, blanc sur fond sombre (avec la petite touche rouge des fenêtres)
    final asset = color.computeLuminance() > 0.5 ? 'assets/brand/logo_white.png' : 'assets/brand/logo.png';
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(asset, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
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
