import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart' show LicenseRegistry;
import 'package:flutter/services.dart';

import '../app/controller.dart';
import '../audio/library.dart';
import '../audio/protocol.dart';
import '../platform/device.dart';
import 'soundstage.dart';
import '../branding.dart';
import '../engine/types.dart';
import 'style.dart';
import 'chassis.dart';
import 'stream_tile.dart';
import 'ignition.dart';
import 'pair_console.dart';
import 'instruments.dart';
import 'sequence_editor.dart';
part 'audio_center.dart';
part 'theater_page.dart';
part 'dashboard.dart';
part 'devices.dart';
part 'studio.dart';

enum View {
  start,
  welcome,
  remote,
  touch,
  keypad,
  apps,
  inputs,
  devices,
  discover,
  pair,
  studio,
  layout,
  themes,
  diagnostics,
  settings,
  keyboard,
  voice,
  power,
  audio,
  theater,
}

class RemoteShell extends StatefulWidget {
  const RemoteShell(this.controller, {super.key});
  final RemoteController controller;
  @override
  State<RemoteShell> createState() => _Shell();
}

class _Shell extends State<RemoteShell> {
  void updateView(VoidCallback update) => setState(update);
  RemoteController get c => widget.controller;
  View view = View.start;
  bool projecting = true;
  int filmNumber = 0, seenResume = 0;
  String brandFilter = 'All Devices';
  bool audioExpanded = false;
  void replayFilm() {
    setState(() {
      projecting = true;
      filmNumber++;
    });
  }

