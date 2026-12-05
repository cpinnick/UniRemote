part of 'shell.dart';

extension _Studio on _Shell {
  Widget studio() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('PERSONALIZATION', 'Remote studio'),
        Press(
          label: 'Customize theme',
          onTap: () => go(View.themes),
          child: Glass(
            tint: mix(s.face, s.a, .12),
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      caps('ACTIVE FINISH', s.a),
                      gap(9),
                      Text(
                        themeNames[c.theme],
                        style: type(
                          25,
                          s.text,
                          weight: FontWeight.w700,
                          spacing: -1,
                        ),
                      ),
                      gap(7),
                      textLine('Theme and accent lighting'),
                    ],
                  ),
                ),
                SizedBox(
                  width: 73,
                  height: 73,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: s.a.withValues(alpha: .75),
                        width: 2,
                      ),
                      gradient: RadialGradient(
                        center: const Alignment(-.6, -.6),
                        radius: 1.2,
                        colors: [
                          mix(s.a, s.text, .55),
                          s.a,
                          mix(s.a, s.well, .8),
                        ],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: s.a.withValues(alpha: .18 * s.glow),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SectionHead('Controls'),
        cluster([
          LineItem(
            G.sliders,
            'Remote layout',
            'Dashboard order and favorite keys',
            tap: () => go(View.layout),
          ),
          LineItem(
            G.apps,
            'App shortcuts',
            'Favorite and reorder streaming services',
            tap: () {
              editApps = true;
              go(View.apps);
            },
          ),
          LineItem(
            G.palette,
            'Theme & lighting',
            'Finishes, accent color and illumination',
            tap: () => go(View.themes),
          ),
        ]),
        SectionHead('Preferences'),
        cluster([
          LineItem(
            G.settings,
            'App settings',
            'Motion, haptics, reconnection and demo',
            tap: () => go(View.settings),
          ),
          LineItem(
            G.wave,
            'Diagnostics',
            'Inspect the local remote connection',
            tap: () => go(View.diagnostics),
          ),
        ]),
      ],
    );
  }

  Widget settingSwitch(
    String title,
    String subtitle,
    G icon,
    bool value,
    ValueChanged<bool> set,
  ) {
    return LineItem(
      icon,
      title,
      subtitle,
      trailing: CupertinoSwitch(
        value: value,
        activeTrackColor: Skin.of(context).a,
        onChanged: set,
      ),
    );
  }

  Widget slider(String name, double value, ValueChanged<double> change) {
    final s = Skin.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: type(15, s.text, weight: FontWeight.w600),
                ),
              ),
              Text('${(value * 100).round()}%', style: type(12, s.a)),
            ],
          ),
          Semantics(
            label: name,
            child: CupertinoSlider(
              value: value,
              activeColor: s.a,
              onChanged: change,
            ),
          ),
        ],
      ),
    );
  }

  Widget themes() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('APPEARANCE', 'Theme & lighting'),
        LayoutBuilder(
          builder: (context, b) => Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (var i = 0; i < themeNames.length; i++)
                SizedBox(
                  width: (b.maxWidth - 9) / 2 - .02,
                  child: Press(
                    label: themeNames[i],
                    onTap: () {
                      c.theme = i;
                      c.customAccent = null;
                      c.persist();
                    },
                    child: Glass(
                      radius: 16,
                      border: c.theme == i ? s.a : null,
                      padding: const EdgeInsets.all(13),
                      tint: i == 5
                          ? const Color(0xffe1e8f2)
                          : mix(const Color(0xff10141d), themeAccents[i], .10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      mix(
                                        themeAccents[i],
                                        const Color(0xffffffff),
                                        .38,
                                      ),
                                      themeAccents[i],
                                      mix(
                                        themeAccents[i],
                                        const Color(0xff090b13),
                                        .68,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (c.theme == i)
                                Glyph(
                                  G.check,
                                  size: 17,
                                  color: themeAccents[i],
                                ),
                            ],
                          ),
                          gap(13),
                          Text(
                            themeNames[i],
                            style: type(
                              14,
                              i == 5
                                  ? const Color(0xff1d2835)
                                  : const Color(0xffeff3fa),
                              weight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        SectionHead('Fine adjustment'),
        cluster([
          LineItem(
            G.palette,
            'Custom accent',
            c.customAccent == null
                ? 'Theme default'
                : '#${c.customAccent!.toRadixString(16).substring(2).toUpperCase()}',
            tap: () async {
              final hex = await ask('Custom accent', 'RRGGBB', length: 7);
              if (hex == null) return;
              final v = hex.replaceFirst('#', '');
              if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)) {
                c.signal('Enter a six-digit hex color.', error: true);
                return;
              }
              c.customAccent = 0xff000000 | int.parse(v, radix: 16);
              c.persist();
            },
          ),
          slider('Ambient lighting', c.glow, (v) {
            c.glow = v;
            c.persist();
          }),
        ]),
      ],
    );
  }

  Widget layout() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'CUSTOMIZATION',
          'Remote layout',
          'Choose the dashboard order and up to six favorite keys.',
        ),
        Row(
          children: [
            Expanded(
              child: KeyTile(
                G.remote,
                'Navigation first',
                () {
                  c.order = 0;
                  c.persist();
                },
                compact: true,
                active: c.order == 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: KeyTile(
                G.apps,
                'Apps first',
                () {
                  c.order = 1;
                  c.persist();
                },
                compact: true,
                active: c.order == 1,
              ),
            ),
          ],
        ),
        SectionHead('Favorite keys'),
        if (c.favorites.isNotEmpty)
          cluster([
            for (final k in c.favorites)
              LineItem(
                keyGlyph(k),
                k.label,
                '',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeyTile(
                      G.up,
                      'Move ${k.label} up',
                      c.favorites.first == k
                          ? null
                          : () {
                              final i = c.favorites.indexOf(k);
                              c.favorites.removeAt(i);
                              c.favorites.insert(i - 1, k);
                              c.persist();
                            },
                      compact: true,
                      iconOnly: true,
                    ),
                    KeyTile(
                      G.minus,
                      'Remove ${k.label}',
                      () {
                        c.favorites.remove(k);
                        c.persist();
                      },
                      compact: true,
                      iconOnly: true,
                    ),
                  ],
                ),
              ),
          ]),
        SectionHead(
          'Programmed shortcuts',
          action: 'Create',
          tap: () => showCupertinoModalPopup<void>(
            context: context,
            builder: (context) => SequenceEditor(c),
          ),
        ),
        if (c.sequences.isEmpty)
          textLine('Combine keys into a named one-touch control.')
        else
          cluster([
            for (final entry in c.sequences.entries)
              LineItem(
                G.spark,
                entry.key,
                entry.value.map((k) => k.label).join(' → '),
                tap: () => showCupertinoModalPopup<void>(
                  context: context,
                  builder: (context) => SequenceEditor(c, existing: entry.key),
                ),
              ),
          ]),
        SectionHead('Available keys'),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            for (final k in RemoteKey.values.where(
              (k) => !c.favorites.contains(k),
            ))
              KeyTile(
                keyGlyph(k),
                k.label,
                c.favorites.length >= 6
                    ? null
                    : () {
                        c.favorites.add(k);
                        c.persist();
                      },
                compact: true,
              ),
          ],
        ),
        gap(),
        caps('${c.favorites.length} OF 6 ASSIGNED', s.sub),
      ],
    );
  }

  Widget settings() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('PREFERENCES', 'App settings'),
        SectionHead('Motion & touch'),
        cluster([
          settingSwitch(
            'Reduced motion',
            'Also follows the iPhone accessibility setting.',
            G.moon,
            c.reduced,
            (v) {
              c.setMotion(v ? 'Reduced Motion' : 'Cinematic');
            },
          ),
          for (final name in motionNames.reversed)
            LineItem(
              G.spark,
              name,
              c.motionName == name ? 'Selected motion profile' : '',
              tap: () => c.setMotion(name),
              trailing: c.motionName == name
                  ? Glyph(G.check, color: Skin.of(context).a, size: 17)
                  : null,
            ),
          LineItem(
            G.play,
            'Replay startup',
            'Play the full introduction',
            tap: replayFilm,
          ),
          LineItem(
            G.gesture,
            'Haptic feedback',
            ['Off', 'Light', 'Firm'][c.haptics],
            tap: () {
              c.haptics = (c.haptics + 1) % 3;
              c.persist();
              c.feedback();
            },
          ),
        ]),
        SectionHead('Connection'),
        cluster([
          settingSwitch(
            'Auto reconnect',
            'Reconnect to the last trusted secure TV.',
            G.link,
            c.autoConnect,
            (v) {
              c.setAutomatic(v);
            },
          ),
          LineItem(
            G.tv,
            'Saved televisions',
            'Nicknames, wake addresses and pairing',
            tap: () => go(View.devices),
          ),
          LineItem(
            G.wave,
            'Connection diagnostics',
            'Check local network availability',
            tap: () => go(View.diagnostics),
          ),
        ]),
        SectionHead('Offline demo'),
        cluster([
          if (!c.realSupported)
            const LineItem(
              G.play,
              'Demonstration mode',
              'The browser preview uses a simulated television.',
            )
          else
            settingSwitch(
              'Demonstration mode',
              'Explore every control using a simulated TV.',
              G.play,
              c.demo,
              (v) async {
                await c.setDemo(v);
                if (mounted) go(v ? View.remote : View.devices, tab: true);
              },
            ),
        ]),
        SectionHead('About $appDisplayName'),
        cluster([
          const LineItem(
            G.lock,
            'Local and private',
            'Pairing credentials stay in the iPhone Keychain. The remote uses your home network.',
          ),
          LineItem(
            G.info,
            'Open-source licenses',
            'Flutter, Dart packages and bundled typefaces',
            tap: () {
              showCupertinoModalPopup<void>(
                context: context,
                builder: (context) => _Licenses(),
              );
            },
          ),
          const LineItem(
            G.remote,
            '$appDisplayName $appVersion',
            'Samsung and Vizio television remote for iPhone',
          ),
        ]),
      ],
    );
  }
}

