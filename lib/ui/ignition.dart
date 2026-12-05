import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../app/controller.dart';
import '../branding.dart';
import 'style.dart';

double _phase(double t, double start, double end) =>
    Curves.easeInOut.transform(((t - start) / (end - start)).clamp(0.0, 1.0));
const _ice = Color(0xffaeeeff),
    _blue = Color(0xff42b9ff),
    _ink = Color(0xff051526);

/// One finite timeline drives the optical layers. No timers survive its route.
class Ignition extends StatefulWidget {
  const Ignition({super.key, required this.controller, required this.onDone});
  final RemoteController controller;
  final VoidCallback onDone;
  @override
  State<Ignition> createState() => _IgnitionState();
}

class _IgnitionState extends State<Ignition>
    with SingleTickerProviderStateMixin {
  late final AnimationController film = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  bool? minimal;
  bool finished = false;
  void _end() {
    if (finished || !widget.controller.hydrated) return;
    finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void initState() {
    super.initState();
    film.addStatusListener((s) {
      if (s == AnimationStatus.completed) _end();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = Skin.of(context).motion == 0;
    if (minimal != reduced) {
      minimal = reduced;
      film.duration = Duration(milliseconds: reduced ? 260 : 3060);
      film.forward(from: 0);
    }
  }

  void skip() {
    film.value = 1;
    _end();
  }

  @override
  void dispose() {
    film.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    if (film.isCompleted && ctrl.hydrated) _end();
    final low = minimal == true;
    final detail = Skin.of(context).motion;
    return Semantics(
      label: 'KrisKontroller startup',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: skip,
        child: LayoutBuilder(
          builder: (context, b) {
            final size = Size(b.maxWidth, b.maxHeight);
            final r = math.min(
              math.min(size.width * .335, size.height * .205),
              157.0,
            );
            final cy = size.height * .425;
            return AnimatedBuilder(
              animation: film,
              builder: (context, _) {
                final t = low ? 0.84 : film.value;
                final logo = _phase(t, .31, .56),
                    title = _phase(t, .48, .68),
                    credit = _phase(t, .57, .75);
                final progress = ctrl.hydrated
                    ? film.value
                    : math.min(.82, film.value);
                final status = !ctrl.hydrated
                    ? (t < .15
                          ? 'INITIALIZING SYSTEM'
                          : 'LOADING DEVICE PROFILES')
                    : ctrl.session == Session.recovering ||
                          ctrl.session == Session.approving
                    ? 'RESTORING CONNECTION'
                    : 'REMOTE SYSTEM READY';
                return Opacity(
                  opacity: low || !ctrl.hydrated ? 1 : 1 - _phase(t, .945, 1),
                  child: ColoredBox(
                    color: const Color(0xff000000),
                    child: Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _Optics(t, detail, r, cy),
                            ),
                          ),
                        ),
                        Positioned(
                          top: cy - r * .65,
                          child: Opacity(
                            opacity: logo,
                            child: Transform.scale(
                              scale: .86 + .14 * logo,
                              child: Brand(
                                size: r * 1.30,
                                sweep: low ? null : _phase(t, .42, .77),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: cy + r * 1.18,
                          left: 22,
                          right: 22,
                          child: Opacity(
                            opacity: title,
                            child: Transform.translate(
                              offset: Offset(0, (1 - title) * 12),
                              child: Column(
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: ShaderMask(
                                      blendMode: BlendMode.srcIn,
                                      shaderCallback: (rect) =>
                                          const LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Color(0xffffffff),
                                              Color(0xffd7eeff),
                                              Color(0xff9caecb),
                                            ],
                                          ).createShader(rect),
                                      child: Text(
                                        appDisplayName,
                                        style: type(
                                          math.min(48, size.width * .118),
                                          const Color(0xffffffff),
                                          weight: FontWeight.w700,
                                          spacing: -2.8,
                                          height: 1.09,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Opacity(
                                    opacity: credit,
                                    child: Text(
                                      'by Kris',
                                      style: type(
                                        15,
                                        _ice,
                                        weight: FontWeight.w500,
                                        spacing: 2.6,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: math.max(
                            35,
                            MediaQuery.paddingOf(context).bottom + 16,
                          ),
                          child: Opacity(
                            opacity: _phase(t, .06, .25),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: math.min(210, size.width * .56),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          status,
                                          style: const TextStyle(
                                            fontFamily: 'Barlow Condensed',
                                            letterSpacing: 2,
                                            fontSize: 11,
                                            color: _ice,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        (progress * 100)
                                                .floor()
                                                .toString()
                                                .padLeft(2, '0') +
                                            '%',
                                        style: type(10, _ice, spacing: 1),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Container(
                                  width: math.min(210, size.width * .56),
                                  height: 2,
                                  color: _ink,
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: progress,
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Color(0xff1455b4),
                                            _blue,
                                            _ice,
                                          ],
                                        ),
                                      ),
                                      child: SizedBox.expand(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 15),
                                Semantics(
                                  button: true,
                                  label: 'Skip startup',
                                  child: Text(
                                    'Tap to skip',
                                    style: type(11, const Color(0xff8099b3)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _Optics extends CustomPainter {
  const _Optics(this.t, this.detail, this.r, this.cy);
  final double t, detail, r, cy;
  static const tau = math.pi * 2;
  @override
  void paint(Canvas c, Size size) {
    if (t == 0) return;
    final center = Offset(size.width * .5, cy);
    final activation = _phase(t, .005, .25),
        field = _phase(t, .14, .47),
        core = _phase(t, .32, .56);
    final radius = r * (.79 + .21 * field);
    final p = Paint()..isAntiAlias = true;
    void line(Offset a, Offset b, Color color, double width) {
      p
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color;
      c.drawLine(a, b, p);
    }

    void haze(Offset o, double w, double h, Color color, double strength) {
      final rect = Rect.fromCenter(center: o, width: w, height: h);
      p
        ..style = PaintingStyle.fill
        ..color = const Color(0xffffffff)
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: strength),
            color.withValues(alpha: 0),
          ],
        ).createShader(rect);
      c.drawOval(rect, p);
      p.shader = null;
    }

    haze(center, r * 3.55, r * 3.55, const Color(0xff0b5394), .68 * field);
    haze(
      center + Offset(r * .35, -r * .35),
      r * 2.6,
      r * 1.7,
      const Color(0xff086398),
      .29 * field,
    );
    // Etched traces feed the optical assembly. Parallel fine traces grow
    // from the rim inward and carry individual packets of light.
    for (var side = -1; side <= 1; side += 2) {
      for (var i = 0; i < (detail < .48 ? 5 : 10); i++) {
        final y = cy + (i - 4.6) * r * .255;
        final edge = Offset(
          side < 0 ? 0 : size.width,
          y + (i.isEven ? -1 : 1) * r * .23,
        );
        final mid = Offset(
          center.dx + side * (r * 1.19 + i % 3 * r * .085),
          edge.dy,
        );
        final knee = Offset(mid.dx - side * r * .19, y);
        final end = Offset(center.dx + side * r * (.78 + .09 * (i % 3)), y);
        final pts = [edge, mid, knee, end];
        for (var j = 0; j < 3; j++) {
          line(
            pts[j],
            pts[j + 1],
            _blue.withValues(alpha: (.09 + .035 * (i % 3)) * activation),
            .7,
          );
        }
        final travel = ((t * 1.95 + i * .137) % 1) * 3, seg = travel.floor();
        final point = Offset.lerp(pts[seg], pts[seg + 1], travel - seg)!;
        c.drawCircle(
          point,
          1.25,
          p
            ..style = PaintingStyle.fill
            ..color = _ice.withValues(alpha: activation * .85),
        );
      }
    }
    final count = detail > .65 ? 52 : 24;
    for (var i = 0; i < count; i++) {
      final theta = i * 2.399963 + i % 3 * .08;
      final d = (i * 37 % 101) / 101;
      final dist = r * (.82 + d * 2.15) * (1 - .24 * field);
      final angle = theta + .12 * t * (i % 3 - 1);
      final o =
          center +
          Offset(math.cos(angle) * dist, math.sin(angle) * dist * 1.19);
      final a = activation * (.19 + .53 * (.5 + .5 * math.sin(i * 11 + t * 6)));
      c.drawCircle(
        o,
        i % 7 == 0 ? 1.35 : .72,
        p
          ..color = _ice.withValues(alpha: a)
          ..style = PaintingStyle.fill,
      );
      if (i % 6 == 0)
        line(
          o,
          o + Offset(math.cos(angle), math.sin(angle)) * r * .13 * (1 - field),
          _blue.withValues(alpha: a * .7),
          .9,
        );
    }
    if (field <= 0) return;
    final face = Rect.fromCircle(center: center, radius: radius * .86);
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff)
      ..shader = RadialGradient(
        center: const Alignment(-.28, -.43),
        radius: .91,
        colors: [
          Color.fromRGBO(28, 62, 87, field),
          Color.fromRGBO(5, 16, 31, field),
          Color.fromRGBO(2, 9, 15, field),
          Color.fromRGBO(21, 54, 78, field),
        ],
        stops: const [0, .53, .85, 1],
      ).createShader(face);
    c.drawCircle(center, radius * .86, p);
    p.shader = null;
    void arc(double rr, double start, double span, Color color, double weight) {
      p
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = weight;
      c.drawArc(
        Rect.fromCircle(center: center, radius: radius * rr),
        start,
        span,
        false,
        p,
      );
    }

    for (final rr in [.83, .86, .91, .955, 1.04]) {
      arc(
        rr,
        0,
        tau,
        _blue.withValues(alpha: (rr == .86 ? 0.56 : .20) * field),
        rr == .91 ? 2.4 : .75,
      );
    }
    for (var i = 0; i < 6; i++) {
      final a = t * (i.isEven ? 0.63 : -.32) + i * tau / 6;
      arc(.992, a, .80, _blue.withValues(alpha: .69 * field), 2.1);
      arc(.992, a + .045, .20, _ice.withValues(alpha: .95 * field), 2.5);
      arc(.905, -a, .35, _ice.withValues(alpha: .37 * field), 1.2);
    }
    for (var i = 0; i < 84; i++) {
      final a = i * tau / 84 + t * .1, u = Offset(math.cos(a), math.sin(a));
      line(
        center + u * radius * 1.055,
        center + u * radius * (i % 7 == 0 ? 1.115 : 1.078),
        (i % 7 == 0 ? _ice : _blue).withValues(
          alpha: field * (i % 7 == 0 ? 0.8 : .37),
        ),
        i % 7 == 0 ? 1.15 : .65,
      );
    }
    final pulse = math
        .pow(math.sin(_phase(t, .35, .61) * math.pi), 3)
        .toDouble();
    if (pulse > .01) {
      final y = cy - r * .65 + 1.3 * r * _phase(t, .35, .61);
      haze(Offset(center.dx, y), r * 3.3, 7 + r * .07, _blue, pulse * .82);
      haze(Offset(center.dx, y), r * 2.35, 2.5, _ice, pulse);
      arc(
        1.02 + .38 * _phase(t, .35, .61),
        0,
        tau,
        _ice.withValues(alpha: pulse * .34),
        1.2,
      );
    }
    // Fine optical glints separate the polished bezel from the glass.
    final a = -.91 + t * .22,
        star = center + Offset(math.cos(a), math.sin(a)) * radius * .99;
    haze(star, r * .57, r * .065, _ice, core * .9);
    haze(star, r * .06, r * .23, _blue, core * .8);
    final bottom = size.height * .83;
    for (var i = 0; i < 21; i++) {
      final x = center.dx + (i - 10) * 5, h = i % 5 == 0 ? 5.0 : 2.0;
      line(
        Offset(x, bottom),
        Offset(x, bottom + h),
        _ice.withValues(alpha: field * .18),
        .65,
      );
    }
  }

  @override
  bool shouldRepaint(_Optics old) =>
      old.t != t || old.detail != detail || old.r != r || old.cy != cy;
}
