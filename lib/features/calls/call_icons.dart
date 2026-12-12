import 'package:flutter/material.dart';

/// Icônes de l'écran d'appel dessinées en vecteur (pas de police) :
/// elles s'affichent toujours, sur le web comme sur Android.
enum CallGlyph { call, hangup, mic, micOff, speaker, close }

const Map<CallGlyph, String> _paths = {
  CallGlyph.call:
      'M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z',
  CallGlyph.hangup:
      'M12 9c-1.6 0-3.15.25-4.6.72v3.1c0 .39-.23.74-.56.9-.98.49-1.87 1.12-2.66 1.85-.18.18-.43.28-.7.28-.28 0-.53-.11-.71-.29L.29 13.08c-.18-.17-.29-.42-.29-.7 0-.28.11-.53.29-.71C3.34 8.78 7.46 7 12 7s8.66 1.78 11.71 4.67c.18.18.29.43.29.71 0 .28-.11.53-.29.71l-2.48 2.48c-.18.18-.43.29-.71.29-.27 0-.52-.11-.7-.28-.79-.74-1.69-1.36-2.67-1.85-.33-.16-.56-.5-.56-.9v-3.1C15.15 9.25 13.6 9 12 9z',
  CallGlyph.mic:
      'M12 14c1.66 0 2.99-1.34 2.99-3L15 5c0-1.66-1.34-3-3-3S9 3.34 9 5v6c0 1.66 1.34 3 3 3zm5.3-3c0 3-2.54 5.1-5.3 5.1S6.7 14 6.7 11H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c3.28-.48 6-3.3 6-6.72h-1.7z',
  CallGlyph.micOff:
      'M19 11h-1.7c0 .74-.16 1.43-.43 2.05l1.23 1.23c.56-.98.9-2.09.9-3.28zm-4.02.17c0-.06.02-.11.02-.17V5c0-1.66-1.34-3-3-3S9 3.34 9 5v.18l5.98 5.99zM4.27 3L3 4.27l6.01 6.01V11c0 1.66 1.33 3 2.99 3 .22 0 .44-.03.65-.08l1.66 1.66c-.71.33-1.5.52-2.31.52-2.76 0-5.3-2.1-5.3-5.1H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c.91-.13 1.77-.45 2.54-.9L19.73 21 21 19.73 4.27 3z',
  CallGlyph.speaker:
      'M3 9v6h4l5 5V4L7 9H3zm13.5 3c0-1.77-1.02-3.29-2.5-4.03v8.05c1.48-.73 2.5-2.25 2.5-4.02zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z',
  CallGlyph.close:
      'M19 6.41L17.59 5 12 10.59 6.41 5 5 6.41 10.59 12 5 17.59 6.41 19 12 13.41 17.59 19 19 17.59 13.41 12z',
};

final Map<CallGlyph, Path> _cache = {};

Path _parse(String d) {
  final path = Path();
  final tokens = RegExp(r'[MmLlHhVvCcSsZz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d).map((m) => m.group(0)!).toList();
  var i = 0;
  String cmd = 'M';
  double x = 0, y = 0, sx = 0, sy = 0, cx2 = 0, cy2 = 0;
  String prev = '';
  double n() => double.parse(tokens[i++]);
  bool isNum(int k) => k < tokens.length && !RegExp(r'^[A-Za-z]$').hasMatch(tokens[k]);
  while (i < tokens.length) {
    if (!isNum(i)) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    switch (cmd.toUpperCase()) {
      case 'M':
        x = (rel ? x : 0) + n();
        y = (rel ? y : 0) + n();
        path.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
        prev = 'M';
        continue;
      case 'L':
        x = (rel ? x : 0) + n();
        y = (rel ? y : 0) + n();
        path.lineTo(x, y);
        break;
      case 'H':
        x = (rel ? x : 0) + n();
        path.lineTo(x, y);
        break;
      case 'V':
        y = (rel ? y : 0) + n();
        path.lineTo(x, y);
        break;
      case 'C':
        final x1 = (rel ? x : 0) + n(), y1 = (rel ? y : 0) + n();
        final x2 = (rel ? x : 0) + n(), y2 = (rel ? y : 0) + n();
        final ex = (rel ? x : 0) + n(), ey = (rel ? y : 0) + n();
        path.cubicTo(x1, y1, x2, y2, ex, ey);
        cx2 = x2;
        cy2 = y2;
        x = ex;
        y = ey;
        prev = 'C';
        continue;
      case 'S':
        final x1 = prev == 'C' ? 2 * x - cx2 : x, y1 = prev == 'C' ? 2 * y - cy2 : y;
        final x2 = (rel ? x : 0) + n(), y2 = (rel ? y : 0) + n();
        final ex = (rel ? x : 0) + n(), ey = (rel ? y : 0) + n();
        path.cubicTo(x1, y1, x2, y2, ex, ey);
        cx2 = x2;
        cy2 = y2;
        x = ex;
        y = ey;
        prev = 'C';
        continue;
      case 'Z':
        path.close();
        x = sx;
        y = sy;
        break;
    }
    prev = cmd.toUpperCase();
  }
  return path;
}

class CallIcon extends StatelessWidget {
  final CallGlyph glyph;
  final double size;
  final Color color;
  const CallIcon(this.glyph, {super.key, this.size = 30, this.color = Colors.white});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _P(glyph, color)));
}

class _P extends CustomPainter {
  final CallGlyph g;
  final Color c;
  _P(this.g, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final p = _cache.putIfAbsent(g, () => _parse(_paths[g]!));
    canvas.save();
    canvas.scale(s.width / 24, s.height / 24);
    canvas.drawPath(p, Paint()..color = c..isAntiAlias = true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_P o) => o.g != g || o.c != c;
}
