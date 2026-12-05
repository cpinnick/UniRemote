import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';

import '../app/controller.dart';
import '../engine/types.dart';
import 'style.dart';
import 'instruments.dart';

class PinConsole extends StatefulWidget {
  const PinConsole(this.c, this.peer, this.open, {super.key});
  final RemoteController c;
  final PairCandidate peer;
  final VoidCallback open;
  @override
  State<PinConsole> createState() => _PinConsoleState();
}

class _PinConsoleState extends State<PinConsole> {
  bool requested = false, busy = false, success = false;
  String digits = '', error = '';
  int failure = 0, epoch = 0;
  late int resume = widget.c.resumeSequence;
  Timer? transfer;
  @override
  void didUpdateWidget(PinConsole old) {
    super.didUpdateWidget(old);
    if (resume != widget.c.resumeSequence) {
      resume = widget.c.resumeSequence;
      epoch++;
      requested = false;
      busy = false;
      digits = '';
      error = '';
      success = false;
    }
  }

  @override
  void dispose() {
    transfer?.cancel();
    super.dispose();
  }

  Future<void> request() async {
    if (busy) return;
    final attempt = ++epoch;
    setState(() {
      busy = true;
      digits = '';
      error = '';
      requested = false;
    });
    try {
      await widget.c.beginPin(widget.peer);
      if (mounted && epoch == attempt) setState(() => requested = true);
    } catch (e) {
      if (mounted && epoch == attempt) setState(() => error = e.toString());
    } finally {
      if (mounted && epoch == attempt) setState(() => busy = false);
    }
  }

  Future<void> enter(String n) async {
    if (busy || !requested || digits.length >= 4) return;
    widget.c.feedback();
    setState(() {
      digits += n;
      error = '';
    });
    if (digits.length != 4) return;
    final attempt = ++epoch;
    setState(() => busy = true);
    try {
      final yes = await widget.c.submitPin(widget.peer, digits);
      if (!mounted || epoch != attempt) return;
      if (!yes)
        throw TvFailure(
          widget.c.notice.isEmpty
              ? 'Pairing was interrupted.'
              : widget.c.notice,
        );
      setState(() => success = true);
      transfer = Timer(const Duration(milliseconds: 1150), () {
        if (mounted && success) widget.open();
      });
    } catch (e) {
      if (mounted && epoch == attempt)
        setState(() {
          error = e.toString();
          digits = '';
          failure++;
        });
    } finally {
      if (mounted && epoch == attempt) setState(() => busy = false);
    }
  }

