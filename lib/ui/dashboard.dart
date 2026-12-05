part of 'shell.dart';

extension _Controls on _Shell {
  Widget welcome() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(20),
        Glass(
          radius: 26,
          padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 22),
          tint: mix(s.well, s.a, .05),
          child: Column(
            children: [
              const Radar(tv: true),
              gap(7),
              caps('SAMSUNG  /  VIZIO', s.a),
            ],
          ),
        ),
        gap(30),
        Text(
          'Your TV.\nYour remote.',
          style: type(
            44,
            s.text,
            weight: FontWeight.w700,
            spacing: -2.4,
            height: 1.04,
          ),
        ),
        gap(13),
        Text(
          c.realSupported
              ? 'Pair a Samsung or Vizio television on your home Wi-Fi. Your television approves this iPhone.'
              : 'Explore the iPhone remote with simulated Samsung and Vizio televisions. The demo works entirely on this computer.',
          style: type(15, s.sub, height: 1.45),
        ),
        gap(24),
        if (c.realSupported)
          ActionBar('Find a television', G.scan, () async {
            await c.setDemo(false);
            if (mounted) go(View.discover, tab: true);
          }, primary: true),
        gap(10),
        ActionBar('Try offline demo', G.play, () async {
          await c.setDemo(true);
          if (mounted) go(View.remote, tab: true);
        }, primary: !c.realSupported),
      ],
    );
  }

  Widget hero() {
    final s = Skin.of(context), tv = c.shown;
    final subtitle = c.demo
        ? tv.model
        : tv.model.isNotEmpty
        ? tv.model
        : c.current == null
        ? 'Pair a Samsung or Vizio TV'
        : tv.brand + ' Smart TV';
    return Press(
      label: 'Choose television, ${tv.name}',
      onTap: () => go(View.devices),
      child: Glass(
        radius: 23,
        padding: EdgeInsets.zero,
        tint: mix(s.face, s.a, .076),
        frosted: true,
        border: mix(s.line, s.a, .21),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(23),
          child: LayoutBuilder(
            builder: (context, b) {
              final illustration = math.min(b.maxWidth * .39, 169.0);
              return Stack(
                alignment: Alignment.centerRight,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(.86, -.20),
                          radius: 1,
                          colors: [
                            s.a.withValues(alpha: .15 * s.glow),
                            s.a.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 17, 12, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Glyph(G.tv, size: 13, color: s.a),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: caps(
                                      c.demo
                                          ? 'DEMO  /  ' + tv.brand.toUpperCase()
                                          : c.active
                                          ? 'LIVE  /  ' + tv.brand.toUpperCase()
                                          : 'TELEVISION',
                                      s.a,
                                      size: 10,
                                    ),
                                  ),
                                ],
                              ),
                              gap(10),
                              Text(
                                tv.name,
                                style: type(
                                  26,
                                  s.text,
                                  weight: FontWeight.w700,
                                  spacing: -1.1,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              gap(3),
                              Text(
                                subtitle,
                                style: type(12, s.sub),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              gap(11),
                              Row(
                                children: [
                                  Glyph(
                                    c.demo ? G.source : G.link,
                                    size: 13,
                                    color: s.sub,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      c.demo
                                          ? (c.demoPower
                                                ? c.demoInput
                                                : 'Standby')
                                          : c.active
                                          ? (tv.vizio
                                                ? (c.readings.power == false
                                                      ? 'Standby'
                                                      : c.readings.input ??
                                                            'SmartCast connected')
                                                : 'Local connection')
                                          : 'Choose device',
                                      style: type(11, s.sub),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        SizedBox(
                          width: illustration,
                          child: TvArt(awake: c.demo ? c.demoPower : c.active),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget navDeck() {
    final s = Skin.of(context);
    final ring = LayoutBuilder(
      builder: (context, b) {
        final width = math.min(222.0, b.maxWidth - 119);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(width: 51, child: Rocker(c, volume: true)),
            SizedBox(width: width, child: Dial(c)),
            SizedBox(width: 51, child: Rocker(c, volume: false)),
          ],
        );
      },
    );
    final fav = c.favorites.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          'Navigation',
          action: 'Touchpad',
          tap: () => go(View.touch),
        ),
        Chassis(child: ring),
        gap(12),
        if (fav.isNotEmpty)
          LayoutBuilder(
            builder: (context, b) {
              final count = math.min(3, fav.length);
              return Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final k in fav)
                    SizedBox(
                      width: (b.maxWidth - (count - 1) * 7) / count - .02,
                      child: KeyTile(
                        keyGlyph(k),
                        k.label,
                        c.supports(k) ? () => c.press(k) : null,
                        active:
                            k == RemoteKey.mute &&
                            (c.demo ? c.demoMuted : c.readings.mute == true),
                        compact: true,
                      ),
                    ),
                ],
              );
            },
          ),
        gap(12),
        Container(height: .8, color: s.line.withValues(alpha: .78)),
        if (c.sequences.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final name in c.sequences.keys)
                  KeyTile(
                    G.spark,
                    name,
                    c.runningSequence ? null : () => c.runSequence(name),
                    compact: true,
                  ),
              ],
            ),
          ),
        gap(6),
        Row(
          children: [
            for (final tool in [
              (G.keypad, 'Keypad', View.keypad),
              (G.source, 'Inputs', View.inputs),
              (G.mic, 'Voice', View.voice),
              (G.keyboard, 'Keyboard', View.keyboard),
            ])
              Expanded(
                child: Press(
                  label: tool.$2,
                  onTap: () => go(tool.$3),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      children: [
                        Glyph(tool.$1, size: 21, color: s.sub),
                        gap(4),
                        Text(
                          tool.$2,
                          style: type(11, s.sub, weight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget launchStrip() {
    final s = Skin.of(context);
    final all = c.sortedApps
        .where((v) => c.starred.contains(v.shortcutId))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          'Quick launch',
          action: 'All apps',
          tap: () => go(View.apps, tab: true),
        ),
        if (all.isEmpty)
          textLine('Star a service in Apps to add it here.')
        else
          SizedBox(
            height: math.max(
              67,
              15 + MediaQuery.textScalerOf(context).scale(55),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: all.length,
              separatorBuilder: (context, i) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final app = all[i],
                    enabled = c.active && app.match(c.apps) != null;
                return SizedBox(
                  width: math.max(
                    102,
                    20 + MediaQuery.textScalerOf(context).scale(82),
                  ),
                  child: Press(
                    label: enabled
                        ? 'Launch ${app.name}'
                        : '${app.name}, unverified',
                    onTap: enabled ? () => c.launch(app) : null,
                    child: Glass(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 6,
                      ),
                      radius: 14,
                      tint: enabled
                          ? mix(s.well, Color(app.color), .06)
                          : s.well,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _ServiceMark(app, enabled: enabled),
                          gap(4),
                          Text(
                            enabled ? app.name : 'Unverified',
                            style: type(10, s.sub),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget dashboard() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(7),
        AnimatedSwitcher(
          duration: s.time(340),
          child: KeyedSubtree(key: ValueKey(c.shown.id), child: hero()),
        ),
        if (c.order == 1) launchStrip(),
        navDeck(),
        if (c.order == 0) launchStrip(),
        gap(14),
        cluster([
          LineItem(
            G.sliders,
            'More controls',
            'Playback, channels and TV menus',
            tap: () => updateView(() => expanded = !expanded),
            trailing: Glyph(expanded ? G.up : G.down, size: 17, color: s.sub),
          ),
          AnimatedSize(
            duration: s.time(230),
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: keyCloud([
                      RemoteKey.play,
                      RemoteKey.pause,
                      RemoteKey.stop,
                      RemoteKey.rewind,
                      RemoteKey.forward,
                      RemoteKey.previous,
                      RemoteKey.guide,
                      RemoteKey.menu,
                      RemoteKey.settings,
                      RemoteKey.info,
                      RemoteKey.exit,
                    ]),
                  )
                : const SizedBox.shrink(),
          ),
        ]),
      ],
    );
  }

  Widget keyCloud(List<RemoteKey> keys) => Wrap(
    spacing: 6,
    runSpacing: 7,
    children: [
      for (final k in keys)
        KeyTile(
          keyGlyph(k),
          k.label,
          c.supports(k) ? () => c.press(k) : null,
          compact: true,
        ),
    ],
  );
  Widget touchPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      title(
        'NAVIGATION',
        'Gesture pad',
        'Swipe in any direction to move. Tap once to select.',
      ),
      TouchSurface(c),
      slider('Swipe sensitivity', c.sensitivity, (v) {
        c.sensitivity = v;
        c.persist();
      }),
      gap(),
      keyCloud([RemoteKey.back, RemoteKey.home, RemoteKey.menu]),
    ],
  );
  Widget keypad() {
    final s = Skin.of(context);
    const keys = [
      RemoteKey.one,
      RemoteKey.two,
      RemoteKey.three,
      RemoteKey.four,
      RemoteKey.five,
      RemoteKey.six,
      RemoteKey.seven,
      RemoteKey.eight,
      RemoteKey.nine,
      RemoteKey.previous,
      RemoteKey.zero,
      RemoteKey.select,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('CHANNELS', 'Number pad'),
        Glass(
          child: Row(
            children: [
              Glyph(G.channel, color: s.a),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c.demo
                      ? 'Demo channel ${c.channel}'
                      : c.last.isEmpty
                      ? 'Channel entry'
                      : 'Last key · ${c.last}',
                  style: type(16, s.text),
                ),
              ),
            ],
          ),
        ),
        gap(),
        LayoutBuilder(
          builder: (context, b) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in keys)
                SizedBox(
                  width: (b.maxWidth - 16) / 3 - .02,
                  child: Press(
                    label: k.label,
                    onTap: () => c.press(k),
                    child: Glass(
                      padding: const EdgeInsets.symmetric(
                        vertical: 17,
                        horizontal: 3,
                      ),
                      child: Center(
                        child: k == RemoteKey.previous
                            ? Glyph(G.back, color: s.a)
                            : Text(
                                k.label,
                                style: type(
                                  24,
                                  k == RemoteKey.select ? s.a : s.text,
                                  weight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        gap(),
        keyCloud([RemoteKey.channelDown, RemoteKey.channelUp, RemoteKey.guide]),
      ],
    );
  }

  Widget inputs() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      title(
        'TELEVISION',
        'Input sources',
        c.demo ? 'Choose the demo TV input.' : 'Open the TV’s source menu to see connected inputs. Direct HDMI keys depend on the model.',
      ),
      ActionBar(
        'Open TV source menu',
        G.source,
        () => c.press(RemoteKey.source),
        primary: true,
      ),
      gap(14),
      if (c.shown.vizio)
        cluster([
          if (c.inputNames.isEmpty)
            const LineItem(
              G.source,
              'Input list unavailable',
              'Use the source menu on the TV.',
            ),
          for (final name in c.inputNames)
            LineItem(
              G.source,
              c.demo ? name : c.readings.inputs[name] ?? name,
              (c.demo ? c.demoInput : c.readings.input) == name
                  ? 'Current input'
                  : name,
              tap: () => c.chooseInput(name),
            ),
        ])
      else
        cluster([
          for (final k in [
            RemoteKey.tv,
            RemoteKey.hdmi,
            RemoteKey.hdmi1,
            RemoteKey.hdmi2,
            RemoteKey.hdmi3,
            RemoteKey.hdmi4,
          ])
            LineItem(
              keyGlyph(k),
              k.label,
              c.demo
                  ? (c.demoInput == k.label ? 'Selected in demo' : 'Demo input')
                  : 'Model-dependent shortcut',
              tap: () => c.press(k),
            ),
        ]),
    ],
  );
  Widget keyboard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'TEXT ENTRY',
          'Keyboard',
          c.demo
              ? 'Preview text entry without sending anything.'
              : c.shown.vizio
              ? 'Focus a search box or other text field on your Vizio TV. SmartCast can send printable ASCII characters.'
              : 'Select a text field on the TV. Compatible apps announce when they accept remote typing.',
        ),
        cluster([
          LineItem(
            G.keyboard,
            c.textReady
                ? (c.shown.vizio ? 'SmartCast keyboard' : 'Text field ready')
                : 'Waiting for TV keyboard',
            c.demo
                ? 'Demo text field'
                : c.textReady
                ? (c.shown.vizio
                      ? 'The TV controls which field receives the text.'
                      : 'The TV advertised text input.')
                : 'Some streaming apps use their own keyboard.',
          ),
        ]),
        gap(),
        ActionBar(
          'Enter text',
          G.keyboard,
          c.textReady
              ? () async {
                  final value = await ask(
                    'Send text',
                    'Text for the television',
                    length: 240,
                  );
                  if (value != null && value.isNotEmpty)
                    await c.sendText(value);
                }
              : null,
          primary: c.textReady,
        ),
      ],
    );
  }

  Widget voice() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'ON-DEVICE SPEECH',
          'Voice control',
          c.demo ? 'Choose a sample to preview a recognized command.' : 'Speak a short English command. Recognition runs on this iPhone when an offline speech model is available.',
        ),
        Glass(
          child: Column(
            children: [
              Radar(active: c.voiceBusy),
              caps(
                c.voiceBusy
                    ? 'LISTENING'
                    : c.demo
                    ? 'DEMO VOICE'
                    : 'READY',
                s.a,
              ),
            ],
          ),
        ),
        gap(),
        if (c.demo)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final phrase in [
                'Volume up',
                'Go home',
                'Mute',
                'Next channel',
                'Play',
                'Pause',
              ])
                KeyTile(
                  G.mic,
                  phrase,
                  () => c.voice(demoPhrase: phrase),
                  compact: true,
                ),
            ],
          )
        else ...[
          ActionBar(
            c.voiceBusy ? 'Cancel listening' : 'Start listening',
            G.mic,
            c.voiceBusy ? () => c.device.stopVoice() : () => c.voice(),
            primary: true,
          ),
          gap(),
          textLine(
            'Try “volume up”, “go home”, “mute”, “next channel” or “pause”.',
          ),
          gap(),
          textLine(
            'You can also enable Voice Control in iPhone Accessibility settings and say “Tap Volume up” on the remote.',
          ),
        ],
      ],
    );
  }

  Widget power() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      title(
        'TELEVISION',
        'Power controls',
        c.demo ? 'Control the demo TV’s power state.' : 'The power key toggles a connected TV. Wake sends a local packet to the saved network address.',
      ),
      hero(),
      gap(18),
      if (c.shown.vizio) ...[
        textLine(
          'Quick Start may be needed for network power-on. Eco Mode can put the network interface to sleep. You can change this on the television.',
        ),
        gap(),
        ActionBar(
          'Power on',
          G.power,
          c.active || c.demo ? () => c.smartPower(true) : null,
        ),
        gap(),
        ActionBar(
          'Power off',
          G.power,
          c.active ? () => c.smartPower(false) : null,
        ),
      ] else
        ActionBar(
          c.demo ? 'Put TV in standby' : 'Send power key',
          G.power,
          c.active ? () => c.press(RemoteKey.power) : null,
        ),
      gap(),
      ActionBar(
        'Wake television',
        G.signal,
        c.demo || c.current?.mac != null ? () => c.wake() : null,
        primary: true,
      ),
      if (!c.demo) ...[
        gap(),
        textLine(
          'Wake requires a saved MAC address, network standby on the TV and a router that can deliver unicast wake packets.',
        ),
      ],
    ],
  );
  Widget launcher() {
    final s = Skin.of(context);
    final choices = c.sortedApps;
    final available = choices
        .where((a) => a.reported || a.match(c.apps) != null)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'STREAMING',
          'App library',
          c.demo
              ? '${c.apps.length} simulated services on the ${c.shown.brand} demo television.'
              : c.active
              ? (c.shown.vizio
                    ? 'Open an app on the TV, then refresh here to add its verified shortcut.'
                    : '$available services confirmed by the television.')
              : 'Pair a television to verify which services it has installed.',
        ),
        Row(
          children: [
            Expanded(
              child: KeyTile(
                G.refresh,
                c.appsBusy ? 'Checking…' : 'Refresh apps',
                c.appsBusy ? null : () => c.refreshApps(),
                compact: true,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KeyTile(
                editApps ? G.check : G.edit,
                editApps ? 'Done' : 'Edit shortcuts',
                () => updateView(() => editApps = !editApps),
                compact: true,
                active: editApps,
              ),
            ),
          ],
        ),
        gap(14),
        if (editApps)
          cluster([
            for (final service in choices.take(appLimit))
              LineItem(
                G.apps,
                service.name,
                c.starred.contains(service.shortcutId) ? 'Favorite' : 'Library',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeyTile(
                      G.star,
                      'Favorite ${service.name}',
                      () {
                        c.starred.contains(service.shortcutId)
                            ? c.starred.remove(service.shortcutId)
                            : c.starred.add(service.shortcutId);
                        c.persist();
                      },
                      compact: true,
                      iconOnly: true,
                      active: c.starred.contains(service.shortcutId),
                    ),
                    KeyTile(
                      G.up,
                      'Move ${service.name} up',
                      choices.first.shortcutId == service.shortcutId
                          ? null
                          : () => c.moveAppUp(service),
                      compact: true,
                      iconOnly: true,
                    ),
                  ],
                ),
              ),
          ])
        else
          LayoutBuilder(
            builder: (context, b) {
              final columns = b.maxWidth > 435 ? 3 : 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final app in choices.take(appLimit))
                    SizedBox(
                      width: (b.maxWidth - (columns - 1) * 10) / columns - .04,
                      child: Builder(
                        builder: (ctx) {
                          final enabled = c.active && app.match(c.apps) != null;
                          return Press(
                            label: enabled
                                ? 'Launch ${app.name}'
                                : '${app.name}, unverified',
                            onTap: enabled ? () => c.launch(app) : null,
                            child: StreamTile(
                              accent: Color(app.color),
                              enabled: enabled,
                              child: Glass(
                                radius: 17,
                                padding: const EdgeInsets.all(13),
                                tint: enabled
                                    ? mix(s.well, Color(app.color), .09)
                                    : s.well,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: _ServiceMark(
                                              app,
                                              enabled: enabled,
                                            ),
                                          ),
                                        ),
                                        if (c.starred.contains(app.shortcutId))
                                          Glyph(G.star, size: 13, color: s.sub),
                                      ],
                                    ),
                                    gap(17),
                                    Text(
                                      app.name,
                                      style: type(
                                        15,
                                        s.text,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    gap(4),
                                    Text(
                                      c.demo
                                          ? (enabled
                                                ? 'Demo shortcut'
                                                : 'Unavailable in demo')
                                          : enabled
                                          ? 'Installed'
                                          : 'Unverified',
                                      style: type(11, enabled ? s.a : s.sub),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        if (choices.length > appLimit)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ActionBar(
              'Show more applications',
              G.down,
              () => updateView(() => appLimit += 24),
            ),
          ),
      ],
    );
  }
}

class _ServiceMark extends StatelessWidget {
  const _ServiceMark(this.service, {required this.enabled});
  final Service service;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context), c = enabled ? Color(service.color) : s.sub;
    if (service.name == 'YouTube')
      return Container(
        width: 32,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(6),
        ),
        child: CustomPaint(size: const Size(10, 10), painter: _PlayMark()),
      );
    if (service.name == 'Netflix')
      return Text(
        'N',
        style: TextStyle(
          fontFamily: 'Barlow Condensed',
          fontSize: 29,
          height: .89,
          fontWeight: FontWeight.w600,
          color: c,
        ),
      );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        service.mark,
        style: type(
          service.mark.length > 5 ? 17 : 21,
          c,
          weight: FontWeight.w800,
          spacing: -.9,
          height: 1.15,
        ),
      ),
    );
  }
}

class _PlayMark extends CustomPainter {
  @override
  void paint(Canvas c, Size size) {
    c.drawPath(
      Path()
        ..moveTo(2, 0)
        ..lineTo(10, 5)
        ..lineTo(2, 10)
        ..close(),
      Paint()..color = const Color(0xfffbfbfb),
    );
  }

  @override
  bool shouldRepaint(_PlayMark old) => false;
}
