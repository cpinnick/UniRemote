part of 'shell.dart';

extension _TheaterUI on _Shell {
  Future<void> createRoom() async {
    final tvs = c.demo ? c.demoTvs : c.saved,
        bars = c.demo ? [demoBar] : c.library.bars.values.toList();
    if (tvs.isEmpty) {
      c.signal('Save a television first.', error: true);
      return;
    }
    final name = await ask('Name this home theater', 'Living room');
    if (name == null || name.isEmpty || !mounted) return;
    if (c.library.rooms.containsKey(name)) {
      c.signal('Choose a unique room name.', error: true);
      return;
    }
    String display(Television tv) => tv.name + ' · ' + tv.host;
    final tvChoice = await choose(
      'Linked television',
      tvs.map(display).toList(),
    );
    if (tvChoice == null || !mounted) return;
    final audioChoice = await choose('Linked soundbar', [
      'TV-connected audio only',
      ...bars.map(display),
    ]);
    if (audioChoice == null || !mounted) return;
    final bar = bars.where((b) => display(b) == audioChoice).firstOrNull;
    final routes = VolumeRoute.values.where(
      (v) => v != VolumeRoute.direct || bar != null,
    );
    final route = await choose(
      'Volume destination',
      routes.map((v) => v.label).toList(),
    );
    if (route == null) return;
    final room = TheaterRoom(
      name,
      tvs.firstWhere((v) => display(v) == tvChoice).id,
      bar?.host ?? '',
      routes.firstWhere((v) => v.label == route),
    );
    c.library.rooms[name] = room;
    c.persist();
    await c.selectRoom(room);
  }

  Future<void> editScene(TheaterRoom room, [String? existing]) async {
    final name = existing ?? await ask('Scene name', 'Movie Night');
    if (name == null || name.isEmpty || !mounted) return;
    final values = Map<String, String>.of(room.scenes[name] ?? {});
    final tv = c.shown;
    final tvInputs = tv.vizio || c.demo
        ? c.inputNames
        : [
            for (final k in [
              RemoteKey.hdmi1,
              RemoteKey.hdmi2,
              RemoteKey.hdmi3,
              RemoteKey.hdmi4,
            ])
              k.label,
          ];
    final linked = room.bar == c.bar?.host && c.barReady;
    final fields = <String, (String, List<String>)>{
      'tv': (
        'TV power',
        [
          if (c.demo || tv.vizio || tv.mac != null) 'On',
          if (c.demo || tv.vizio) 'Off',
        ],
      ),
      if (linked) 'bar': ('Soundbar power', ['On', 'Off']),
      'tvInput': ('TV input', tvInputs),
      if (linked)
        'input': ('Soundbar input', c.audioValues['@input']?.choices ?? []),
      if (linked) 'profile': ('Audio profile', c.profilesForBar.keys.toList()),
    };
    while (mounted) {
      final labels = {
        for (final f in fields.entries)
          if (f.value.$2.isNotEmpty)
            f.key: f.value.$1 + ' · ' + (values[f.key] ?? 'Skip'),
      };
      final selection = await choose(name, [...labels.values, 'Save scene']);
      if (selection == null || !mounted) return;
      if (selection == 'Save scene') {
        if (values.isEmpty) {
          c.signal('Choose at least one scene action.', error: true);
          return;
        }
        room.scenes[name] = values;
        c.persist();
        return;
      }
      final key = labels.entries.firstWhere((e) => e.value == selection).key;
      final v = await choose(fields[key]!.$1, ['Skip', ...fields[key]!.$2]);
      if (v == 'Skip') {
        values.remove(key);
      } else if (v != null) {
        values[key] = v;
      }
    }
  }