class _Licenses extends StatefulWidget {
  @override
  State<_Licenses> createState() => _LicensesState();
}

class _LicensesState extends State<_Licenses> {
  late final Future<String> licenses = _load();
  Future<String> _load() async {
    final parts = <String>[];
    await for (final item in LicenseRegistry.licenses) {
      parts.add(
        '${item.packages.join(', ')}\n\n${item.paragraphs.map((p) => p.text).join('\n\n')}',
      );
    }
    for (final name in ['DMSans', 'BarlowCondensed']) {
      parts.add(await rootBundle.loadString('assets/fonts/$name-OFL.txt'));
    }
    for (final pkg in ['pyvizio', 'vizaio']) {
      parts.add(await rootBundle.loadString('licenses/' + pkg + '-MIT.txt'));
    }
    return parts.join('\n\n────────────\n\n');
  }

  @override
  Widget build(BuildContext context) {
    final s = Skin.of(context);
    return CupertinoPopupSurface(
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .7,
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ActionBar(
                  'Close licenses',
                  G.close,
                  () => Navigator.pop(context),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: FutureBuilder<String>(
                    future: licenses,
                    builder: (context, snapshot) => SingleChildScrollView(
                      child: Text(
                        snapshot.data ?? 'Loading licenses…',
                        style: type(12, s.sub, height: 1.45),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
