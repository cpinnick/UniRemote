import 'dart:async';

import 'package:flutter/scheduler.dart';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'app/controller.dart';
import 'branding.dart';
import 'engine/provider.dart';
import 'platform/device.dart';
import 'ui/shell.dart';
import 'ui/style.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const KrisKontrollerApp());
}

class KrisKontrollerApp extends StatefulWidget {
  const KrisKontrollerApp({super.key, this.controller});
  final RemoteController? controller;
  @override
  State<KrisKontrollerApp> createState() => _KrisKontrollerAppState();
}

class _KrisKontrollerAppState extends State<KrisKontrollerApp>
    with WidgetsBindingObserver {
  late final c =
      widget.controller ?? RemoteController(makeProvider(), DeviceBridge());
  bool lighterEffects = false;
  int frames = 0, slow = 0, clearWindows = 0;
  void sample(List<FrameTiming> values) {
    if (!mounted || c.backgrounded) return;
    for (final frame in values) {
      frames++;
      if (frame.rasterDuration.inMicroseconds > 18000 ||
          frame.buildDuration.inMicroseconds > 18000)
        slow++;
    }
    if (frames < 70) return;
    if (slow > frames ~/ 4) {
      clearWindows = 0;
      if (!lighterEffects) setState(() => lighterEffects = true);
    } else if (slow < 3 && ++clearWindows >= 5 && lighterEffects) {
      setState(() => lighterEffects = false);
      clearWindows = 0;
    }
    frames = 0;
    slow = 0;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SchedulerBinding.instance.addTimingsCallback(sample);
    unawaited(c.init());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached)
      c.lifecycle(true);
    if (state == AppLifecycleState.resumed) c.lifecycle(false);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(sample);
    WidgetsBinding.instance.removeObserver(this);
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (context, _) {
      final accent = c.customAccent == null
          ? themeAccents[c.theme]
          : Color(c.customAccent!);
      final light = c.theme == 5;
      return CupertinoApp(
        debugShowCheckedModeBanner: false,
        title: appDisplayName,
        theme: CupertinoThemeData(
          brightness: light ? Brightness.light : Brightness.dark,
          primaryColor: accent,
          textTheme: CupertinoTextThemeData(
            textStyle: type(
              15,
              light ? const Color(0xff15212d) : const Color(0xffedf3fa),
            ),
          ),
        ),
        builder: (context, child) {
          final motion = c.reduced || MediaQuery.disableAnimationsOf(context)
              ? 0.0
              : lighterEffects
              ? c.motion.clamp(0.0, .45)
              : c.motion;
          return TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: accent),
            duration: Duration(milliseconds: (motion * 320).round()),
            builder: (context, value, _) => TweenAnimationBuilder<double>(
              tween: Tween(end: light ? 1.0 : 0.0),
              duration: Duration(milliseconds: (motion * 320).round()),
              builder: (context, tone, _) => Skin(
                a: value ?? accent,
                tone: tone,
                motion: motion,
                glow: c.glow,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: light
                      ? SystemUiOverlayStyle.dark
                      : SystemUiOverlayStyle.light,
                  child: TickerMode(
                    enabled: !c.backgrounded,
                    child: FocusTraversalGroup(child: child!),
                  ),
                ),
              ),
            ),
          );
        },
        home: RemoteShell(c),
      );
    },
  );
}
