import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'theme.dart';

/// Le symbole Houmti : un pin de localisation surmonté d'un toit (la maison = les services à domicile).
class IciMark extends StatelessWidget {
  final double size;
  final Color color;
  const IciMark({super.key, this.size = 48, this.color = AppColors.primary});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _IciMarkPainter(color)));
}

class _IciMarkPainter extends CustomPainter {
  final Color color;
  _IciMarkPainter(this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final fill = Paint()..color = color..isAntiAlias = true;
    // Toit
    final roof = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.12, h * 0.38)
        ..lineTo(w * 0.50, h * 0.06)
        ..lineTo(w * 0.88, h * 0.38),
      roof,
    );
    // Cheminée
    canvas.drawRect(Rect.fromLTRB(w * 0.66, h * 0.10, w * 0.76, h * 0.24), fill);
    // Pin : cercle + pointe (dessinés séparément pour éviter un trait blanc entre les deux)
    final c = Offset(w * 0.5, h * 0.56);
    final r = w * 0.23;
    canvas.drawCircle(c, r, fill);
    const a = math.pi / 5;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - r * math.sin(a), c.dy + r * math.cos(a))
        ..lineTo(w * 0.5, h * 0.98)
        ..lineTo(c.dx + r * math.sin(a), c.dy + r * math.cos(a))
        ..close(),
      fill,
    );
    // Trou blanc au centre
    canvas.drawCircle(c, r * 0.42, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _IciMarkPainter old) => old.color != color;
}

/// Vague rouge en bas de l'écran d'ouverture.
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
    canvas.drawPath(back, Paint()..color = AppColors.primary.withValues(alpha: 0.25));
    final front = Path()
      ..moveTo(0, s.height * 0.75)
      ..quadraticBezierTo(s.width * 0.45, s.height * 0.35, s.width, s.height * 0.45)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(colors: [AppColors.primary, AppColors.dark], begin: Alignment.topLeft, end: Alignment.bottomRight)
            .createShader(Offset.zero & s),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
