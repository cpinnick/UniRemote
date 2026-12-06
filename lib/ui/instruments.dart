import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../app/controller.dart';
import '../engine/types.dart';
import 'style.dart';

class Cycle extends StatefulWidget {
  const Cycle({
    super.key,
    required this.period,
    required this.builder,
    this.play = true,
  });
  final Duration period;
  final bool play;
  final Widget Function(Animation<double>) builder;
  @override
  State<Cycle> createState() => _CycleState();
}

class _CycleState extends State<Cycle> with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: widget.period,
  );
  bool? running;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Cycle old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final next =
        widget.play &&
        Skin.of(context).motion > 0 &&
        TickerMode.valuesOf(context).enabled;
    if (next == running) return;
    running = next;
    if (next) {
      _loop.repeat();
    } else {
      _loop.stop();
      _loop.value = .18;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(_loop);
  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }
}

class Ambient extends StatelessWidget {
  const Ambient({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    final glow = RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(.40, -.95),
            radius: 1.25,
            colors: [
              s.a.withValues(alpha: .105 * s.glow),
              s.a.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
    return ColoredBox(
      color: s.bg,
      child: ClipRect(
        child: Stack(
          children: [
            Positioned(
              top: 0,
              left: -32,
              right: -32,
              height: 220,
              child: Cycle(
                period: const Duration(seconds: 16),
                play: s.glow > .01,
                builder: (a) => AnimatedBuilder(
                  animation: a,
                  child: glow,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(
                      22 * math.sin(a.value * math.pi * 2) * s.motion,
                      0,
                    ),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TvArt extends StatelessWidget {
  const TvArt({super.key, this.awake = true});
  final bool awake;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: 1.65,
        child: LayoutBuilder(
          builder: (ctx, b) {
            final w = b.maxWidth, h = b.maxHeight;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: w * .12,
                  right: w * .12,
                  bottom: h * .035,
                  height: h * .07,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(100),
                      boxShadow: [
                        BoxShadow(
                          color: s.a.withValues(
                            alpha: awake ? 0.15 * s.glow : 0,
                          ),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: w * .42,
                  right: w * .42,
                  bottom: h * .052,
                  height: h * .1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [s.line, s.well, s.line],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: w * .32,
                  right: w * .32,
                  bottom: h * .035,
                  height: 2.5,
                  child: ColoredBox(color: mix(s.sub, s.well, .43)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: h * .13,
                  child: Container(
                    padding: EdgeInsets.all(math.max(2, w * .014)),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4.5),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xffaebac9),
                          Color(0xff475565),
                          Color(0xff141b25),
                          Color(0xff708095),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xff000000).withValues(alpha: .45),
                          blurRadius: 7,
                          offset: const Offset(1, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: awake
                          ? Image.asset(
                              'assets/signal.webp',
                              fit: BoxFit.cover,
                              filterQuality: FilterQuality.medium,
                            )
                          : const ColoredBox(color: Color(0xff08111b)),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class Radar extends StatelessWidget {
  const Radar({
    super.key,
    this.active = true,
    this.tv = false,
    this.contacts = 0,
  });
  final bool active, tv;
  final int contacts;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return SizedBox(
      height: 190,
      child: RepaintBoundary(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Cycle(
                period: const Duration(milliseconds: 3400),
                play: active,
                builder: (a) => CustomPaint(
                  painter: _RadarPaint(a, s.a, s.line, s.glow, contacts),
                ),
              ),
            ),
            if (tv)
              const SizedBox(width: 105, child: TvArt())
            else
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: s.well,
                  border: Border.all(color: s.a.withValues(alpha: .65)),
                ),
                child: Glyph(G.scan, size: 26, color: s.a),
              ),
          ],
        ),
      ),
    );
  }
}

class _RadarPaint extends CustomPainter {
  _RadarPaint(this.t, this.a, this.line, this.glow, this.contacts)
    : super(repaint: t);
  final Animation<double> t;
  final Color a, line;
  final double glow;
  final int contacts;
  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero), r = s.height * .48;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (var i = 0; i < 3; i++) {
      p.color = line;
      c.drawCircle(center, r * (.32 + i * .32), p);
    }
    p.color = line.withValues(alpha: .7);
    c.drawLine(center - Offset(r * 1.4, 0), center + Offset(r * 1.4, 0), p);
    c.drawLine(center - Offset(0, r), center + Offset(0, r), p);
    for (var i = 0; i < 2; i++) {
      final phase = (t.value + i * .5) % 1;
      p.color = a.withValues(alpha: (1 - phase) * (.18 + .37 * glow));
      c.drawCircle(center, r * (.2 + .8 * phase), p);
    }
    c.save();
    c.translate(center.dx, center.dy);
    c.rotate(t.value * 2 * math.pi);
    c.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r),
      -.83,
      .83,
      true,
      Paint()
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: math.pi * 2,
          colors: [
            a.withValues(alpha: 0),
            a.withValues(alpha: 0),
            a.withValues(alpha: .19 * glow),
          ],
          stops: const [0, .86, 1],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    c.drawLine(
      Offset.zero,
      Offset(r, 0),
      Paint()
        ..color = a.withValues(alpha: .57)
        ..strokeWidth = 1,
    );
    c.restore();
    for (var i = 0; i < 64; i++) {
      final a = i * math.pi / 32, u = Offset(math.cos(a), math.sin(a));
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = line;
      c.drawLine(
        center + u * r * .97,
        center + u * r * (i % 8 == 0 ? 1.05 : 1.0),
        p,
      );
    }
    for (var i = 0; i < math.min(contacts, 12); i++) {
      final angle = i * 2.4 - .47,
          o =
              center +
              Offset(math.cos(angle), math.sin(angle)) *
                  r *
                  (.45 + .09 * (i % 4));
      c.drawCircle(o, 3, Paint()..color = a);
      c.drawCircle(o, 6, p..color = a.withValues(alpha: .25));
    }
  }

  @override
  bool shouldRepaint(_RadarPaint old) =>
      a != old.a ||
      line != old.line ||
      glow != old.glow ||
      contacts != old.contacts;
}

class Dial extends StatefulWidget {
  const Dial(this.ctrl, {super.key});
  final RemoteController ctrl;
  @override
  State<Dial> createState() => _DialState();
}

class _DialState extends State<Dial> {
  RemoteKey? lit;
  Timer? timer;
  late final RemoteController controller = widget.ctrl;
  void action(RemoteKey k, [KeyAction way = KeyAction.click]) {
    controller.press(k, way);
    if (!mounted) return;
    timer?.cancel();
    setState(() => lit = k);
    if (way != KeyAction.press)
      timer = Timer(Skin.of(context).time(300), () {
        if (mounted) setState(() => lit = null);
      });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, b) {
          final n = b.maxWidth;
          Widget button(RemoteKey key, Alignment pos) {
            final center = key == RemoteKey.select,
                side = n * (center ? 0.36 : .28);
            return Align(
              alignment: pos,
              child: Press(
                label: key.label,
                onTap: () => action(key),
                onHold: widget.ctrl.canHold
                    ? () => action(key, KeyAction.press)
                    : null,
                onRelease: widget.ctrl.canHold
                    ? () => action(key, KeyAction.release)
                    : null,
                radius: side,
                child: SizedBox(
                  width: side,
                  height: side,
                  child: Center(
                    child: center
                        ? Text(
                            'OK',
                            style: type(
                              n * .116,
                              lit == key ? s.a : s.text,
                              weight: FontWeight.w700,
                              spacing: -.5,
                            ),
                          )
                        : Glyph(
                            keyGlyph(key),
                            size: n * .12,
                            color: lit == key ? s.a : s.sub,
                          ),
                  ),
                ),
              ),
            );
          }

          return RepaintBoundary(
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _DialFace(s, lit))),
                button(RemoteKey.up, const Alignment(0, -.85)),
                button(RemoteKey.down, const Alignment(0, .85)),
                button(RemoteKey.left, const Alignment(-.85, 0)),
                button(RemoteKey.right, const Alignment(.85, 0)),
                button(RemoteKey.select, Alignment.center),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DialFace extends CustomPainter {
  _DialFace(this.s, this.lit);
  final Skin s;
  final RemoteKey? lit;
  @override
  void paint(Canvas c, Size size) {
    final center = size.center(Offset.zero), r = size.shortestSide * .49;
    final ring = Paint()..style = PaintingStyle.stroke;
    final solid = Paint();
    void disc(double radius, List<Color> colors, {bool radial = false}) {
      final rect = Rect.fromCircle(center: center, radius: r * radius);
      solid.shader = radial
          ? RadialGradient(
              center: const Alignment(-.25, -.65),
              radius: 1.1,
              colors: colors,
            ).createShader(rect)
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ).createShader(rect);
      c.drawCircle(center, r * radius, solid);
      solid.shader = null;
    }

    c.drawCircle(
      center + const Offset(0, 4),
      r * .97,
      Paint()
        ..color = const Color(0x70000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    disc(1, [mix(s.line, s.text, .33), s.well, s.line]);
    disc(.985, [s.well, mix(s.well, s.face, .8)]);
    ring
      ..color = s.a.withValues(alpha: .14 * s.glow)
      ..strokeWidth = r * .068;
    c.drawCircle(center, r * .884, ring);
    for (var i = 0; i < 72; i++) {
      final a = (i * 5 - 90) * math.pi / 180;
      final v = Offset(math.cos(a), math.sin(a));
      final major = i % 6 == 0;
      ring
        ..color = (i % 18 == 0 ? s.a : mix(s.line, s.sub, major ? 0.67 : .25))
        ..strokeWidth = major ? 1.5 : .8;
      c.drawLine(
        center + v * r * (major ? 0.91 : .925),
        center + v * r * .961,
        ring,
      );
    }
    disc(.89, [mix(s.face, s.text, .23), s.well, mix(s.face, s.text, .1)]);
    disc(.868, [
      mix(s.face, s.text, s.light ? 0.08 : .11),
      s.face,
      s.well,
    ], radial: true);
    for (var i = 0; i < 4; i++) {
      final ang = (i * 90 + 45) * math.pi / 180;
      final v = Offset(math.cos(ang), math.sin(ang));
      c.drawLine(
        center + v * r * .46,
        center + v * r * .852,
        Paint()..color = s.line.withValues(alpha: .8),
      );
    }
    const angles = {
      RemoteKey.up: -90,
      RemoteKey.right: 0,
      RemoteKey.down: 90,
      RemoteKey.left: 180,
    };
    if (angles.containsKey(lit)) {
      final a = angles[lit]! * math.pi / 180;
      ring
        ..color = s.a.withValues(alpha: .5)
        ..strokeWidth = 2;
      c.drawArc(
        Rect.fromCircle(center: center, radius: r * .88),
        a - .50,
        1,
        false,
        ring,
      );
    }
    disc(.456, [s.well, s.line]);
    ring
      ..strokeWidth = 1.3
      ..color = s.a.withValues(alpha: .46 + .35 * s.glow);
    c.drawCircle(center, r * .413, ring);
    disc(.395, [
      mix(s.face, s.a, lit == RemoteKey.select ? 0.38 : .16),
      s.face,
      s.well,
    ], radial: true);
    ring
      ..color = s.a
      ..strokeWidth = 1.8;
    c.drawArc(
      Rect.fromCircle(center: center, radius: r * .887),
      -1.91,
      .68,
      false,
      ring,
    );
    ring.color = s.a.withValues(alpha: .45);
    c.drawArc(
      Rect.fromCircle(center: center, radius: r * .887),
      1.36,
      .42,
      false,
      ring,
    );
  }

  @override
  bool shouldRepaint(_DialFace old) =>
      s.a != old.s.a ||
      s.tone != old.s.tone ||
      s.glow != old.s.glow ||
      lit != old.lit;
}

class Rocker extends StatelessWidget {
  const Rocker(this.ctrl, {super.key, required this.volume});
  final RemoteController ctrl;
  final bool volume;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    Widget key(RemoteKey k, G g) => Expanded(
      child: Press(
        label: k.label,
        onTap: () => ctrl.press(k),
        onHold: ctrl.canHold ? () => ctrl.press(k, KeyAction.press) : null,
        onRelease: ctrl.canHold ? () => ctrl.press(k, KeyAction.release) : null,
        child: SizedBox.expand(
          child: Center(child: Glyph(g, size: 21, color: s.text)),
        ),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 51,
          height: 135,
          child: Glass(
            radius: 25,
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
            child: Column(
              children: [
                key(
                  volume ? RemoteKey.volumeUp : RemoteKey.channelUp,
                  volume ? G.plus : G.up,
                ),
                Glyph(volume ? G.volume : G.channel, size: 17, color: s.a),
                key(
                  volume ? RemoteKey.volumeDown : RemoteKey.channelDown,
                  volume ? G.minus : G.down,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: AnimatedSwitcher(
            duration: s.time(160),
            child: caps(
              volume && ctrl.directVolume
                  ? 'BAR  ' +
                        (ctrl.audioValues['volume']?.value.toString() ?? '—')
                  : volume && ctrl.activeRoom?.route.name == 'cec'
                  ? 'TV · CEC'
                  : volume
                  ? ((ctrl.demo ? ctrl.demoMuted : ctrl.readings.mute) == true
                        ? 'MUTED'
                        : (ctrl.demo || ctrl.readings.volume != null)
                        ? 'VOL  ' +
                              (ctrl.demo ? ctrl.volume : ctrl.readings.volume!)
                                  .toString()
                        : 'VOL')
                  : 'CH',
              s.sub,
              size: 10,
            ),
          ),
        ),
        if (volume)
          SizedBox(
            height: 9,
            child: Center(
              child: AnimatedContainer(
                duration: s.time(220),
                width: ctrl.directVolume || ctrl.activeRoom?.route.name == 'cec'
                    ? 12
                    : ctrl.demo
                    ? 7 + ctrl.volume * .29
                    : ctrl.readings.volume != null
                    ? 7 + ctrl.readings.volume! * .29
                    : ctrl.last.startsWith('Volume')
                    ? 24
                    : 8,
                height: 2,
                decoration: BoxDecoration(
                  color: s.a.withValues(alpha: .85),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          )
        else
          const SizedBox(height: 9),
      ],
    );
  }
}

class TouchSurface extends StatefulWidget {
  const TouchSurface(this.ctrl, {super.key});
  final RemoteController ctrl;
  @override
  State<TouchSurface> createState() => _TouchSurfaceState();
}

class _TouchSurfaceState extends State<TouchSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  Offset? at;
  final trail = <Offset>[];
  bool tracking = false;
  Offset sum = Offset.zero;
  void ripple(Offset p) {
    setState(() => at = p);
    if (Skin.of(context).motion > 0) {
      wave.forward(from: 0);
    } else {
      wave.value = 1;
    }
  }

  @override
  void dispose() {
    wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return Semantics(
      label: 'Touchpad. Swipe to navigate or tap to select.',
      button: true,
      onTap: () => widget.ctrl.press(RemoteKey.select),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) {
          sum = Offset.zero;
          tracking = true;
          trail
            ..clear()
            ..add(d.localPosition);
          ripple(d.localPosition);
        },
        onPanUpdate: (d) {
          sum += d.delta;
          setState(() {
            at = d.localPosition;
            if (s.motion > 0) {
              trail.add(d.localPosition);
              if (trail.length > 20) trail.removeAt(0);
            }
          });
        },
        onPanEnd: (_) {
          setState(() => tracking = false);
          if (at != null) ripple(at!);
          if (sum.distance < 38 - 28 * widget.ctrl.sensitivity) return;
          widget.ctrl.press(
            sum.dx.abs() > sum.dy.abs()
                ? (sum.dx > 0 ? RemoteKey.right : RemoteKey.left)
                : (sum.dy > 0 ? RemoteKey.down : RemoteKey.up),
          );
        },
        onPanCancel: () {
          setState(() {
            tracking = false;
            trail.clear();
          });
        },
        onTapUp: (d) {
          sum = Offset.zero;
          trail.clear();
          ripple(d.localPosition);
          widget.ctrl.press(RemoteKey.select);
        },
        child: Glass(
          padding: EdgeInsets.zero,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 196,
              width: double.infinity,
              child: CustomPaint(
                painter: _TouchPaint(
                  s.a,
                  s.line,
                  wave,
                  at,
                  List.of(trail),
                  tracking,
                  sum,
                ),
                child: Center(
                  child: Glyph(
                    G.gesture,
                    size: 37,
                    color: s.a.withValues(alpha: .7),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TouchPaint extends CustomPainter {
  _TouchPaint(
    this.a,
    this.line,
    this.t,
    this.at,
    this.trail,
    this.tracking,
    this.delta,
  ) : super(repaint: t);
  final Color a, line;
  final Animation<double> t;
  final Offset? at;
  final List<Offset> trail;
  final bool tracking;
  final Offset delta;
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = line;
    for (double x = 10; x < s.width; x += 13) {
      for (double y = 10; y < s.height; y += 13) {
        c.drawCircle(Offset(x, y), .8, p);
      }
    }
    final mid = s.center(Offset.zero);
    p
      ..strokeWidth = .6
      ..color = a.withValues(alpha: .10);
    for (int i = -4; i <= 4; i++) {
      c.drawLine(
        Offset(mid.dx + i * 19, 0),
        Offset(mid.dx + i * 66, s.height),
        p,
      );
    }
    for (final y in [.13, .27, .45, .66, .91]) {
      c.drawLine(Offset(0, s.height * y), Offset(s.width, s.height * y), p);
    }
    for (final x in [14.0, s.width - 14]) {
      for (final y in [14.0, s.height - 14]) {
        final o = Offset(x, y);
        p
          ..color = a.withValues(alpha: .6)
          ..strokeWidth = 1.2;
        c.drawLine(o, o + Offset(x < mid.dx ? 11 : -11, 0), p);
        c.drawLine(o, o + Offset(0, y < mid.dy ? 7 : -7), p);
      }
    }
    if (at != null && (tracking || t.value < 1)) {
      final alpha = tracking ? 1.0 : 1 - t.value;
      for (var i = 1; i < trail.length; i++) {
        final k = i / trail.length;
        p
          ..color = a.withValues(alpha: k * .65 * alpha)
          ..strokeWidth = 1 + k * 2
          ..strokeCap = StrokeCap.round;
        c.drawLine(trail[i - 1], trail[i], p);
      }
      c.drawCircle(
        at!,
        20,
        p
          ..style = PaintingStyle.fill
          ..shader = RadialGradient(
            colors: [
              a.withValues(alpha: .6 * alpha),
              a.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: at!, radius: 20)),
      );
      p.shader = null;
      c.drawCircle(at!, 3, p..color = a.withValues(alpha: alpha));
      p.style = PaintingStyle.stroke;
      if (delta.distance > 15) {
        final d = delta / delta.distance;
        final n = Offset(-d.dy, d.dx);
        final tip = at! + d * 16;
        c.drawLine(
          tip,
          tip - d * 5 + n * 4,
          p
            ..color = a.withValues(alpha: alpha)
            ..strokeWidth = 1.3,
        );
        c.drawLine(tip, tip - d * 5 - n * 4, p);
      }
    }
    if (at != null && t.value < 1) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = a.withValues(alpha: (1 - t.value) * .7);
      c.drawCircle(at!, 6 + 55 * t.value, p);
    }
  }

  @override
  bool shouldRepaint(_TouchPaint old) =>
      at != old.at ||
      a != old.a ||
      line != old.line ||
      tracking != old.tracking ||
      delta != old.delta;
}