  final history = <View>[];
  PairCandidate? candidate;
  bool opening = false, expanded = false, editApps = false, demoPairOk = false;
  String pairMessage = '';
  int prepVersion = 0;
  int appLimit = 24;
  Timer? noticeTimer;
  String feedback = '';
  int lastNoticeId = -1;
  bool feedbackError = false;
  @override
  void initState() {
    super.initState();
    c.addListener(changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (view == View.start && c.hydrated) _start();
  }

  void _start() {
    view = c.onboarded ? View.remote : View.welcome;
  }

  void changed() {
    if (!mounted) return;
    if (c.resumeSequence != seenResume) {
      seenResume = c.resumeSequence;
      projecting = true;
      filmNumber++;
    }
    if (c.hydrated && view == View.start) _start();
    if (c.notice.isNotEmpty && c.noticeId != lastNoticeId) {
      lastNoticeId = c.noticeId;
      feedback = c.notice;
      feedbackError = c.isError;
      noticeTimer?.cancel();
      noticeTimer = Timer(const Duration(milliseconds: 2800), () {
        if (mounted) setState(() => feedback = '');
      });
    }
    if (c.notice.isEmpty) {
      feedback = '';
    }
    setState(() {});
  }

  void go(View next, {bool tab = false}) {
    if (view == next) return;
    if (view == View.pair) unawaited(c.cancelPin());
    if (view == View.pair && c.session == Session.approving)
      unawaited(c.disconnect());
    setState(() {
      if (tab) {
        history.clear();
      } else {
        history.add(view);
      }
      view = next;
      feedback = '';
      prepVersion++;
      opening = false;
      demoPairOk = false;
    });
    if (next == View.discover) unawaited(c.discover());
  }

  void back() {
    if (view == View.pair) unawaited(c.cancelPin());
    if (view == View.pair && c.session == Session.approving)
      unawaited(c.disconnect());
    setState(() {
      prepVersion++;
      opening = false;
      feedback = '';
      view = history.isEmpty
          ? (c.onboarded ? View.remote : View.welcome)
          : history.removeLast();
    });
  }

  @override
  void dispose() {
    noticeTimer?.cancel();
    c.removeListener(changed);
    super.dispose();
  }

  Widget title(String eyebrow, String heading, [String? detail]) {
    final s = Skin.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 15, bottom: 17),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          caps(eyebrow, s.a),
          const SizedBox(height: 7),
          Text(
            heading,
            style: type(
              35,
              s.text,
              weight: FontWeight.w700,
              spacing: -1.65,
              height: 1.07,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 9),
            Text(detail, style: type(14, s.sub, height: 1.45)),
          ],
        ],
      ),
    );
  }

  Widget textLine(String value) {
    final s = Skin.of(context);
    return Text(value, style: type(13, s.sub, height: 1.45));
  }

  Widget cluster(List<Widget> kids) => Glass(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    child: Column(children: kids),
  );
  Widget gap([double n = 12]) => SizedBox(height: n);
  Future<String?> ask(
    String title,
    String hint, {
    String value = '',
    int length = 80,
    TextInputType? keyboard,
  }) async {
    final input = TextEditingController(text: value);
    final result = await showCupertinoDialog<String>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: input,
            autofocus: true,
            placeholder: hint,
            maxLength: length,
            keyboardType: keyboard,
            autocorrect: false,
            enableSuggestions: false,
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(context, input.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    // Dismissal animates the editable field after the result is delivered.
    Future<void>.delayed(const Duration(milliseconds: 400), input.dispose);
    return result;
  }

  Future<bool> confirm(String title, String detail, String action) async =>
      await showCupertinoDialog<bool>(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Widget toolbar() {
    final s = Skin.of(context), showBack = history.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 6),
      child: Row(
        children: [
          if (showBack) ...[
            KeyTile(
              G.left,
              'Back to previous screen',
              back,
              compact: true,
              iconOnly: true,
            ),
            const SizedBox(width: 8),
          ] else
            const Brand(size: 32),
          if (!showBack) const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  appDisplayName,
                  maxLines: 1,
                  style: type(
                    23,
                    s.text,
                    weight: FontWeight.w700,
                    spacing: -1.25,
                  ),
                ),
              ),
            ),
          ),
          if (c.onboarded)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: s.a.withValues(alpha: .085),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: s.a.withValues(alpha: .22),
                  width: .8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: s.time(260),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.demo
                          ? s.a
                          : c.active
                          ? const Color(0xff6ce1ae)
                          : s.sub,
                    ),
                  ),
                  const SizedBox(width: 5),
                  caps(
                    c.demo
                        ? 'DEMO'
                        : c.active
                        ? 'LINKED'
                        : c.session == Session.recovering
                        ? 'RETRY'
                        : 'OFFLINE',
                    s.a,
                    size: 10,
                  ),
                ],
              ),
            ),
          if (c.onboarded) ...[
            const SizedBox(width: 8),
            KeyTile(
              G.power,
              'Power controls',
              () => go(View.power),
              compact: true,
              iconOnly: true,
              color: const Color(0xffef8d87),
            ),
          ],
        ],
      ),
    );
  }

  Widget navigation() {
    final s = Skin.of(context);
    const destinations = [
      (View.remote, G.remote, 'Remote'),
      (View.apps, G.apps, 'Apps'),
      (View.audio, G.wave, 'Audio'),
      (View.devices, G.tv, 'Devices'),
      (View.studio, G.sliders, 'Studio'),
    ];
    final root = history.isEmpty ? view : history.first;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.light ? s.face : s.well,
        border: Border(top: BorderSide(color: s.line, width: .7)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            children: [
              for (final item in destinations)
                Expanded(
                  child: Press(
                    label: '${item.$3} tab',
                    onTap: () => go(item.$1, tab: true),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 49),
                      alignment: Alignment.center,
                      child: AnimatedContainer(
                        duration: s.time(190),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: root == item.$1
                              ? s.a.withValues(alpha: .09)
                              : const Color(0x00000000),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Glyph(
                              item.$2,
                              size: 21,
                              color: root == item.$1 ? s.a : s.sub,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              item.$3,
                              style: type(
                                10,
                                root == item.$1 ? s.a : s.sub,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget get page => switch (view) {
    View.start => const SizedBox.expand(),
    View.welcome => welcome(),
    View.remote => dashboard(),
    View.touch => touchPage(),
    View.keypad => keypad(),
    View.apps => launcher(),
    View.inputs => inputs(),
    View.devices => devices(),
    View.discover => discovery(),
    View.pair => pairing(),
    View.studio => studio(),
    View.layout => layout(),
    View.themes => themes(),
    View.diagnostics => diagnostics(),
    View.settings => settings(),
    View.keyboard => keyboard(),
    View.voice => voice(),
    View.power => power(),
    View.audio => audioCenter(),
    View.theater => theater(),
  };
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context),
        special = view == View.start || view == View.welcome;
    return PopScope(
      canPop: history.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && history.isNotEmpty) back();
      },
      child: CupertinoPageScaffold(
        backgroundColor: s.bg,
        child: Stack(
          children: [
            if (!projecting) const Positioned.fill(child: Ambient()),
            ExcludeSemantics(
              excluding: projecting,
              child: TickerMode(
                enabled: !projecting,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 550),
                    child: Stack(
                      children: [
                        Column(
                          children: [
                            if (view != View.start)
                              SafeArea(bottom: false, child: toolbar()),
                            Expanded(
                              child: ClipRect(
                                child: AnimatedSwitcher(
                                  layoutBuilder: (current, previous) => Stack(
                                    fit: StackFit.expand,
                                    alignment: Alignment.topCenter,
                                    children: [...previous, ?current],
                                  ),
                                  duration: s.time(235),
                                  switchInCurve: Curves.easeOutCubic,
                                  transitionBuilder: (child, animation) =>
                                      SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(.035, 0),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: FadeTransition(
                                          opacity: animation,
                                          child: child,
                                        ),
                                      ),
                                  child: view == View.start
                                      ? KeyedSubtree(
                                          key: ValueKey(view),
                                          child: page,
                                        )
                                      : SingleChildScrollView(
                                          key: ValueKey(view),
                                          padding: EdgeInsets.fromLTRB(
                                            19,
                                            0,
                                            19,
                                            special ? 36 : 22,
                                          ),
                                          child: SafeArea(
                                            top: false,
                                            bottom: special,
                                            child: page,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            if (c.onboarded && !special) navigation(),
                          ],
                        ),
                        if (feedback.isNotEmpty && !special)
                          Positioned(
                            left: 15,
                            right: 15,
                            bottom:
                                (c.onboarded ? 64 : 10) +
                                MediaQuery.paddingOf(context).bottom,
                            child: IgnorePointer(
                              child: Semantics(
                                liveRegion: true,
                                child: AnimatedSwitcher(
                                  duration: s.time(180),
                                  child: Glass(
                                    key: ValueKey(feedback),
                                    radius: 13,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    tint: s.well,
                                    border: feedbackError
                                        ? const Color(0xff9d6265)
                                        : s.line,
                                    child: Row(
                                      children: [
                                        Glyph(
                                          feedbackError ? G.alert : G.wave,
                                          size: 16,
                                          color: feedbackError
                                              ? const Color(0xffed9897)
                                              : s.a,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            feedback,
                                            style: type(12, s.text),
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (projecting)
              Positioned.fill(
                child: BlockSemantics(
                  child: Ignition(
                    key: ValueKey(filmNumber),
                    controller: c,
                    onDone: () {
                      if (mounted) setState(() => projecting = false);
                    },
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