  Future<void> cancel() async {
    ++epoch;
    setState(() {
      busy = false;
      requested = false;
      digits = '';
      error = '';
    });
    await widget.c.cancelPin();
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    String caption = success
        ? (widget.c.demo ? 'DEMO LINK ESTABLISHED' : 'TELEVISION APPROVED')
        : busy
        ? 'CONTACTING TELEVISION'
        : requested
        ? 'AWAITING FOUR DIGITS'
        : 'DEVICE AUTHORIZATION';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Glass(
          frosted: true,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          child: Column(
            children: [
              Row(
                children: [
                  caps('VIZIO  /  SMARTCAST', s.a),
                  const Spacer(),
                  Glyph(success ? G.check : G.lock, size: 15, color: s.a),
                ],
              ),
              SizedBox(
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: Cycle(
                        play: !success,
                        period: const Duration(milliseconds: 2600),
                        builder: (t) =>
                            CustomPaint(painter: _LinkField(s.a, t)),
                      ),
                    ),
                    SizedBox(width: 140, child: TvArt(awake: true)),
                    if (success)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: s.well,
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Glyph(G.check, size: 31, color: s.a),
                        ),
                      ),
                  ],
                ),
              ),
              caps(caption, s.a, size: 10),
              const SizedBox(height: 7),
              Text(
                widget.peer.tv.name,
                style: type(22, s.text, weight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        if (success)
          ActionBar('Open remote', G.remote, widget.open, primary: true)
        else if (!requested) ...[
          if (widget.peer.pin case final String pin) ...[
            Text('TV certificate · SHA-256', style: type(12, s.sub)),
            const SizedBox(height: 4),
            Text(pin, style: type(12, s.sub)),
            const SizedBox(height: 8),
          ],
          Text(
            widget.c.demo ? 'This demo television uses PIN 2468.' : 'Check the television, trust its certificate and request a PIN on its screen.',
            style: type(14, s.sub, height: 1.4),
          ),
          const SizedBox(height: 12),
          ActionBar(
            widget.c.demo ? 'Request demo PIN' : 'Trust TV and request PIN',
            G.lock,
            busy ? null : request,
            primary: true,
          ),
        ] else ...[
          Text(
            widget.c.demo
                ? 'Enter the demo PIN 2468.'
                : 'Enter the four digits shown on the television.',
            textAlign: TextAlign.center,
            style: type(14, s.sub),
          ),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            key: ValueKey(failure),
            tween: Tween(begin: failure > 0 ? 1 : 0, end: 0),
            duration: s.time(350),
            builder: (_, v, child) => Transform.translate(
              offset: Offset(math.sin(v * math.pi * 4) * v * 8, 0),
              child: child,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 4; i++)
                  AnimatedContainer(
                    duration: s.time(145),
                    width: 42,
                    height: 47,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.well,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: i <= digits.length ? s.a : s.line,
                      ),
                      boxShadow: [
                        if (i == digits.length)
                          BoxShadow(
                            color: s.a.withValues(alpha: .16),
                            blurRadius: 9,
                          ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: s.time(125),
                      child: Text(
                        i < digits.length ? '•' : '–',
                        key: ValueKey(i < digits.length),
                        style: type(24, i < digits.length ? s.text : s.sub),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final row in ['123', '456', '789', 'x0<'])
            Row(
              children: [
                for (final n in row.split(''))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: n == 'x'
                          ? const SizedBox()
                          : Press(
                              label: n == '<' ? 'Delete PIN digit' : 'PIN ' + n,
                              onTap: busy
                                  ? null
                                  : n == '<'
                                  ? () {
                                      if (digits.isNotEmpty)
                                        setState(
                                          () => digits = digits.substring(
                                            0,
                                            digits.length - 1,
                                          ),
                                        );
                                    }
                                  : () => enter(n),
                              child: Glass(
                                radius: 11,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 9,
                                ),
                                child: Center(
                                  child: Text(
                                    n == '<' ? '⌫' : n,
                                    style: type(
                                      20,
                                      s.text,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ActionBar('New PIN', G.refresh, busy ? null : request),
              ),
              const SizedBox(width: 8),
              Expanded(child: ActionBar('Cancel', G.close, cancel)),
            ],
          ),
        ],
        if (error.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                error,
                style: type(
                  14,
                  s.light ? const Color(0xffa12e36) : const Color(0xffffa1a7),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LinkField extends CustomPainter {
  _LinkField(this.a, this.t) : super(repaint: t);
  final Color a;
  final Animation<double> t;
  @override
  void paint(Canvas c, Size s) {
    final o = Offset(s.width / 2, s.height * .53),
        p = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 3; i++) {
      final v = (t.value + i / 3) % 1;
      p
        ..color = a.withValues(alpha: (1 - v) * .32)
        ..strokeWidth = .8;
      c.drawOval(
        Rect.fromCenter(center: o, width: 95 + v * 148, height: 37 + v * 62),
        p,
      );
    }
    for (final sign in [-1, 1]) {
      final x = o.dx + sign * s.width * .39;
      p
        ..color = a.withValues(alpha: .66)
        ..strokeWidth = 1.3;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, o.dy), width: 13, height: 23),
          const Radius.circular(3),
        ),
        p,
      );
      final start = Offset(x - sign * 10, o.dy),
          end = Offset(o.dx + sign * 71, o.dy);
      c.drawLine(start, end, p..strokeWidth = .7);
      c.drawCircle(
        Offset.lerp(start, end, t.value)!,
        2.1,
        p..style = PaintingStyle.fill,
      );
      p.style = PaintingStyle.stroke;
    }
  }

  @override
  bool shouldRepaint(_LinkField old) => old.a != a || old.t != t;
}
