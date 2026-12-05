import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum G {
  remote,
  apps,
  tv,
  sliders,
  power,
  wave,
  plus,
  minus,
  volume,
  mute,
  channel,
  up,
  down,
  left,
  right,
  back,
  home,
  gesture,
  keypad,
  source,
  mic,
  more,
  settings,
  check,
  alert,
  lock,
  keyboard,
  link,
  scan,
  star,
  edit,
  trash,
  play,
  pause,
  stop,
  rewind,
  forward,
  info,
  guide,
  exit,
  refresh,
  palette,
  spark,
  search,
  close,
  arrow,
  menu,
  sun,
  moon,
  signal,
  grip,
  heart,
}

class Glyph extends StatelessWidget {
  const Glyph(this.g, {super.key, this.size = 22, this.color});
  final G g;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Glyph(
      g,
      color ??
          DefaultTextStyle.of(context).style.color ??
          const Color(0xffeeeeee),
    ),
  );
}

class _Glyph extends CustomPainter {
  const _Glyph(this.g, this.color);
  final G g;
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 24, s.height / 24);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double x, double y, double a, double b) =>
        c.drawLine(Offset(x, y), Offset(a, b), p);
    void path(List<double> pts, {bool close = false, bool fill = false}) {
      final v = Path()..moveTo(pts[0], pts[1]);
      for (int i = 2; i < pts.length; i += 2) {
        v.lineTo(pts[i], pts[i + 1]);
      }
      if (close) v.close();
      if (fill) p.style = PaintingStyle.fill;
      c.drawPath(v, p);
      p.style = PaintingStyle.stroke;
    }

    void box(double x, double y, double w, double h, double r) => c.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
      p,
    );
    void dot(double x, double y, [double r = 1.2]) {
      c.drawCircle(Offset(x, y), r, Paint()..color = color);
    }

    void arc(double x, double y, double r, double start, double len) =>
        c.drawArc(
          Rect.fromCircle(center: Offset(x, y), radius: r),
          start,
          len,
          false,
          p,
        );
    switch (g) {
      case G.remote:
        box(7, 2, 10, 20, 4);
        c.drawCircle(const Offset(12, 9), 2.4, p);
        line(10.5, 16, 13.5, 16);
      case G.apps:
        for (final x in [3.0, 13.5]) {
          for (final y in [3.0, 13.5]) {
            box(x, y, 7.5, 7.5, 1.8);
          }
        }
      case G.tv:
        box(2.5, 4.5, 19, 13, 2.2);
        line(12, 18, 12, 20.5);
        line(8, 21, 16, 21);
      case G.sliders:
        line(3, 7, 8, 7);
        line(13, 7, 21, 7);
        line(3, 17, 13, 17);
        line(18, 17, 21, 17);
        c.drawCircle(const Offset(10.5, 7), 2.5, p);
        c.drawCircle(const Offset(15.5, 17), 2.5, p);
      case G.power:
        arc(12, 13, 8.1, -.92, math.pi * 1.59);
        line(12, 2.5, 12, 11.5);
      case G.wave:
      case G.signal:
        for (var i = 0; i < 4; i++) {
          final h = (i + 1) * 3.4;
          line(5 + i * 4.6, 19, 5 + i * 4.6, 19 - h);
        }
      case G.plus:
        line(4.5, 12, 19.5, 12);
        line(12, 4.5, 12, 19.5);
      case G.minus:
        line(4.5, 12, 19.5, 12);
      case G.volume:
      case G.mute:
        path([3, 9, 7, 9, 12, 5, 12, 19, 7, 15, 3, 15], close: true);
        if (g == G.volume) {
          arc(12, 12, 5, -.83, 1.66);
          arc(12, 12, 9, -.75, 1.5);
        } else {
          line(16, 9, 21, 15);
          line(21, 9, 16, 15);
        }
      case G.channel:
        line(8.5, 3, 6.5, 21);
        line(17.5, 3, 15.5, 21);
        line(4, 9, 20, 9);
        line(3.5, 15.5, 19.5, 15.5);
      case G.up:
        path([6, 15, 12, 9, 18, 15]);
      case G.down:
        path([6, 9, 12, 15, 18, 9]);
      case G.left:
        path([15, 6, 9, 12, 15, 18]);
      case G.right:
        path([9, 6, 15, 12, 9, 18]);
      case G.back:
        path([9, 6, 3, 11.5, 9, 16.5]);
        c.drawPath(
          Path()
            ..moveTo(3, 11.5)
            ..lineTo(13, 11.5)
            ..quadraticBezierTo(20, 11.5, 20, 18),
          p,
        );
      case G.home:
        path([
          3,
          10,
          12,
          3,
          21,
          10,
          20,
          10,
          20,
          20,
          14,
          20,
          14,
          14,
          10,
          14,
          10,
          20,
          4,
          20,
          4,
          10,
        ], close: true);
      case G.gesture:
        box(3, 3.5, 18, 17, 4);
        for (final x in [7.5, 12.0, 16.5]) {
          for (final y in [8.5, 12.0, 15.5]) {
            dot(x, y, .65);
          }
        }
      case G.keypad:
        for (final x in [6.0, 12.0, 18.0]) {
          for (final y in [5.0, 11.0, 17.0]) {
            dot(x, y, 1.45);
          }
        }
        dot(12, 21, 1);
      case G.source:
        path([3, 8, 6, 5, 18, 5, 21, 8, 18, 16, 6, 16], close: true);
        for (var i = 0; i < 5; i++) {
          line(8 + i * 2, 8, 8 + i * 2, 10);
        }
        line(9, 20, 15, 20);
      case G.mic:
        box(9, 2, 6, 13, 3);
        arc(12, 11, 7, 0, math.pi);
        line(12, 18, 12, 21);
        line(9, 21, 15, 21);
      case G.more:
        for (final x in [5.0, 12.0, 19.0]) {
          dot(x, 12, 1.65);
        }
      case G.settings:
      case G.sun:
        c.drawCircle(const Offset(12, 12), 4, p);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          line(
            12 + 7 * math.cos(a),
            12 + 7 * math.sin(a),
            12 + 9 * math.cos(a),
            12 + 9 * math.sin(a),
          );
        }
      case G.check:
        path([4.5, 12, 9, 16.5, 19.5, 6.5]);
      case G.alert:
        path([12, 3, 22, 20, 2, 20], close: true);
        line(12, 9, 12, 13);
        dot(12, 16.5, .9);
      case G.lock:
        box(5, 10, 14, 11, 2);
        arc(12, 9, 4.3, math.pi, math.pi);
        line(7.7, 9, 7.7, 10);
        line(16.3, 9, 16.3, 10);
        dot(12, 15, 1.3);
      case G.keyboard:
        box(2, 5, 20, 14, 2);
        for (final y in [9.0, 12.0]) {
          for (var i = 0; i < 5; i++) {
            dot(5.5 + i * 3.2, y, .72);
          }
        }
        line(8, 15.5, 16, 15.5);
      case G.link:
        arc(8.5, 15.5, 4.5, .72, 3.15);
        arc(15.5, 8.5, 4.5, 3.85, 3.14);
        line(7, 12, 11, 8);
        line(13, 16, 17, 12);
        line(9, 15, 15, 9);
      case G.scan:
        for (var i = 0; i < 4; i++) {
          c.save();
          c.translate(12, 12);
          c.rotate(i * math.pi / 2);
          path([-9, -5, -9, -9, -5, -9]);
          c.restore();
        }
        c.drawCircle(const Offset(12, 12), 2, p);
      case G.star:
        final pts = <double>[];
        for (var i = 0; i < 10; i++) {
          final a = i * math.pi / 5 - math.pi / 2, r = i.isEven ? 9.0 : 4.1;
          pts.addAll([12 + r * math.cos(a), 12 + r * math.sin(a)]);
        }
        path(pts, close: true);
      case G.edit:
        path([4, 16, 16, 4, 20, 8, 8, 20, 3, 21], close: true);
        line(13.5, 6.5, 17.5, 10.5);
      case G.trash:
        line(4, 6, 20, 6);
        line(9, 3, 15, 3);
        path([6, 7, 7, 20, 17, 20, 18, 7]);
        line(10, 10, 10.5, 17);
        line(14, 10, 13.5, 17);
      case G.play:
        path([7, 4, 20, 12, 7, 20], close: true);
      case G.pause:
        line(8, 5, 8, 19);
        line(16, 5, 16, 19);
      case G.stop:
        box(5, 5, 14, 14, 2);
      case G.rewind:
      case G.forward:
        if (g == G.rewind) {
          c.translate(24, 0);
          c.scale(-1, 1);
        }
        path([3, 6, 11, 12, 3, 18], close: true);
        path([12, 6, 20, 12, 12, 18], close: true);
      case G.info:
        c.drawCircle(const Offset(12, 12), 9, p);
        line(12, 11, 12, 17);
        dot(12, 7, 1);
      case G.guide:
        box(3, 4, 18, 16, 2);
        line(8, 4, 8, 20);
        line(8, 10, 21, 10);
        line(14, 10, 14, 20);
      case G.exit:
        path([11, 4, 4, 4, 4, 20, 11, 20]);
        line(9, 12, 21, 12);
        path([16, 7, 21, 12, 16, 17]);
      case G.refresh:
        arc(12, 12, 8, -1.1, 5.1);
        path([13, 3, 18.8, 3.7, 18.2, 9]);
      case G.palette:
        c.drawCircle(const Offset(12, 12), 9, p);
        dot(7.5, 11);
        dot(10.5, 7.5);
        dot(15, 8);
        dot(16, 13);
      case G.spark:
        path([
          12,
          2,
          14.5,
          9.5,
          21,
          12,
          14.5,
          14.5,
          12,
          22,
          9.5,
          14.5,
          3,
          12,
          9.5,
          9.5,
        ], close: true);
      case G.search:
        c.drawCircle(const Offset(10.5, 10.5), 6.5, p);
        line(16, 16, 21, 21);
      case G.close:
        line(6, 6, 18, 18);
        line(18, 6, 6, 18);
      case G.arrow:
        line(4, 12, 20, 12);
        path([14, 6, 20, 12, 14, 18]);
      case G.menu:
        for (final y in [6.0, 12.0, 18.0]) {
          line(4, y, 20, y);
        }
      case G.moon:
        c.drawPath(
          Path()
            ..moveTo(17, 3)
            ..cubicTo(4, 1, 1, 15, 10, 20)
            ..quadraticBezierTo(17, 23, 21, 16)
            ..cubicTo(12, 18, 9, 8, 17, 3)
            ..close(),
          p,
        );
      case G.grip:
        for (final x in [9.0, 15.0]) {
          for (final y in [6.0, 12.0, 18.0]) {
            dot(x, y);
          }
        }
      case G.heart:
        c.drawPath(
          Path()
            ..moveTo(12, 20)
            ..cubicTo(-3, 10, 5, -1, 12, 7)
            ..cubicTo(20, -1, 27, 10, 12, 20)
            ..close(),
          p,
        );
    }
  }

  @override
  bool shouldRepaint(_Glyph old) => old.g != g || old.color != color;
}

class Brand extends StatelessWidget {
  const Brand({
    super.key,
    this.size = 31,
    this.color = const Color(0xff55a8ff),
  });
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Brand(color));
}

class _Brand extends CustomPainter {
  _Brand(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 34, s.height / 34);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.7
      ..strokeCap = StrokeCap.round
      ..color = color;
    c.drawPath(
      Path()
        ..moveTo(8.8, 6.6)
        ..lineTo(6.6, 18.7)
        ..cubicTo(4.6, 31, 24.4, 32.5, 26.6, 19.1)
        ..lineTo(28.5, 8.2),
      p,
    );
    p
      ..strokeWidth = 3.1
      ..color = Color.lerp(color, const Color(0xffffffff), .62)!;
    c.drawPath(
      Path()
        ..moveTo(15.1, 7.7)
        ..lineTo(13.5, 17.5)
        ..cubicTo(12.7, 22.7, 19.5, 23.2, 20.6, 17.6)
        ..lineTo(21.6, 12.3),
      p,
    );
  }

  @override
  bool shouldRepaint(_Brand old) => color != old.color;
}
