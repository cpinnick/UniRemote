import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/engine/types.dart';

import 'fakes.dart';

void main() {
  test(
    'opens a version 1.0.0 television profile and its saved preferences',
    () async {
      final host = fixtureHost(20), id = 'secure@$host';
      final store = LocalMemory({
        'onboarded': true,
        'demo': false,
        'auto': false,
        'profiles': [
          {
            'host': host,
            'name': 'Den',
            'mode': 'secure',
            'model': 'Fixture TV',
          },
        ],
        'lastProfile': id,
        'theme': 6,
        'favorites': ['guide', 'back'],
      });
      final controller = RemoteController(VirtualProvider(), store);
      addTearDown(controller.dispose);
      await controller.init();
      expect(controller.saved.single.id, id);
      expect(controller.current?.name, 'Den');
      expect(controller.theme, 6);
      expect(controller.favorites, [RemoteKey.guide, RemoteKey.back]);
    },
  );
  TestWidgetsFlutterBinding.ensureInitialized();
  test('TV-reported services can be favorited and are available only in their live inventory', () async {
    final io = VirtualProvider(),
        store = LocalMemory(),
        c = RemoteController(io, store);
    addTearDown(c.dispose);
    await c.init();
    await c.setDemo(false);
    await c.pair(await c.prepare(Television(host: fixtureHost(61))));
    io.bus.add(
      const TvEvent(EventKind.apps, [
        InstalledApp('fixture.arts', 'Local Arts'),
      ]),
    );
    final service = c.sortedApps.firstWhere((s) => s.name == 'Local Arts');
    expect(service.match(c.apps)?.id, 'fixture.arts');
    c.starred.add(service.shortcutId);
    c.moveAppUp(service);
    await Future<void>.delayed(Duration.zero);
    expect(store.preferences['starred'], contains('app/fixture.arts'));
    expect(c.sortedApps.last.name, 'Samsung TV Plus');
    await c.disconnect();
    expect(c.sortedApps.any((s) => s.reported), false);
  });
  test(
    'programmed shortcuts preserve key order and stop across a disconnect',
    () async {
      final io = VirtualProvider(),
          store = LocalMemory(),
          c = RemoteController(io, store);
      addTearDown(c.dispose);
      await c.init();
      await c.setDemo(false);
      await c.pair(await c.prepare(Television(host: fixtureHost(60))));
      c.sequences['Cinema'] = [
        RemoteKey.home,
        RemoteKey.right,
        RemoteKey.select,
      ];
      c.persist();
      await c.runSequence('Cinema');
      expect(io.commands.map((v) => v.$1), [
        RemoteKey.home,
        RemoteKey.right,
        RemoteKey.select,
      ]);
      final next = c.runSequence('Cinema');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await c.disconnect();
      await next;
      expect(io.commands.length, 4);
      expect(io.commands.last.$1, RemoteKey.home);
      expect(store.preferences['sequences']['Cinema'], [
        'home',
        'right',
        'select',
      ]);
    },
  );
  test(
    'demo discovery, pairing, power, voice samples and controls stay offline',
    () async {
      final io = VirtualProvider(),
          store = LocalMemory(),
          c = RemoteController(io, store);
      addTearDown(c.dispose);
      await c.init();
      await c.setDemo(true);
      await c.discover();
      expect(c.found.map((v) => v.brand), ['Samsung', 'Vizio']);
      expect(await c.pair(await c.prepare(c.shown)), true);
      final initial = c.volume;
      await c.voice(demoPhrase: 'volume up');
      expect(c.volume, initial + 1);
      await c.press(RemoteKey.two);
      await c.press(RemoteKey.nine);
      expect(c.channel, 29);
      await c.press(RemoteKey.previous);
      expect(c.channel, 7);
      await c.launch(services.first);
      expect(c.demoActivity, 'Netflix');
      await c.press(RemoteKey.power);
      expect(c.active, false);
      await c.wake();
      expect(c.active, true);
      expect([
        store.networkCalls,
        store.browseCalls,
        store.voiceCalls,
        io.probes,
        io.scans,
        io.connections,
      ], everyElement(0));
      expect(io.commands, isEmpty);
    },
  );
  test('saved profiles, customization and deletion persist independently of secure credentials', () async {
    final store = LocalMemory(),
        io = VirtualProvider(),
        c = RemoteController(io, store);
    addTearDown(c.dispose);
    await c.init();
    await c.setDemo(false);
    c.setAutomatic(false);
    for (final ip in [fixtureHost(30), fixtureHost(31)]) {
      expect(await c.pair(await c.prepare(Television(host: ip))), true);
    }
    final selected = c.current!;
    c.editTv(selected, 'Bedroom', '02:11:22:33:44:55');
    c.theme = 4;
    c.order = 1;
    c.motion = .30;
    c.customAccent = 0xff81acff;
    c.favorites = [RemoteKey.guide, RemoteKey.back];
    c.persist();
    await Future<void>.delayed(Duration.zero);
    expect(store.preferences.toString(), isNot(contains('fixture-only')));
    expect(store.vault.length, 2);
    final other = RemoteController(VirtualProvider(), store);
    addTearDown(other.dispose);
    await other.init();
    expect(other.saved.length, 2);
    expect(other.current!.name, 'Bedroom');
    expect(other.current!.mac, '02:11:22:33:44:55');
    expect(other.theme, 4);
    expect(other.customAccent, 0xff81acff);
    expect(other.favorites, [RemoteKey.guide, RemoteKey.back]);
    await other.forget(selected);
    expect(other.saved.length, 1);
    expect(store.vault.length, 1);
    expect(store.vault.containsKey(selected.id), false);
  });
  test(
    'reconnection uses the pinned saved profile and never replays a key',
    () async {
      final io = VirtualProvider(),
          store = LocalMemory(),
          c = RemoteController(io, store);
      addTearDown(c.dispose);
      await c.init();
      await c.setDemo(false);
      await c.pair(await c.prepare(Television(host: fixtureHost(40))));
      await c.press(RemoteKey.mute);
      io.bus.add(const TvEvent(EventKind.lost));
      expect(c.session, Session.recovering);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(c.session, Session.online);
      expect(io.connections, 2);
      expect(io.commands, hasLength(1));
      store.onNetwork?.call(false);
      expect(c.active, false);
      store.onNetwork?.call(true);
      c.setAutomatic(false);
      await Future<void>.delayed(const Duration(milliseconds: 1050));
      expect(io.connections, 2);
      await c.disconnect();
      expect(c.session, Session.idle);
    },
  );
  test(
    'changed pins and denial do not silently replace a profile or fall back',
    () async {
      final io = VirtualProvider(),
          store = LocalMemory(),
          c = RemoteController(io, store);
      addTearDown(c.dispose);
      final tv = Television(host: fixtureHost(45));
      await c.init();
      await c.setDemo(false);
      await c.pair(await c.prepare(tv));
      expect(await c.pair(PairCandidate(tv, pin: 'replacement')), false);
      expect(io.connections, 1);
      expect(store.vault[tv.id]!.pin, 'fixture-pin');
      io.nextFailure = const TvFailure('Denied');
      expect(await c.pair(await c.prepare(tv)), false);
      expect(c.session, Session.idle);
      expect(c.notice, 'Denied');
    },
  );
}
