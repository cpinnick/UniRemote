import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/engine/types.dart';
import 'package:kriskontroller/engine/vizio.dart';
import 'package:kriskontroller/engine/vizio_keys.dart';
import 'package:kriskontroller/engine/multi.dart';
import 'package:kriskontroller/engine/samsung.dart' show SamsungProvider;

import 'protocol_test.dart' show certificate, TelevisionFixture;

const host = '127.0.0.1';

class SmartCastFixture {
  SmartCastFixture(this.server) {
    server.listen(handle, onError: (Object _) {});
  }
  final HttpServer server;
  bool pending = false, revoked = false, foreign = false;
  int starts = 0, cancels = 0, protectedRequests = 0, volume = 18;
  String device = '', currentInput = 'HDMI-1';
  final List<Map> keys = [], launches = [];
  late final String grant = 'fixture-' + server.port.toString();
  Future<void> handle(HttpRequest req) async {
    final path = req.uri.path;
    var status = 'SUCCESS';
    final data = <String, dynamic>{};
    final body = req.method == 'PUT'
        ? jsonDecode(await utf8.decoder.bind(req).join()) as Map
        : {};
    if (foreign) {
      req.response.write('{"server":"ordinary https"}');
      await req.response.close();
      return;
    }
    if (path == VizioProvider.infoPath) {
      data['ITEMS'] = [
        {
          'CNAME': 'deviceinfo',
          'TYPE': 'T_VIZIO_DEVICE_INFO_V1',
          'VALUE': {
            'SYSTEM_INFO': {
              'MODEL_NAME': 'SmartCast Fixture',
              'FIRMWARE_VERSION': 'fixture firmware',
            },
          },
        },
      ];
    } else if (path == '/pairing/start' && req.method == 'PUT') {
      expect(req.headers.value('AUTH'), isNull);
      expect(body['DEVICE_NAME'], 'KrisKontroller');
      device = body['DEVICE_ID'];
      pending = true;
      starts++;
      data['ITEM'] = {'CHALLENGE_TYPE': 1, 'PAIRING_REQ_TOKEN': 604};
    } else if (path == '/pairing/cancel') {
      expect(body['DEVICE_ID'], device);
      pending = false;
      cancels++;
    } else if (path == '/pairing/pair') {
      if (!pending ||
          body['DEVICE_ID'] != device ||
          body['PAIRING_REQ_TOKEN'] != 604 ||
          body['CHALLENGE_TYPE'] != 1) {
        status = 'CHALLENGE_INCORRECT';
      } else if (body['RESPONSE_VALUE'] != '0246') {
        status = 'PAIRING_DENIED';
      } else {
        data['ITEM'] = {'AUTH_TOKEN': grant};
        pending = false;
      }
    } else if (req.headers.value('AUTH') != grant || revoked) {
      status = 'AUTH_REJECTED';
    } else {
      protectedRequests++;
      switch (path) {
        case VizioProvider.powerPath:
          data['ITEMS'] = [
            {'CNAME': 'power_mode', 'VALUE': 1},
          ];
        case '/audio/volume/level':
          data['ITEM'] = {
            'VALUE': {'LEVEL': volume, 'MUTE': false},
          };
        case VizioProvider.inputsPath:
          data['ITEMS'] = [
            {
              'NAME': 'HDMI-1',
              'ENABLED': true,
              'VALUE': {'NAME': 'Console'},
            },
            {
              'NAME': 'HDMI-2',
              'VALUE': {'NAME': 'Player'},
            },
          ];
        case VizioProvider.currentInputPath:
          if (req.method == 'PUT') {
            if (body['HASHVAL'] != 7 || body['REQUEST'] != 'MODIFY') {
              status = 'INVALID_PARAMETER';
            } else {
              currentInput = body['VALUE'];
            }
          }
          data['ITEMS'] = [
            {'NAME': 'Current input', 'HASHVAL': 7, 'VALUE': currentInput},
          ];
        case '/key_command/':
          keys.addAll((body['KEYLIST'] as List).cast<Map>());
        case '/app/current':
          data['ITEM'] = {
            'VALUE': {'NAME_SPACE': 3, 'APP_ID': '1', 'MESSAGE': null},
          };
        case '/app/launch':
          launches.add(body['VALUE']);
        default:
          status = 'URI_NOT_FOUND';
      }
    }
    req.response.headers.contentType = ContentType.json;
    req.response.write(
      jsonEncode({
        ...data,
        'STATUS': {'RESULT': status, 'DETAIL': status},
      }),
    );
    await req.response.close();
  }

