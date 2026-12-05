import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'style.dart';

/// A recessed metal faceplate around the physical controls.
class Chassis extends StatelessWidget {
  const Chassis({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CustomPaint(
        painter: _Machining(s),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 18, 8, 16),
          child: child,
        ),
      ),
    );
  }
}

class _Machining extends CustomPainter {
  _Machining(this.s);
  final Skin s;
  @override
  void paint(Canvas c, Size z) {
    final rect = Offset.zero & z;
    final shape = RRect.fromRectAndRadius(
      rect.deflate(.7),
      const Radius.circular(24),
    );
    final p = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          mix(s.face, s.sub, .24),
          s.face,
          mix(s.well, s.a, .07),
          s.well,
          mix(s.face, s.sub, .18),
        ],
        stops: const [0, .17, .49, .77, 1],
      ).createShader(rect);
    c.drawRRect(shape, p);
    p.shader = null;
    c.save();
    c.clipRRect(shape);
    for (double y = 3; y < z.height; y += 3.2) {
      p
        ..color = s.sub.withValues(alpha: .035 + .018 * math.sin(y * .8))
        ..strokeWidth = .65;
      c.drawLine(Offset(0, y), Offset(z.width, y - 3), p);
    }
    final center = z.center(Offset.zero), radius = z.height * .49;
    c.drawCircle(
      center,
      radius,
      p
        ..shader = RadialGradient(
          colors: [
            s.a.withValues(alpha: .19 * s.glow),
            s.a.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    p.shader = null;
    for (final x in [15.0, z.width - 15]) {
      for (final y in [11.0, z.height - 11]) {
        final o = Offset(x, y);
        c.drawCircle(o, 2.1, p..color = s.well);
        c.drawArc(
          Rect.fromCircle(center: o, radius: 2.5),
          .3,
          2.8,
          false,
          p
            ..color = s.sub.withValues(alpha: .38)
            ..style = PaintingStyle.stroke
            ..strokeWidth = .7,
        );
        c.drawLine(o - const Offset(.9, -.7), o + const Offset(.9, -.7), p);
        p.style = PaintingStyle.fill;
      }
    }
    c.restore();
    c.drawRRect(
      shape,
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            s.sub.withValues(alpha: .7),
            s.line,
            s.a.withValues(alpha: .36 * s.glow),
          ],
        ).createShader(rect),
    );
    c.drawRRect(
      shape.deflate(3.3),
      p
        ..shader = null
        ..color = s.well.withValues(alpha: .8)
        ..strokeWidth = .8,
    );
    final x = z.width * .5;
    c.drawLine(
      Offset(x - 14, 5),
      Offset(x + 14, 5),
      p
        ..color = s.a.withValues(alpha: .7)
        ..strokeWidth = 1.3,
    );
  }

  @override
  bool shouldRepaint(_Machining old) =>
      s.a != old.s.a || s.tone != old.s.tone || s.glow != old.s.glow;
}
