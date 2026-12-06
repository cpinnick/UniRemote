part of 'shell.dart';

extension _Devices on _Shell {
  String transport(LinkMode m) => switch (m) {
    LinkMode.smartcast => 'SmartCast · pinned HTTPS',
    LinkMode.secure => 'Secure WebSocket · 8002',
    LinkMode.plain => 'Local WebSocket · 8001',
    LinkMode.legacy => 'Classic remote · 55000',
  };
  Future<void> inspectTarget(Television tv) async {
    if (opening) return;
    final version = ++prepVersion;
    updateView(() {
      opening = true;
      pairMessage = '';
    });
    try {
      final target = await c.prepare(tv);
      if (!mounted || prepVersion != version) return;
      candidate = target;
      go(View.pair);
    } catch (e) {
      if (mounted && prepVersion == version)
        c.signal(
          e is TvFailure ? e.message : 'Could not identify this television.',
          error: true,
        );
    } finally {
      if (mounted && version == prepVersion) updateView(() => opening = false);
    }
  }

  Future<void> manual(LinkMode mode) async {
    final host = await ask(
      'TV IP address',
      '192.168.x.x',
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      length: 15,
    );
    if (host == null || !mounted) return;
    if (!isLocalHost(host)) {
      c.signal(
        'Enter a private IPv4 address from the television’s network settings.',
        error: true,
      );
      return;
    }
    await inspectTarget(Television(host: host, mode: mode));
  }

