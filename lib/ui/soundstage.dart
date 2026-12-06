import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'style.dart';

String? speakerLayout(String model) {
  final normalized = model.toUpperCase();
  final declared = RegExp(r'\b(\d+\.\d+(?:\.\d+)?)\b').firstMatch(normalized);
  if (declared != null) return declared.group(1);
  const layouts = {
    'P514A-H6': '5.1.4',
    'SB46514-F6': '5.1.4',
    'SB36512-F6': '5.1.2',
    'M512A-H6': '5.1.2',
    'V51-H6': '5.1',
    'SB3651-E6': '5.1',
    'SB3831-D0': '3.1',
    'V21D-J8': '2.1',
  };
  return layouts[normalized];
}

class Soundstage extends StatefulWidget {
  const Soundstage({
    super.key,
    required this.layout,
    required this.focus,
    required this.online,
    required this.revision,
  });
  final String? layout;
  final String focus;
  final bool online;
  final int revision;
  @override
  State<Soundstage> createState() => _StageState();
}

class _StageState extends State<Soundstage> with TickerProviderStateMixin {
  late final loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  void sync() {
    final s = Skin.of(context);
    if (s.motion > 0 && widget.online) {
      if (!loop.isAnimating) loop.repeat();
    } else {
      loop.stop();
      pulse.stop();
    }
  }

  @override
  void didUpdateWidget(Soundstage old) {
    super.didUpdateWidget(old);
    sync();
    if (old.revision != widget.revision && Skin.of(context).motion > 0)
      pulse.forward(from: 0);
  }

