import 'dart:async';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../engine/types.dart';
import 'glyph.dart';
export 'glyph.dart';

const themeNames = [
  'Midnight Black',
  'Electric Blue',
  'Crimson',
  'Emerald',
  'Titanium',
  'Arctic White',
  'Royal Purple',
  'Obsidian Gold',
];
const themeAccents = [
  Color(0xff9fb9db),
  Color(0xff5aaeff),
  Color(0xffff7a87),
  Color(0xff66dcac),
  Color(0xffb5c5d6),
  Color(0xff226db3),
  Color(0xffc19aff),
  Color(0xffe9bd79),
];

class Skin extends InheritedWidget {
  const Skin({
    super.key,
    required this.a,
    required this.tone,
    required this.motion,
    required this.glow,
    required super.child,
  });
  final Color a;
  final double tone;
  bool get light => tone > .5;
  final double motion, glow;
  Color _tone(int dark, int pale) =>
      Color.lerp(Color(dark), Color(pale), tone)!;
  Color get bg => _tone(0xff080b10, 0xffe9eef4);
  Color get face => _tone(0xff171c24, 0xfff9fbff);
  Color get well => _tone(0xff0b1017, 0xffdde5ee);
  Color get text => _tone(0xfff0f4fa, 0xff101923);
  Color get sub => _tone(0xffa0adbf, 0xff475769);
  Color get line => _tone(0xff303846, 0xffc0cad6);
  static Skin of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<Skin>()!;
  Duration time(int ms) => Duration(milliseconds: (ms * motion).round());
  @override
  bool updateShouldNotify(Skin old) =>
      a != old.a ||
      motion != old.motion ||
      tone != old.tone ||
      glow != old.glow;
}

Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
TextStyle type(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w500,
  double spacing = 0,
  double height = 1.18,
}) => TextStyle(
  fontFamily: 'DM Sans',
  fontSize: size,
  color: color,
  fontWeight: weight,
  letterSpacing: spacing,
  height: height,
  decoration: TextDecoration.none,
);
Widget caps(String text, Color color, {double size = 11}) => Text(
  text,
  style: TextStyle(
    fontFamily: 'Barlow Condensed',
    fontWeight: FontWeight.w600,
    fontSize: size,
    color: color,
    letterSpacing: 1.65,
    height: 1.1,
  ),
);

class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(15),
    this.radius = 19,
    this.tint,
    this.border,
    this.frosted = false,
  });
  final Widget child;
  final bool frosted;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? tint, border;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context), base = tint ?? s.face;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            mix(
              base,
              s.text,
              s.light ? 0.015 : .035,
            ).withValues(alpha: frosted ? .85 : .98),
            base.withValues(alpha: frosted ? .70 : .97),
            mix(base, s.bg, .40).withValues(alpha: frosted ? .89 : .98),
          ],
        ),
        border: Border.all(color: border ?? s.line, width: .8),
        boxShadow: [
          BoxShadow(
            color: const Color(0xff000000)
                .withValues(alpha: s.light ? 0.07 : .21),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
    if (!frosted || kIsWeb || s.glow < .05) return surface;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: surface,
      ),
    );
  }
}

