import 'dart:async';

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
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
                  child: FocusTraversalGroup(child: child!),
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
