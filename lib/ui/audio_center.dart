part of 'shell.dart';

extension _AudioUI on _Shell {
  Future<String?> choose(String title, List<String> options) =>
      showCupertinoModalPopup<String>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          title: Text(title),
          actions: [
            for (final option in options)
              CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(ctx, option),
                child: Text(option),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
        ),
      );

  Future<void> addBar([PairCandidate? discovered]) async {
    if (c.demo) {
      go(View.audio);
      return;
    }
    if (opening) return;
    final host =
        discovered?.tv.host ??
        await ask(
          'Soundbar IP address',
          '192.168.x.x',
          length: 15,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
        );
    if (host == null || !mounted) return;
    final epoch = prepVersion;
    updateView(() => opening = true);
    try {
      final p = discovered ?? await c.audioNetwork.probe(host);
      if (!mounted || epoch != prepVersion || c.demo) return;
      if (!await confirm(
        'Connect to ' + p.tv.name + '?',
        host +
            ' · HTTPS ' +
            p.tv.port.toString() +
            '\nCertificate SHA-256\n' +
            (p.pin ?? ''),
        'Trust and connect',
      ))
        return;
      if (!mounted || epoch != prepVersion) return;
      if (await c.connectBar(p, trust: true)) {
        if (mounted) go(View.audio);
      } else {
        c.signal(c.audioStatus, error: true);
      }
    } catch (e) {
      c.signal(e.toString(), error: true);
    } finally {
      if (mounted && prepVersion == epoch) updateView(() => opening = false);
    }
  }

  Future<void> scanBle() async {
    final demo = c.demo, epoch = prepVersion;
    updateView(() => c.bleStatus = 'Searching for Vizio advertisements…');
    try {
      final rows = demo
          ? {'demo-ble': 'Simulated Vizio BLE soundbar'}
          : await DeviceBridge.channel.invokeMapMethod<String, String>(
                  'bleScan',
                ) ??
                {};
      if (!mounted || c.demo != demo || prepVersion != epoch) return;
      updateView(() {
        c.bluetoothBars
          ..clear()
          ..addAll(rows);
        c.bleStatus = rows.isEmpty
            ? 'No nearby Vizio BLE advertisements.'
            : 'Select a device to inspect its services.';
      });
    } catch (e) {
      if (mounted && prepVersion == epoch)
        updateView(
          () => c.bleStatus = e is PlatformException
              ? e.message ?? e.code
              : 'Bluetooth discovery requires iPhone.',
        );
    }
  }

  Future<void> inspectBle(String id) async {
    final demo = c.demo, epoch = prepVersion;
    try {
      final info = demo
          ? 'Simulated GATT service inventory.'
          : await DeviceBridge.channel.invokeMethod<String>('bleInspect', id);
      if (!mounted || c.demo != demo || prepVersion != epoch) return;
      updateView(
        () => c.bleStatus =
            'Service inspection complete. No verified iOS command profile.\n' +
            (info ?? ''),
      );
    } catch (e) {
      if (mounted && prepVersion == epoch)
        updateView(
          () => c.bleStatus = e is PlatformException
              ? e.message ?? e.code
              : e.toString(),
        );
    }
  }

  Widget soundbarList() {
    final lib = c.library;
    final bars = c.demo ? [demoBar] : lib.bars.values.toList()
      ..sort(
        (a, b) =>
            (lib.favorites.contains(b.host) ? 1 : 0) -
            (lib.favorites.contains(a.host) ? 1 : 0),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final b in bars)
          Glass(
            child: Column(
              children: [
                LineItem(
                  G.wave,
                  b.name,
                  (c.demo ? 'Simulated' : b.host) +
                      ' · ' +
                      (b.model.isEmpty ? 'Vizio SmartCast' : b.model),
                  tap: () async {
                    if (!c.demo) await c.reconnectBar(b.host);
                    if (mounted) go(View.audio);
                  },
                ),
                if (!c.demo)
                  Wrap(
                    spacing: 6,
                    children: [
                      KeyTile(
                        G.star,
                        'Favorite',
                        () {
                          if (!lib.favorites.remove(b.host))
                            lib.favorites.add(b.host);
                          c.persist();
                        },
                        compact: true,
                        active: lib.favorites.contains(b.host),
                      ),
                      KeyTile(G.edit, 'Rename', () async {
                        final name = await ask(
                          'Soundbar name',
                          b.name,
                          value: b.name,
                        );
                        if (name != null && name.isNotEmpty) {
                          lib.bars[b.host] = b.edit(name: name);
                          c.persist();
                        }
                      }, compact: true),
                      KeyTile(G.trash, 'Forget', () async {
                        if (await confirm(
                          'Forget soundbar?',
                          b.name + ' and its saved trust will be removed.',
                          'Forget',
                        )) {
                          await c.device.eraseSecret('audio@' + b.host);
                          lib.bars.remove(b.host);
                          if (lib.preferred == b.host) {
                            lib.preferred = '';
                            c.resetAudio();
                          }
                          c.persist();
                        }
                      }, compact: true),
                    ],
                  ),
              ],
            ),
          ),
        if (bars.isEmpty)
          textLine(
            'Pair a SmartCast soundbar by Wi-Fi or choose TV-mediated audio in Home Theater.',
          ),
      ],
    );
  }

  Widget audioCenter() {
    final skin = Skin.of(context),
        bar = c.bar,
        values = c.audioValues,
        ready = c.barReady && !c.audioBusy,
        volume = values['volume'];
    final layout = speakerLayout(bar?.model ?? '');
    final advanced = values.values
        .where(
          (r) =>
              !['@input', '@power', 'volume', 'mute'].contains(r.id) &&
              !isPreset(r),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          c.demo ? 'SIMULATED  /  SPATIAL AUDIO' : 'LOCAL  /  SPATIAL AUDIO',
          'Audio Command Center',
        ),
        Glass(
          padding: EdgeInsets.zero,
          radius: 22,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 14, 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            caps(
                              c.demo ? 'VIZIO  /  DEMO' : 'VIZIO  /  SMARTCAST',
                              skin.a,
                            ),
                            gap(4),
                            Text(
                              bar?.name ?? 'Soundbar offline',
                              style: type(
                                22,
                                skin.text,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      caps(layout ?? 'ARRAY', skin.a),
                    ],
                  ),
                ),
                Soundstage(
                  layout: layout,
                  focus: c.audioHighlight,
                  online: c.barReady,
                  revision: c.noticeId,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 12,
                  ),
                  child: Row(
                    children: [
                      Glyph(
                        c.barReady ? G.link : G.alert,
                        size: 12,
                        color: skin.a,
                      ),
                      gap(0),
                      Expanded(
                        child: Text(
                          '  ' + c.audioStatus,
                          style: type(11, skin.sub),
                        ),
                      ),
                      caps('LAYOUT ANIMATION', skin.sub, size: 8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!c.barReady) ...[
          gap(),
          ActionBar(
            'Find soundbar',
            G.scan,
            () => go(View.discover),
            primary: true,
          ),
          if (bar != null)
            ActionBar('Reconnect soundbar', G.refresh, () => c.reconnectBar()),
        ],
        if (c.barReady) ...[
          SectionHead(
            'Master volume',
            action: volume?.value.toString() ?? 'Relative control',
          ),
          Glass(
            child: Column(
              children: [
                if (volume?.numeric == true && volume!.writable)
                  AudioFader(
                    key: ValueKey('master-' + (bar?.host ?? '')),
                    row: volume,
                    enabled: ready,
                    commit: (v) {
                      c.feedback();
                      c.adjust('volume', v);
                    },
                  ),
                Row(
                  children: [
                    for (final entry in [
                      (G.minus, 'Quieter', AudioKey.quieter),
                      (G.mute, 'Mute', AudioKey.toggleMute),
                      (G.plus, 'Louder', AudioKey.louder),
                    ])
                      Expanded(
                        child: KeyTile(
                          entry.$1,
                          entry.$2,
                          ready
                              ? () {
                                  c.feedback();
                                  c.audioKey(entry.$3);
                                }
                              : null,
                          compact: true,
                          active:
                              entry.$1 == G.mute &&
                              ['on', '1', 'true'].contains(
                                values['mute']?.value.toString().toLowerCase(),
                              ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (values['@input'] case final AudioSetting input)
            LineItem(
              G.source,
              'Input',
              input.value.toString(),
              tap: ready && input.writable
                  ? () async {
                      final v = await choose('Soundbar input', input.choices);
                      if (v != null) await c.adjust('@input', v);
                    }
                  : null,
            ),
          SectionHead('Sound modes'),
          for (final row in values.values.where(isPreset))
            settingRow(row, ready),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final p in c.profilesForBar.keys)
                KeyTile(
                  G.play,
                  p,
                  ready ? () => c.applyProfile(p) : null,
                  compact: true,
                ),
              KeyTile(
                G.plus,
                'Save profile',
                ready
                    ? () async {
                        final name = await ask(
                          'Save audio profile',
                          'Cinema Experience',
                        );
                        if (name != null) c.saveProfile(name);
                      }
                    : null,
                compact: true,
              ),
            ],
          ),
          gap(),
          ActionBar(
            audioExpanded ? 'Close advanced audio' : 'Advanced audio',
            G.sliders,
            () => updateView(() => audioExpanded = !audioExpanded),
          ),
          if (skin.motion == 0)
            Column(
              children: [
                if (audioExpanded)
                  for (final row in advanced) settingRow(row, ready),
              ],
            )
          else
            AnimatedSize(
              duration: skin.time(260),
              alignment: Alignment.topCenter,
              child: audioExpanded
                  ? Column(
                      children: [
                        for (final row in advanced) settingRow(row, ready),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          SectionHead(
            'Soundbar power',
            action: values['@power']?.value.toString(),
          ),
          Row(
            children: [
              Expanded(
                child: KeyTile(
                  G.power,
                  'Power on',
                  ready ? () => c.audioKey(AudioKey.powerOn) : null,
                ),
              ),
              gap(),
              Expanded(
                child: KeyTile(
                  G.power,
                  'Standby',
                  ready ? () => c.audioKey(AudioKey.powerOff) : null,
                ),
              ),
            ],
          ),
          if (c.audioLog.isNotEmpty) ...[
            SectionHead(c.demo ? 'Simulated results' : 'Command results'),
            for (final line in c.audioLog) textLine(line),
          ],
        ],
        gap(),
        ActionBar('Home Theater', G.home, () => go(View.theater)),
        gap(),
        ActionBar('Manage soundbars', G.settings, () => go(View.devices)),
      ],
    );
  }

  bool isPreset(AudioSetting r) =>
      r.choices.isNotEmpty &&
      (r.id.toLowerCase().contains('eq') ||
          r.choices.any(
            (s) =>
                ['movie', 'music', 'game', 'direct'].contains(s.toLowerCase()),
          ));
  Widget settingRow(AudioSetting row, bool ready) {
    final s = Skin.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Glass(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    row.label,
                    style: type(15, s.text, weight: FontWeight.w700),
                  ),
                ),
                Text(row.value.toString(), style: type(14, s.a)),
              ],
            ),
            if (row.writable && row.numeric)
              AudioFader(
                key: ValueKey(row.id),
                row: row,
                enabled: ready,
                commit: (v) {
                  c.feedback();
                  c.adjust(row.id, v);
                },
              ),
            if (row.writable && row.choices.isNotEmpty) ...[
              gap(8),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final v in row.choices)
                    KeyTile(
                      isPreset(row) ? G.wave : G.check,
                      v,
                      ready ? () => c.adjust(row.id, v) : null,
                      active: v == row.value,
                      compact: true,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class AudioFader extends StatefulWidget {
  const AudioFader({
    super.key,
    required this.row,
    required this.enabled,
    required this.commit,
  });
  final AudioSetting row;
  final bool enabled;
  final ValueChanged<int> commit;
  @override
  State<AudioFader> createState() => _FaderState();
}

class _FaderState extends State<AudioFader> {
  double? dragging;
  @override
  Widget build(BuildContext context) {
    final r = widget.row,
        s = Skin.of(context),
        lo = r.min!.toDouble(),
        hi = r.max!.toDouble();
    final value = (dragging ?? (r.value as int).toDouble()).clamp(lo, hi);
    final fraction = (value - lo) / (hi - lo);
    return Semantics(
      label: r.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 9, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 29; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: s.time(120),
                      height: i % 7 == 0 ? 7 : 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(1),
                        color: i / 28 < fraction ? s.a : s.line,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          CupertinoSlider(
            value: value,
            min: lo,
            max: hi,
            divisions: ((hi - lo) / r.step).floor().clamp(1, 1000),
            activeColor: s.a,
            onChanged: widget.enabled
                ? (v) => setState(() => dragging = v)
                : null,
            onChangeEnd: (v) {
              setState(() => dragging = null);
              widget.commit(
                (lo + ((v - lo) / r.step).round() * r.step).round(),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(lo.round().toString(), style: type(10, s.sub)),
              if (dragging != null)
                Text(value.round().toString(), style: type(10, s.a)),
              Text(hi.round().toString(), style: type(10, s.sub)),
            ],
          ),
        ],
      ),
    );
  }
}