  Future<void> close() => server.close(force: true);
}

void main() {
  late Directory temp;
  late SecurityContext cert, other;
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('kk-smartcast-');
    cert = await certificate(temp, 'vizio');
    other = await certificate(temp, 'replacement');
  });
  tearDownAll(() => temp.delete(recursive: true));
  Future<SmartCastFixture> start(int port, [SecurityContext? context]) async =>
      SmartCastFixture(
        await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          port,
          context ?? cert,
        ),
      );
  Future<(PairCandidate, Credential)> pair(
    VizioProvider driver,
    SmartCastFixture fixture,
  ) async {
    final peer = await driver.prepare(
      const Television(host: host, mode: LinkMode.smartcast, name: 'Cinema'),
    );
    await driver.beginPin(peer);
    return (peer, await driver.finishPin('0246'));
  }

  for (final port in [7345, 9000]) {
    test(
      'SmartCast identifies validated HTTPS on port $port and completes authorized PIN pairing',
      () async {
        final tv = await start(port);
        addTearDown(tv.close);
        final d = VizioProvider(testLoopback: true);
        addTearDown(d.disconnect);
        final peer = await d.prepare(
          const Television(host: host, mode: LinkMode.smartcast),
        );
        expect(peer.tv.port, port);
        expect(peer.tv.model, 'SmartCast Fixture');
        expect(peer.pin, hasLength(64));
        expect(tv.starts, 0);
        await d.beginPin(peer);
        await expectLater(d.finishPin('9999'), throwsA(isA<TvFailure>()));
        final grant = await d.finishPin('0246');
        final result = await d.connect(peer, grant);
        expect(result.credential.pin, peer.pin);
        expect(tv.protectedRequests, greaterThan(0));
      },
    );
  }
  test('cancellation invalidates challenge and ordinary HTTPS is not identified as a TV', () async {
    final tv = await start(0);
    addTearDown(tv.close);
    final d = VizioProvider(ports: [tv.server.port], testLoopback: true);
    addTearDown(d.disconnect);
    final peer = await d.prepare(
      const Television(host: host, mode: LinkMode.smartcast),
    );
    await d.beginPin(peer);
    await d.cancelPin();
    expect(tv.cancels, 1);
    await expectLater(d.finishPin('0246'), throwsA(isA<TvFailure>()));
    tv.foreign = true;
    expect(await d.identify(host), isNull);
    expect(await d.identify('example.org'), isNull);
  });
  test('remote, numeric, text, input hash, state and current app commands use real HTTPS', () async {
    final tv = await start(0);
    addTearDown(tv.close);
    final d = VizioProvider(ports: [tv.server.port], testLoopback: true);
    addTearDown(d.disconnect);
    final (peer, grant) = await pair(d, tv);
    final states = <TvReadings>[], apps = <InstalledApp>[];
    final sub = d.events.listen((e) {
      if (e.kind == EventKind.readings) states.add(e.value as TvReadings);
      if (e.kind == EventKind.apps) apps.addAll(e.value as List<InstalledApp>);
    });
    addTearDown(sub.cancel);
    await d.connect(peer, grant);
    await d.refreshState();
    await d.selectInput('HDMI-2');
    expect(states.last.input, 'HDMI-2');
    expect(states.last.volume, 18);
    expect(states.last.mute, false);
    expect(states.last.inputs['HDMI-1'], 'Console');
    await expectLater(d.selectInput('HDMI-9'), throwsA(isA<TvFailure>()));
    for (final key in RemoteKey.values.where((k) => vizioCode(k) != null)) {
      await d.key(key);
    }
    expect(
      tv.keys,
      contains(equals({'CODESET': 3, 'CODE': 8, 'ACTION': 'KEYPRESS'})),
    );
    expect(
      tv.keys,
      contains(equals({'CODESET': 0, 'CODE': 57, 'ACTION': 'KEYPRESS'})),
    );
    await d.key(RemoteKey.right, KeyAction.press);
    await d.key(RemoteKey.right, KeyAction.release);
    expect(tv.keys.last, {'CODESET': 3, 'CODE': 7, 'ACTION': 'KEYUP'});
    await d.setPower(false);
    expect(tv.keys.last['CODE'], 0);
    await d.setPower(true);
    expect(tv.keys.last['CODE'], 1);
    await d.text('Ab 5');
    expect(tv.keys.last, {'CODESET': 0, 'CODE': 53, 'ACTION': 'KEYPRESS'});
    await expectLater(d.text('🎬'), throwsA(isA<TvFailure>()));
    await expectLater(d.key(RemoteKey.stop), throwsA(isA<TvFailure>()));
    await expectLater(d.launch('vizio.3.1'), throwsA(isA<TvFailure>()));
    await d.refreshApps();
    expect(apps.single.name, 'Netflix');
    await d.launch(apps.single.id);
    expect(tv.launches.single['APP_ID'], '1');
  });
  test(
    'expired token requires new approval and same pinned TV can reconnect',
    () async {
      final tv = await start(0);
      addTearDown(tv.close);
      final d = VizioProvider(ports: [tv.server.port], testLoopback: true);
      addTearDown(d.disconnect);
      final (peer, grant) = await pair(d, tv);
      await d.connect(peer, grant);
      await d.refreshState();
      tv.revoked = true;
      final revoked = d.events.firstWhere((e) => e.kind == EventKind.revoked);
      await expectLater(d.key(RemoteKey.up), throwsA(isA<TvFailure>()));
      await revoked;
      await expectLater(d.connect(peer, grant), throwsA(isA<TvFailure>()));
      tv.revoked = false;
      await d.connect(peer, grant);
      await d.key(RemoteKey.select);
      expect(tv.keys.last['CODE'], 2);
    },
  );
  test(
    'a replacement certificate receives zero authenticated requests',
    () async {
      final first = await start(0), port = first.server.port;
      final d = VizioProvider(ports: [port], testLoopback: true);
      addTearDown(d.disconnect);
      final (peer, grant) = await pair(d, first);
      await d.connect(peer, grant);
      await d.refreshState();
      await d.disconnect();
      await first.close();
      final replacement = await start(port, other);
      addTearDown(replacement.close);
      await expectLater(
        d.connect(peer, grant),
        throwsA(
          isA<TvFailure>().having(
            (e) => e.message,
            'reason',
            contains('certificate changed'),
          ),
        ),
      );
      expect(replacement.protectedRequests, 0);
      expect(replacement.starts, 0);
    },
  );
  test(
    'active remote routes only to selected manufacturer when switching',
    () async {
      final tv = await start(0);
      addTearDown(tv.close);
      final samsung = TelevisionFixture(
        await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, cert),
      );
      addTearDown(samsung.close);
      final d = VizioProvider(ports: [tv.server.port], testLoopback: true);
      final mux = LocalTelevisions(
        SamsungProvider(securePort: samsung.http.port, testLoopback: true),
        d,
      );
      addTearDown(mux.disconnect);
      final (peer, grant) = await pair(d, tv);
      await mux.connect(peer, grant);
      await mux.key(RemoteKey.up);
      await d.refreshState();
      final next = await mux.prepare(const Television(host: host));
      await mux.connect(next, Credential(pin: next.pin));
      await mux.key(RemoteKey.down);
      await Future<void>.delayed(const Duration(milliseconds: 70));
      expect(
        samsung.frames.any((v) => v['params']?['DataOfCmd'] == 'KEY_DOWN'),
        true,
      );
      expect(tv.keys.length, 1);
      await mux.connect(peer, grant);
      await mux.key(RemoteKey.right);
      expect(tv.keys.last['CODE'], 7);
    },
  );
}