  Widget discovery() {
    final s = Skin.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'SIGNAL RADAR',
          'Find devices',
          c.demo
              ? 'Explore simulated televisions and a surround sound system.'
              : 'Turn the TV on and connect your iPhone to the same home network. Allow Local Network access when prompted.',
        ),
        Glass(
          child: Column(
            children: [
              Radar(
                active: c.scanning || opening,
                contacts:
                    c.found.length + c.nearbyBars.length + (c.demo ? 1 : 0),
              ),
              caps(
                opening
                    ? 'IDENTIFYING TELEVISION'
                    : c.scanning
                    ? 'SEARCHING NEARBY'
                    : c.demo
                    ? 'DEMO DISCOVERY'
                    : 'SEARCH COMPLETE',
                s.a,
              ),
            ],
          ),
        ),
        gap(12),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final label in [
              'All Devices',
              'Televisions',
              'Soundbars',
              'Samsung',
              'Vizio',
              'Wi-Fi',
              'Bluetooth',
            ])
              KeyTile(
                label == 'Bluetooth'
                    ? G.link
                    : label == 'Soundbars'
                    ? G.wave
                    : G.scan,
                label,
                () {
                  updateView(() => brandFilter = label);
                  if (label == 'Bluetooth') scanBle();
                },
                accessibilityLabel: "Filter " + label,
                active: brandFilter == label,
                compact: true,
              ),
          ],
        ),
        if (!['Televisions', 'Samsung'].contains(brandFilter)) ...[
          SectionHead(
            brandFilter == 'Bluetooth' ? 'Bluetooth LE' : 'Nearby soundbars',
          ),
          if (brandFilter != 'Bluetooth') ...[
            if (c.demo)
              LineItem(
                G.wave,
                'Cinema Array',
                'Simulated Vizio 5.1.2 · Wi-Fi',
                tap: () => go(View.audio),
              ),
            for (final p in c.nearbyBars.values)
              LineItem(
                G.wave,
                p.tv.name,
                p.tv.model + ' · ' + p.tv.host,
                tap: () => addBar(p),
              ),
            if (!c.demo)
              ActionBar(
                'Enter soundbar address',
                G.keyboard,
                opening ? null : () => addBar(),
              ),
          ],
          if (!['Wi-Fi'].contains(brandFilter)) ...[
            ActionBar('Scan Bluetooth', G.scan, scanBle),
            if (c.bleStatus.isNotEmpty) textLine(c.bleStatus),
            for (final item in c.bluetoothBars.entries)
              LineItem(
                G.link,
                item.value,
                'BLE advertisement · Inspect services',
                tap: () => inspectBle(item.key),
              ),
          ],
        ],
        if (!['Bluetooth', 'Soundbars'].contains(brandFilter)) ...[
          SectionHead(
            'Nearby televisions',
            action: 'Scan again',
            tap: c.scanning ? null : () => c.discover(),
          ),
          if (c.found.any(
            (tv) =>
                ['All Devices', 'Wi-Fi', 'Televisions'].contains(brandFilter) ||
                brandFilter == tv.brand,
          ))
            cluster([
              for (final tv in c.found.where(
                (v) =>
                    [
                      'All Devices',
                      'Wi-Fi',
                      'Televisions',
                    ].contains(brandFilter) ||
                    v.brand == brandFilter,
              ))
                TweenAnimationBuilder<double>(
                  key: ValueKey(tv.id),
                  tween: Tween(begin: 0, end: 1),
                  duration: s.time(340),
                  builder: (_, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                      offset: Offset(0, 9 * (1 - v)),
                      child: child,
                    ),
                  ),
                  child: LineItem(
                    G.tv,
                    tv.name,
                    c.demo ? 'Demo television' : '${tv.model}  ·  ${tv.host}',
                    trailing: brandBadge(tv),
                    tap: opening ? null : () => inspectTarget(tv),
                  ),
                ),
            ])
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: textLine(
                c.scanning ? 'Looking for compatible televisions…' : 'No compatible advertisements found. A TV can still be paired by its IP address.',
              ),
            ),
        ],
        if (c.demo) ...[
          SectionHead('Manual connection'),
          cluster([
            LineItem(
              G.keyboard,
              'Try manual entry',
              'Preview an IP address without connecting.',
              tap: () => manual(LinkMode.secure),
            ),
          ]),
        ] else ...[
          SectionHead('Manual connection'),
          cluster([
            LineItem(
              G.lock,
              'Vizio SmartCast address',
              'Automatic HTTPS detection · 7345 / 9000',
              tap: opening ? null : () => manual(LinkMode.smartcast),
            ),
            LineItem(
              G.lock,
              'Enter TV address',
              'Secure pairing on port 8002',
              tap: opening ? null : () => manual(LinkMode.secure),
            ),
            LineItem(
              G.link,
              'Older WebSocket TV',
              'Unencrypted port 8001 · trusted home networks only',
              tap: opening ? null : () => manual(LinkMode.plain),
            ),
            LineItem(
              G.remote,
              'Classic Samsung TV',
              'Pre-2014 models with remote approval on port 55000',
              tap: opening ? null : () => manual(LinkMode.legacy),
            ),
          ]),
        ],
        gap(14),
        textLine(
          c.demo ? 'The demo uses no network connection.' : 'Find the address in the TV’s Network Status or IP Settings. Some 2014–2015 PIN-based models use a different protocol.',
        ),
      ],
    );
  }

  Widget pairing() {
    final s = Skin.of(context), target = candidate;
    if (target == null) return textLine('Choose a television to pair.');
    if (target.tv.vizio)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title(
            c.demo ? 'OFFLINE DEMONSTRATION' : 'LOCAL AUTHORIZATION',
            'Pair with PIN',
          ),
          PinConsole(
            c,
            target,
            () => go(View.remote, tab: true),
            key: ValueKey(target.tv.id),
          ),
        ],
      );
    final pending = c.session == Session.approving;
    final details = c.demo ? 'Demo television' : target.tv.host;
    final pin = target.pin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'DEVICE APPROVAL',
          demoPairOk ? 'Television ready' : 'Pair television',
          c.demo ? 'This sequence simulates the television’s approval prompt.' : 'Confirm that this is your television, then select Allow on its screen.',
        ),
        Glass(
          child: Column(
            children: [
              Radar(active: pending || !demoPairOk, tv: true),
              gap(4),
              Text(
                target.tv.name,
                style: type(22, s.text, weight: FontWeight.w700),
              ),
              gap(4),
              textLine(details),
              gap(4),
            ],
          ),
        ),
        gap(),
        if (pin != null)
          Glass(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                caps('TV CERTIFICATE · SHA-256', s.a),
                gap(7),
                Text(
                  pin
                      .toUpperCase()
                      .replaceAllMapped(RegExp('.{4}'), (m) => '${m[0]} ')
                      .trim(),
                  style: type(12, s.sub, height: 1.5),
                ),
                gap(8),
                textLine(
                  'Continuing trusts this certificate for this TV. Future connections must match.',
                ),
              ],
            ),
          ),
        if (!c.demo && target.tv.mode != LinkMode.secure)
          textLine(
            'This older protocol is unencrypted. Use it only on a trusted network. The TV must approve this remote.',
          ),
        gap(14),
        if (pairMessage.isNotEmpty) ...[textLine(pairMessage), gap()],
        if (demoPairOk)
          ActionBar(
            'Open remote',
            G.remote,
            () => go(View.remote, tab: true),
            primary: true,
          )
        else
          ActionBar(
            pending
                ? 'Waiting for TV approval…'
                : c.demo
                ? 'Simulate TV approval'
                : pin != null
                ? 'Trust TV and request pairing'
                : 'Request TV approval',
            G.link,
            pending
                ? null
                : () async {
                    updateView(() => pairMessage = '');
                    final success = await c.pair(target);
                    if (!mounted || view != View.pair) return;
                    updateView(() {
                      demoPairOk = success;
                      pairMessage = success ? 'Pairing complete.' : c.notice;
                    });
                  },
            primary: !pending,
          ),
        if (c.demo && !demoPairOk && !pending) ...[
          gap(),
          ActionBar('Simulate denial', G.close, () {
            updateView(
              () => pairMessage =
                  'Demo TV denied the request. Try pairing again.',
            );
            c.signal('Demo approval denied.', error: true);
          }),
        ],
        if (pending) ...[gap(), ActionBar('Cancel pairing', G.close, back)],
      ],
    );
  }

  Future<void> editProfile(Television tv, {bool mac = false}) async {
    final value = await ask(
      mac ? 'Wake-on-LAN address' : 'Television nickname',
      mac ? 'XX:XX:XX:XX:XX:XX' : 'Living Room',
      value: mac ? (tv.mac ?? '') : tv.name,
      length: mac ? 17 : 48,
    );
    if (value == null) return;
    try {
      if (c.demo) {
        if (value.isEmpty && !mac) throw const TvFailure('Enter a nickname.');
        if (mac && value.isNotEmpty && cleanMac(value) == null)
          throw const TvFailure('Enter a valid MAC address.');
        if (mac) {
          if (tv.vizio) {
            c.demoVizioMac = cleanMac(value);
          } else {
            c.demoMac = cleanMac(value);
          }
        } else {
          if (tv.vizio) {
            c.demoVizioName = value;
          } else {
            c.demoName = value;
          }
        }
        c.persist();
      } else {
        c.editTv(tv, mac ? tv.name : value, mac ? value : tv.mac ?? '');
      }
    } catch (e) {
      c.signal(e.toString(), error: true);
    }
  }

  Future<void> openSaved(Television tv) async {
    if (c.active && c.shown.id == tv.id) {
      go(View.remote, tab: true);
      return;
    }
    if (c.demo) {
      if (await c.pair(PairCandidate(tv)) && mounted)
        go(View.remote, tab: true);
      return;
    }
    if (opening || c.session == Session.approving) return;
    final version = ++prepVersion;
    updateView(() => opening = true);
    try {
      final stored = await c.device.readSecret(tv.id);
      if (!mounted || version != prepVersion) return;
      if (tv.protected &&
          (stored.pin == null || (tv.vizio && stored.token == null))) {
        updateView(() => opening = false);
        await inspectTarget(tv);
        return;
      }
      if (await c.pair(PairCandidate(tv, pin: stored.pin)) &&
          mounted &&
          version == prepVersion)
        go(View.remote, tab: true);
      else if (mounted &&
          version == prepVersion &&
          tv.vizio &&
          c.session != Session.online) {
        updateView(() => opening = false);
        await inspectTarget(tv);
      }
    } catch (e) {
      if (mounted && version == prepVersion)
        c.signal(
          'Could not open the saved pairing. Unlock the iPhone and try again.',
          error: true,
        );
    } finally {
      if (mounted && version == prepVersion) updateView(() => opening = false);
    }
  }

  Widget brandBadge(Television tv) {
    final s = Skin.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: s.a.withValues(alpha: .32)),
        color: s.a.withValues(alpha: .07),
      ),
      child: caps(tv.brand.toUpperCase(), s.a, size: 9),
    );
  }

  Widget profile(Television tv) {
    final s = Skin.of(context);
    return Glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: s.a.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Glyph(G.tv, color: s.a),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tv.name,
                      style: type(17, s.text, weight: FontWeight.w700),
                    ),
                    gap(3),
                    textLine(
                      c.demo
                          ? tv.model + ' · Demo'
                          : (tv.model.isEmpty ? tv.host : tv.model),
                    ),
                  ],
                ),
              ),
              KeyTile(
                G.edit,
                tv.vizio ? 'Rename Vizio television' : 'Rename television',
                () => editProfile(tv),
                compact: true,
                iconOnly: true,
              ),
            ],
          ),
          gap(10),
          Row(
            children: [
              brandBadge(tv),
              const SizedBox(width: 8),
              Expanded(
                child: textLine(c.demo ? 'Demo profile' : transport(tv.mode)),
              ),
              KeyTile(
                G.star,
                c.favoriteTvs.contains(tv.id)
                    ? 'Remove favorite TV'
                    : 'Favorite TV',
                () => c.favoriteTv(tv),
                iconOnly: true,
                compact: true,
              ),
            ],
          ),
          gap(9),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              KeyTile(
                G.link,
                c.active && c.shown.id == tv.id ? 'Open remote' : 'Connect',
                opening ? null : () => openSaved(tv),
                compact: true,
              ),
              KeyTile(
                G.signal,
                'Wake',
                c.demo || tv.mac != null ? () => c.wake(tv) : null,
                compact: true,
              ),
              KeyTile(
                G.edit,
                'Wake address',
                () => editProfile(tv, mac: true),
                compact: true,
              ),
              KeyTile(G.trash, 'Forget', () async {
                if (await confirm(
                  'Forget this TV?',
                  'Remove its saved profile and pairing credentials from this device.',
                  'Forget',
                )) {
                  if (c.demo) {
                    if (tv.vizio) {
                      c.demoVizioSaved = false;
                    } else {
                      c.demoSaved = false;
                    }
                    if (c.shown.id == tv.id) c.demoPower = false;
                    c.persist();
                  } else {
                    await c.forget(tv);
                  }
                }
              }, compact: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget devices() {
    final list = [...(c.demo ? c.demoTvs : c.saved)]
      ..sort(
        (a, b) =>
            (c.favoriteTvs.contains(b.id) ? 1 : 0) -
            (c.favoriteTvs.contains(a.id) ? 1 : 0),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title(
          'CONNECTIONS',
          'Devices',
          c.demo
              ? 'Manage the simulated televisions or switch to your home network.'
              : 'Select a saved television or pair a nearby Samsung or Vizio TV.',
        ),
        ActionBar(
          c.demo ? 'Run demo discovery' : 'Find a television',
          G.scan,
          () => go(View.discover),
          primary: true,
        ),
        SectionHead('Soundbars'),
        soundbarList(),
        ActionBar('Home Theater', G.home, () => go(View.theater)),
        SectionHead('Saved televisions'),
        if (list.isEmpty) textLine('Paired televisions will appear here.'),
        for (final tv in list) ...[profile(tv), gap()],
        cluster([
          LineItem(
            G.wave,
            'Connection diagnostics',
            'Network, identity and control capabilities',
            tap: () => go(View.diagnostics),
          ),
          if (c.demo && !c.realSupported)
            const LineItem(
              G.link,
              'Real television pairing',
              'Available in the iPhone app.',
            )
          else if (c.demo)
            LineItem(
              G.link,
              'Connect a real TV',
              'Leave offline demo and search your network',
              tap: () async {
                await c.setDemo(false);
                if (mounted) go(View.discover, tab: true);
              },
            )
          else if (c.active)
            LineItem(
              G.close,
              'Disconnect',
              'Keep the saved profile for next time',
              tap: () => c.disconnect(),
            ),
        ]),
      ],
    );
  }

  Widget diagnostics() {
    final tv = c.shown;
    final state = c.demo
        ? 'Simulated'
        : switch (c.session) {
            Session.idle => 'Offline',
            Session.approving => 'Awaiting TV approval',
            Session.online => 'Approved',
            Session.recovering => 'Reconnecting',
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('CONNECTION', 'Diagnostics'),
        cluster([
          LineItem(
            G.signal,
            'Local network',
            c.demo
                ? 'Offline demonstration'
                : c.lan
                ? 'Wi-Fi or Ethernet available'
                : 'No local interface detected',
          ),
          LineItem(G.link, 'Remote session', state),
          LineItem(
            G.tv,
            'Manufacturer',
            c.demo || c.current != null ? tv.brand : 'Choose a television',
          ),
          if (tv.vizio)
            LineItem(
              G.lock,
              'SmartCast endpoint',
              c.demo ? 'Simulated HTTPS' : tv.port.toString() + ' · pinned TLS',
            ),
          LineItem(G.tv, 'Model', tv.model.isEmpty ? 'Not reported' : tv.model),
          LineItem(
            G.info,
            'Firmware',
            tv.firmware.isEmpty
                ? 'Not reported by the television'
                : tv.firmware,
          ),
          LineItem(
            G.lock,
            'Transport',
            c.demo
                ? 'In-memory simulation'
                : c.current == null
                ? 'No television selected'
                : transport(tv.mode),
          ),
          LineItem(
            G.keyboard,
            'Text input',
            c.textReady
                ? (tv.vizio
                      ? 'ASCII key entry · focus a field on the TV'
                      : 'TV text field available')
                : 'Waiting for a compatible TV text field',
          ),
          LineItem(
            G.apps,
            'Streaming services',
            c.demo
                ? '${c.apps.length} simulated'
                : '${c.installed.length} app records reported',
          ),
          LineItem(
            G.signal,
            'Wake-on-LAN',
            c.demo
                ? 'Simulated'
                : tv.mac == null
                ? 'MAC address needed'
                : 'Unicast to saved TV address',
          ),
          LineItem(
            G.remote,
            'Key response',
            c.demo
                ? 'Simulated'
                : c.current?.mode == LinkMode.legacy
                ? 'Classic acknowledgement'
                : tv.vizio
                ? 'SmartCast acknowledgement and reported state'
                : 'WebSocket keys do not report the final TV state',
          ),
        ]),
        gap(),
        ActionBar('Run connection check', G.refresh, () async {
          if (c.demo) {
            c.signal('Demo diagnostics completed locally.');
            return;
          }
          await c.checkNetwork();
          if (!c.lan) {
            c.signal('No local Wi-Fi or Ethernet connection.', error: true);
            return;
          }
          if (c.current == null) {
            c.signal(
              'Network available. Pair a television to check its address.',
            );
            return;
          }
          if (c.current!.protected) {
            try {
              final target = await c.prepare(c.current!);
              final cred = await c.device.readSecret(target.tv.id);
              if (cred.pin != target.pin) {
                c.signal(
                  'Certificate mismatch. Verify the television.',
                  error: true,
                );
              } else {
                c.signal(
                  'Secure TV port reachable. Saved certificate matches.',
                );
              }
            } catch (e) {
              c.signal(e.toString(), error: true);
            }
          } else {
            final identified = await c.provider.identify(c.current!.host);
            c.signal(
              identified != null
                  ? 'Samsung device identity confirmed.'
                  : c.active
                  ? 'Active approved remote session.'
                  : 'The TV did not report an identity on port 8001.',
            );
          }
        }),
        gap(),
        textLine(
          'If pairing stalls, turn on the TV, allow Local Network in iPhone Settings and check the television’s pairing prompt.',
        ),
      ],
    );
  }
}