class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.onHold,
    this.onRelease,
    this.radius = 13,
  });
  final String label;
  final VoidCallback? onTap, onHold, onRelease;
  final Widget child;
  final double radius;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController.unbounded(
    vsync: this,
  );
  bool holding = false;
  double motion = 1;
  void _set(bool down) {
    final dest = down ? 1.0 : 0.0;
    if (motion == 0) {
      _t.value = dest;
      return;
    }
    _t.animateWith(
      SpringSimulation(
        SpringDescription(
          mass: 1,
          stiffness: 650 / motion.clamp(.25, 1),
          damping: 38,
        ),
        _t.value,
        dest,
        _t.velocity,
      ),
    );
  }

  void _release() {
    if (holding) {
      holding = false;
      widget.onRelease?.call();
    }
    _set(false);
  }

  @override
  void dispose() {
    if (holding) {
      final release = widget.onRelease;
      scheduleMicrotask(() => release?.call());
    }
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    motion = s.motion;
    final enabled = widget.onTap != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onTap,
      child: ExcludeSemantics(
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: enabled ? (_) => _set(true) : null,
            onTapUp: enabled ? (_) => _set(false) : null,
            onTapCancel: enabled ? _release : null,
            onTap: widget.onTap,
            onLongPressStart: enabled && widget.onHold != null
                ? (_) {
                    holding = true;
                    _set(true);
                    widget.onHold!();
                  }
                : null,
            onLongPressEnd: widget.onHold != null ? (_) => _release() : null,
            onLongPressCancel: widget.onHold != null ? _release : null,
            child: AnimatedBuilder(
              animation: _t,
              child: widget.child,
              builder: (context, child) {
                final v = _t.value.clamp(0.0, 1.0);
                return Transform(
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0014)
                    ..translateByDouble(0.0, 2.0 * v, 0, 1)
                    ..rotateX(-.055 * v),
                  alignment: Alignment.center,
                  child: Transform.scale(
                    scale: 1 - .035 * v,
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        color: s.a.withValues(alpha: v * (.08 + .10 * s.glow)),
                        border: v > .015
                            ? Border.all(
                                color: s.a.withValues(alpha: v * .58),
                                width: .9,
                              )
                            : null,
                        boxShadow: v > .015
                            ? [
                                BoxShadow(
                                  color: s.a.withValues(
                                    alpha: v * .11 * s.glow,
                                  ),
                                  blurRadius: 8,
                                ),
                              ]
                            : null,
                        borderRadius: BorderRadius.circular(widget.radius),
                      ),
                      child: child,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class KeyTile extends StatelessWidget {
  const KeyTile(
    this.icon,
    this.label,
    this.tap, {
    super.key,
    this.active = false,
    this.accessibilityLabel,
    this.compact = false,
    this.color,
    this.hold,
    this.release,
    this.iconOnly = false,
  });
  final G icon;
  final String label;
  final String? accessibilityLabel;
  final VoidCallback? tap, hold, release;
  final bool active, compact, iconOnly;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context), c = color ?? (active ? s.a : s.text);
    return Press(
      label: accessibilityLabel ?? label,
      onTap: tap,
      onHold: hold,
      onRelease: release,
      child: Glass(
        radius: iconOnly ? 16 : 13,
        tint: active ? mix(s.face, s.a, .13) : null,
        border: active ? s.a.withValues(alpha: .48) : null,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 10,
          vertical: compact ? 8 : 12,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: iconOnly ? 20 : 24),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Glyph(
                icon,
                size: compact ? 18 : 21,
                color: tap == null ? s.sub : c,
              ),
              if (!iconOnly) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: type(
                      compact ? 12 : 13,
                      tap == null ? s.sub : c,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class ActionBar extends StatelessWidget {
  const ActionBar(
    this.label,
    this.icon,
    this.tap, {
    super.key,
    this.primary = false,
  });
  final String label;
  final G icon;
  final VoidCallback? tap;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    final emphasize = primary && tap != null;
    final fg = tap == null
        ? s.sub
        : emphasize
        ? (s.a.computeLuminance() > .38
              ? const Color(0xff061220)
              : const Color(0xffffffff))
        : s.text;
    return Press(
      label: label,
      onTap: tap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            colors: emphasize
                ? [mix(s.a, const Color(0xffffffff), .13), s.a]
                : [s.face, s.well],
          ),
          border: Border.all(color: emphasize ? s.a : s.line),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Glyph(icon, size: 19, color: fg),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: type(14.5, fg, weight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.action, this.tap});
  final String title;
  final String? action;
  final VoidCallback? tap;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 11),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: type(21, s.text, weight: FontWeight.w700, spacing: -.8),
            ),
          ),
          if (action != null)
            Press(
              label: action!,
              onTap: tap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                child: Row(
                  children: [
                    Text(
                      action!,
                      style: type(12, s.a, weight: FontWeight.w600),
                    ),
                    Glyph(G.right, size: 14, color: s.a),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class LineItem extends StatelessWidget {
  const LineItem(
    this.icon,
    this.title,
    this.subtitle, {
    super.key,
    this.tap,
    this.trailing,
  });
  final G icon;
  final String title, subtitle;
  final VoidCallback? tap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 3),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: s.a.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Glyph(icon, size: 20, color: s.a),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type(15, s.text, weight: FontWeight.w600)),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(subtitle, style: type(12, s.sub, height: 1.32)),
                ],
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (tap != null)
            Glyph(G.right, size: 17, color: s.sub),
        ],
      ),
    );
    return tap == null
        ? body
        : Press(
            label: subtitle.isEmpty ? title : '$title, $subtitle',
            onTap: tap,
            child: body,
          );
  }
}

G keyGlyph(RemoteKey k) => switch (k) {
  RemoteKey.power => G.power,
  RemoteKey.volumeUp || RemoteKey.volumeDown => G.volume,
  RemoteKey.mute => G.mute,
  RemoteKey.channelUp ||
  RemoteKey.channelDown ||
  RemoteKey.previous => G.channel,
  RemoteKey.home => G.home,
  RemoteKey.back => G.back,
  RemoteKey.up => G.up,
  RemoteKey.down => G.down,
  RemoteKey.left => G.left,
  RemoteKey.right => G.right,
  RemoteKey.select => G.check,
  RemoteKey.guide => G.guide,
  RemoteKey.info => G.info,
  RemoteKey.settings => G.settings,
  RemoteKey.menu => G.menu,
  RemoteKey.exit => G.exit,
  RemoteKey.play => G.play,
  RemoteKey.pause => G.pause,
  RemoteKey.stop => G.stop,
  RemoteKey.rewind => G.rewind,
  RemoteKey.forward => G.forward,
  RemoteKey.tv => G.tv,
  RemoteKey.source ||
  RemoteKey.hdmi ||
  RemoteKey.hdmi1 ||
  RemoteKey.hdmi2 ||
  RemoteKey.hdmi3 ||
  RemoteKey.hdmi4 => G.source,
  _ => G.keypad,
};