  @override
  void dispose() {
    loop.dispose();
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return Semantics(
      label:
          'Speaker layout ' +
          (widget.layout ?? 'unreported') +
          '. Decorative connection animation.',
      child: RepaintBoundary(
        child: SizedBox(
          height: 180,
          width: double.infinity,
          child: CustomPaint(
            painter: _StagePainter(
              s.a,
              widget.layout,
              widget.focus,
              widget.online,
              s.motion * s.glow,
              loop,
              pulse,
            ),
          ),
        ),
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter(
    this.accent,
    this.layout,
    this.focus,
    this.online,
    this.motion,
    this.loop,
    this.pulse,
  ) : super(repaint: Listenable.merge([loop, pulse]));
  final Color accent;
  final String? layout;
  final String focus;
  final bool online;
  final double motion;
  final Animation<double> loop, pulse;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 360, size.height / 180);
    const black = Color(0xff060d18),
        steel = Color(0xff344153),
        edge = Color(0xff8896aa);
    final ink = online ? accent : edge;
    final brush = Paint()..isAntiAlias = true;
    void line(Offset a, Offset b, Color color, [double w = 1]) => c.drawLine(
      a,
      b,
      Paint()
        ..color = color
        ..strokeWidth = w,
    );
    void poly(List<Offset> points, Color col) {
      c.drawPath(Path()..addPolygon(points, true), brush..color = col);
    }

    final channels = (layout ?? '')
        .split('.')
        .map((s) => int.tryParse(s) ?? 0)
        .toList();
    final sub = channels.length > 1 && channels[1] > 0,
        rear = channels.first >= 5,
        heights = channels.length > 2 ? channels[2] : 0;
    final center = const Offset(180, 105);
    c.drawRect(
      const Rect.fromLTWH(0, 0, 360, 180),
      Paint()
        ..shader = RadialGradient(
          colors: [Color.lerp(black, ink, .21)!, black],
          radius: .75,
        ).createShader(const Rect.fromLTWH(0, 0, 360, 180)),
    );
    for (var i = -6; i <= 6; i++) {
      line(
        Offset(180 + i * 13, 44),
        Offset(180 + i * 64, 180),
        ink.withValues(alpha: .13),
      );
    }
    for (final y in [53.0, 65.0, 83.0, 109.0, 146.0, 179.0]) {
      line(Offset(0, y), Offset(360, y), ink.withValues(alpha: .13));
    }
    void ripple(Offset at, double span, double phase) {
      for (var i = 0; i < 2; i++) {
        final t = (loop.value * motion + i * .5 + phase) % 1;
        c.drawOval(
          Rect.fromCenter(
            center: at,
            width: span * (.45 + t),
            height: span * (.12 + t * .18),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = ink.withValues(alpha: online ? (.3 * (1 - t)) : .07),
        );
      }
    }

    void enclosure(
      double x,
      double y,
      double w,
      double h,
      double depth, {
      required bool active,
      bool grille = true,
    }) {
      final face = Rect.fromLTWH(x, y, w, h), d = Offset(depth, -depth * .72);
      poly([
        face.topLeft,
        face.topLeft + d,
        face.topRight + d,
        face.topRight,
      ], steel);
      poly([
        face.topRight,
        face.topRight + d,
        face.bottomRight + d,
        face.bottomRight,
      ], const Color(0xff192330));
      c.drawRRect(
        RRect.fromRectAndRadius(face, const Radius.circular(2)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff445366), Color(0xff0b1420), Color(0xff1b2939)],
          ).createShader(face),
      );
      line(
        face.topLeft,
        face.topRight,
        active ? ink : edge.withValues(alpha: .7),
      );
      if (grille) {
        for (double v = x + 3; v < x + w - 2; v += 4) {
          line(
            Offset(v, y + 3),
            Offset(v, y + h - 3),
            black.withValues(alpha: .7),
            1.3,
          );
        }
      }
      line(
        face.bottomLeft + const Offset(3, -1),
        face.bottomRight + const Offset(-3, -1),
        ink.withValues(alpha: active ? .95 : .45),
        active ? 2 : 1,
      );
    }

    final flash = 1 - pulse.value;
    bool lit(String query) =>
        online && focus.toLowerCase().contains(query) && flash > .05;
    if (rear) {
      for (final x in [64.0, 271.0]) {
        line(center, Offset(x + 8, 143), ink.withValues(alpha: .36));
        ripple(Offset(x + 8, 150), 48, .2);
        enclosure(x, 124, 17, 24, 6, active: lit('rear') || lit('surround'));
      }
    }
    if (sub) {
      ripple(const Offset(305, 85), 58, .36);
      enclosure(284, 43, 31, 39, 8, active: lit('sub'), grille: false);
      final at = const Offset(299, 63);
      for (final r in [11.0, 8.0, 4.0]) {
        c.drawCircle(at, r, Paint()..color = (r == 8 ? steel : black));
      }
      c.drawCircle(
        at,
        11,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = ink.withValues(alpha: lit('sub') ? .95 : .35),
      );
    }
    if (heights > 0) {
      for (var i = 0; i < heights.clamp(0, 8); i++) {
        final x = 82 + 168 * (i / (heights > 1 ? heights - 1 : 1));
        final apex = Offset(x, 17 + 5 * math.sin(i.toDouble()));
        line(
          Offset(x, 66),
          apex,
          ink.withValues(alpha: lit('height') ? .9 : .3),
        );
        c.drawCircle(apex, 2.5, brush..color = ink);
      }
    }
    ripple(const Offset(178, 83), 180, 0);
    enclosure(67, 63, 204, 17, 8, active: online);
    for (var i = 0; i < 5; i++) {
      c.drawCircle(
        Offset(163 + i * 4, 72),
        1.0,
        brush
          ..color = ink.withValues(
            alpha:
                .35 +
                .6 * (1 + math.sin(i + loop.value * math.pi * 2)) * .5 * motion,
          ),
      );
    }
    // Decorative sound field. It follows the selected motion intensity only.
    for (var i = 0; i < 17; i++) {
      final x = 154 + i * 3.0, envelope = math.sin(math.pi * i / 16);
      final height =
          2 +
          envelope *
              (4 + math.sin(loop.value * math.pi * 2 + i * .72) * 3 * motion);
      line(
        Offset(x, 151 - height),
        Offset(x, 151 + height),
        ink.withValues(alpha: .26 + envelope * .36),
        1.6,
      );
    }
    if (online && pulse.isAnimating) {
      final ring = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = ink.withValues(alpha: flash * .7);
      c.drawOval(
        Rect.fromCenter(
          center: const Offset(173, 78),
          width: 120 + 80 * pulse.value,
          height: 12 + 20 * pulse.value,
        ),
        ring,
      );
    }
    // Listener reference, drawn below the linked array.
    c.drawOval(
      Rect.fromCenter(center: center, width: 17, height: 6),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = ink.withValues(alpha: .66),
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.accent != accent ||
      old.focus != focus ||
      old.layout != layout ||
      old.motion != motion ||
      old.online != online;
}
