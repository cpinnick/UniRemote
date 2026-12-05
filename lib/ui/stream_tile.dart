import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import 'style.dart';

class StreamTile extends StatelessWidget {
  const StreamTile({
    super.key,
    required this.accent,
    required this.enabled,
    required this.child,
  });
  final Color accent;
  final bool enabled;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: s.motion == 0 ? 1 : 0, end: 1),
      duration: s.time(380),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (_, v, content) => Transform.translate(
        offset: Offset(0, 7 * (1 - v)),
        child: Opacity(
          opacity: .6 + .4 * v,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: CustomPaint(
              foregroundPainter: _Grooves(
                enabled ? accent : s.sub,
                v,
                enabled && s.glow > .05,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class _Grooves extends CustomPainter {
  const _Grooves(this.accent, this.progress, this.lit);
  final Color accent;
  final double progress;
  final bool lit;
  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width * 1.08, s.height * .77);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .75;
    for (var i = 0; i < 9; i++) {
      final rx = s.width * (.24 + i * .045),
          rect = Rect.fromCenter(center: o, width: rx * 2, height: rx * .8);
      p.color = accent.withValues(alpha: lit ? 0.12 : .045);
      c.drawArc(rect, math.pi * 1.09, 1.16, false, p);
    }
    final width = s.width * .26 * progress;
    p
      ..strokeWidth = 1.25
      ..shader =
          LinearGradient(
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: lit ? 0.85 : .22),
              accent.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromLTWH(12, s.height - 1.5, width.clamp(1, s.width), 1.5),
          );
    c.drawLine(
      Offset(12, s.height - 1.5),
      Offset(12 + width, s.height - 1.5),
      p,
    );
  }

  @override
  bool shouldRepaint(_Grooves old) =>
      old.accent != accent || old.progress != progress || old.lit != lit;
}