  Widget theater() {
    final s = Skin.of(context), lib = c.library, room = c.activeRoom;
    final linked = room != null && room.bar == c.bar?.host && c.barReady;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          c.demo ? 'SIMULATED  /  HOME CINEMA' : 'ROOM CONTROL',
          'Home Theater',
        ),
        if (lib.rooms.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              for (final r in lib.rooms.values)
                KeyTile(
                  G.home,
                  r.name,
                  c.sceneBusy ? null : () => c.selectRoom(r),
                  compact: true,
                  active: r == room,
                ),
            ],
          ),
        if (room == null) ...[
          gap(),
          textLine('Choose a room or link a television and its sound system.'),
        ],
        if (room != null) ...[
          gap(),
          Glass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                caps('LINKED ROOM', s.a),
                gap(4),
                Text(
                  room.name,
                  style: type(26, s.text, weight: FontWeight.w700),
                ),
                gap(9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Soundstage(
                        layout: linked
                            ? speakerLayout(c.bar?.model ?? '')
                            : null,
                        focus: c.audioHighlight,
                        online: linked,
                        revision: c.noticeId,
                      ),
                      Container(
                        width: 110,
                        height: 51,
                        margin: const EdgeInsets.only(top: 7),
                        padding: const EdgeInsets.all(2.2),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [s.sub, s.well, s.sub],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: c.active
                              ? Image.asset(
                                  'assets/signal.webp',
                                  fit: BoxFit.cover,
                                  excludeFromSemantics: true,
                                )
                              : ColoredBox(color: s.well),
                        ),
                      ),
                    ],
                  ),
                ),
                LineItem(
                  G.tv,
                  c.shown.name,
                  c.demo
                      ? 'Simulated TV'
                      : c.active
                      ? 'TV connected'
                      : 'TV offline',
                  tap: () => go(View.remote),
                ),
                LineItem(
                  G.wave,
                  room.bar.isEmpty
                      ? 'TV-connected sound system'
                      : (c.demo
                            ? demoBar.name
                            : lib.bars[room.bar]?.name ??
                                  'Unavailable soundbar'),
                  room.bar.isEmpty
                      ? 'Forwarding depends on TV CEC settings'
                      : linked
                      ? c.audioStatus
                      : 'Soundbar offline',
                  tap: () => go(View.audio),
                ),
              ],
            ),
          ),
          SectionHead('Volume destination'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in VolumeRoute.values.where(
                (r) => r != VolumeRoute.direct || room.bar.isNotEmpty,
              ))
                KeyTile(
                  r == VolumeRoute.direct ? G.wave : G.tv,
                  r.label,
                  () {
                    room.route = r;
                    c.persist();
                  },
                  compact: true,
                  active: r == room.route,
                ),
            ],
          ),
          if (room.route == VolumeRoute.cec)
            textLine(
              'One command goes to the TV. Its existing HDMI-CEC settings determine whether the soundbar responds.',
            ),
          gap(),
          Row(
            children: [
              for (final key in [
                RemoteKey.volumeDown,
                RemoteKey.mute,
                RemoteKey.volumeUp,
              ])
                Expanded(
                  child: KeyTile(
                    key == RemoteKey.mute
                        ? G.mute
                        : key == RemoteKey.volumeUp
                        ? G.plus
                        : G.minus,
                    key.label,
                    () => c.press(key),
                    compact: true,
                  ),
                ),
            ],
          ),
          SectionHead('Power'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (c.demo || c.shown.vizio)
                for (final on in [true, false])
                  KeyTile(
                    G.tv,
                    on ? 'TV on' : 'TV off',
                    () => c.smartPower(on),
                    compact: true,
                  )
              else
                KeyTile(
                  G.tv,
                  'TV power',
                  () => c.press(RemoteKey.power),
                  compact: true,
                ),
              if (linked)
                for (final on in [true, false])
                  KeyTile(
                    G.wave,
                    on ? 'Bar on' : 'Bar off',
                    () => c.audioKey(on ? AudioKey.powerOn : AudioKey.powerOff),
                    compact: true,
                  ),
              if (linked && (c.demo || c.shown.vizio))
                for (final on in [true, false])
                  KeyTile(
                    G.power,
                    on ? 'Both on' : 'Both off',
                    c.sceneBusy
                        ? null
                        : () => c.scene({
                            'tv': on ? 'On' : 'Off',
                            'bar': on ? 'On' : 'Off',
                          }),
                    compact: true,
                  ),
            ],
          ),
          SectionHead(
            'Scenes',
            action: 'New scene',
            tap: () => editScene(room),
          ),
          for (final entry in room.scenes.entries)
            Glass(
              child: Row(
                children: [
                  Expanded(
                    child: LineItem(
                      G.play,
                      entry.key,
                      entry.value.values.join(' · '),
                      tap: c.sceneBusy ? null : () => c.scene(entry.value),
                    ),
                  ),
                  KeyTile(
                    G.edit,
                    'Edit ' + entry.key,
                    () => editScene(room, entry.key),
                    compact: true,
                    iconOnly: true,
                  ),
                ],
              ),
            ),
          if (c.audioLog.isNotEmpty) ...[
            SectionHead(c.demo ? 'Simulated results' : 'Command results'),
            for (final line in c.audioLog) textLine(line),
          ],
        ],
        gap(),
        ActionBar('Add room', G.plus, createRoom),
        gap(),
        ActionBar('Audio Command Center', G.wave, () => go(View.audio)),
      ],
    );
  }
}
