import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/audio/library.dart';
import 'package:kriskontroller/audio/protocol.dart';
import 'package:kriskontroller/engine/types.dart';
import 'package:kriskontroller/engine/vizio.dart';

import 'fakes.dart';
import 'protocol_test.dart' show certificate;

void main() {
  test('SmartCast audio identification, TLS pinning, token-free reads, keys, native menu ranges and verified readback', () async {
    final temp = await Directory.systemTemp.createTemp('kris-audio');
    addTearDown(() => temp.delete(recursive: true));
    final cert = await certificate(temp, 'audio');
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      cert,
    );
    addTearDown(() => server.close(force: true));
    var level = 17,
        bass = -2,
        input = 'HDMI ARC',
        silent = false,
        requireAuth = false;
    final keys = <Map>[], writes = <String>[];
    server.listen((req) async {
      expect(req.headers.value('AUTH'), isNull);
      final path = req.uri.path;
      var result = 'SUCCESS';
      final body = req.method == 'PUT'
          ? jsonDecode(await utf8.decoder.bind(req).join()) as Map
          : {};
      if (req.method == 'PUT') writes.add(path);
      final values = <Map>[
        {'CNAME': 'volume', 'NAME': 'Volume', 'VALUE': level, 'HASHVAL': 7},
        {'CNAME': 'bass', 'NAME': 'Bass', 'VALUE': bass, 'HASHVAL': 9},
        {'CNAME': 'format', 'NAME': 'Format', 'VALUE': 'PCM'},
        {
          'CNAME': 'hidden',
          'VALUE': 1,
          'HASHVAL': 3,
          'ENABLED': false,
          'MINIMUM': 0,
          'MAXIMUM': 3,
        },
      ];
      List<Map> rows = [];
      if (requireAuth) {
        result = 'AUTH_REQUIRED';
      } else if (path == VizioProvider.infoPath) {
        rows = [
          {
            'CNAME': 'deviceinfo',
            'VALUE': {
              'NAME': 'Theater',
              'SYSTEM_INFO': {'MODEL_NAME': 'SB36512-F6'},
            },
          },
        ];
      } else if (path == '$audioRoot/audio') {
        rows = values;
      } else if (path == '$optionsRoot/audio') {
        rows = [
          {'CNAME': 'bass', 'MINIMUM': -5, 'MAXIMUM': 5},
          {'CNAME': 'volume', 'MINIMUM': 0, 'MAXIMUM': 31},
        ];
      } else if (path == '$audioRoot/audio/volume') {
        rows = [values.first];
      } else if (path == '$audioRoot/audio/bass') {
        if (body.isNotEmpty) {
          expect(body['HASHVAL'], 9);
          expect(body['REQUEST'], 'MODIFY');
          if (!silent) bass = body['VALUE'];
        }
        rows = [values[1]];
      } else if (path.endsWith('/input/current_input')) {
        if (body.isNotEmpty) {
          expect(body['HASHVAL'], 22);
          input = body['VALUE'];
        }
        rows = [
          {'CNAME': 'current_input', 'VALUE': input, 'HASHVAL': 22},
        ];
      } else if (path == '$audioRoot/input') {
        rows = [
          {'CNAME': 'arc', 'NAME': 'HDMI ARC'},
          {'CNAME': 'opt', 'NAME': 'Optical'},
        ];
      } else if (path == '/key_command/') {
        final key = body['KEYLIST'].single as Map;
        keys.add(key);
        if (key['CODESET'] == 5 && key['CODE'] == 1) level++;
      } else {
        result = 'URI_NOT_FOUND';
      }
      req.response.write(
        jsonEncode({
          'Status': {'Result': result},
          'Items': rows,
        }),
      );
      await req.response.close();
    }, onError: (Object _) {});
    final driver = VizioAudioNetwork(
      transport: VizioProvider(ports: [server.port], testLoopback: true),
    );
    final peer = await driver.probe('127.0.0.1');
    expect(peer.tv.model, 'SB36512-F6');
    expect(peer.pin, hasLength(64));
    expect(writes, isEmpty);
    await expectLater(
      driver.probe('127.0.0.1', pin: 'different'),
      throwsA(isA<TvFailure>()),
    );
    final audio = driver.open(peer), values = await audio.read();
    expect(values['bass']!.value, -2);
    expect(values['hidden']!.writable, false);
    expect(values['format']!.writable, false);
    await expectLater(audio.set('bass', 8), throwsA(isA<TvFailure>()));
    expect(writes, isEmpty);
    await audio.set('bass', 4);
    expect(bass, 4);
    await audio.set('volume', 19);
    expect(keys.length, 2);
    expect(level, 19);
    await audio.set('@input', 'Optical');
    expect(input, 'Optical');
    await audio.key(AudioKey.powerOff);
    expect(keys.last, {'CODESET': 11, 'CODE': 0, 'ACTION': 'KEYPRESS'});
    silent = true;
    await expectLater(audio.set('bass', 2), throwsA(isA<TvFailure>()));
    requireAuth = true;
    await expectLater(driver.probe('127.0.0.1'), throwsA(isA<TvFailure>()));
    expect(writes.any((p) => p.contains('pairing')), false);
  });
  test('Room routing, user-run scenes, profiles, device switching and legacy preferences', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final mem = LocalMemory({'demo': true, 'onboarded': true, 'theme': 7});
    final c = RemoteController(VirtualProvider(), mem);
    addTearDown(c.dispose);
    await c.init();
    final room = c.library.rooms.values.first;
    expect(c.activeRoom, isNull);
    await c.selectRoom(room);
    final priorTv = c.volume, priorBar = c.audioValues['volume']!.value as int;
    await c.press(RemoteKey.volumeUp);
    expect(c.volume, priorTv);
    expect(c.audioValues['volume']!.value, priorBar + 1);
    room.route = VolumeRoute.cec;
    await c.press(RemoteKey.volumeUp);
    expect(c.volume, priorTv + 1);
    expect(c.audioValues['volume']!.value, priorBar + 1);
    c.saveProfile('Custom');
    await c.adjust('bass', 2);
    await c.applyProfile('Custom');
    expect(c.audioValues['bass']!.value, 0);
    c.profilesForBar['Partial'] = {'bass': 1, 'unknown': 'missing'};
    expect((await c.applyProfile('Partial')).last, startsWith('Skipped'));
    await c.scene(room.scenes['Goodnight']!);
    expect(c.demoPower, false);
    expect(c.audioValues['@power']!.value, 'Standby');
    expect(c.audioLog.length, 2);
    c.persist();
    await Future<void>.delayed(Duration.zero);
    final next = RemoteController(VirtualProvider(), mem);
    addTearDown(next.dispose);
    await next.init();
    expect(next.theme, 7);
    expect(next.library.room?.route, VolumeRoute.cec);
    expect(next.profilesForBar.containsKey('Custom'), true);
    await next.pair(const PairCandidate(demoVizio));
    expect(next.activeRoom, isNull);
    expect(next.liveAudioLibrary.rooms, isEmpty);
  });

  test(
    'a room can select its saved endpoints with the television offline',
    () async {
      final tv = Television(host: fixtureHost(42), name: 'Media room');
      final provider = VirtualProvider()
        ..nextFailure = const TvFailure('TV is offline.');
      final c = RemoteController(
        provider,
        LocalMemory({
          'profiles': [tv.toJson()],
          'auto': false,
        }),
      );
      addTearDown(c.dispose);
      await c.init();
      final room = TheaterRoom('Music room', tv.id, '', VolumeRoute.cec);
      c.library.rooms[room.name] = room;
      expect(await c.selectRoom(room), true);
      expect(c.activeRoom, room);
      expect(c.current?.id, tv.id);
      expect(c.active, false);
      expect(provider.commands, isEmpty);
    },
  );
}
