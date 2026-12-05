import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/engine/samsung.dart';
import 'package:kriskontroller/engine/types.dart';

const _host = '127.0.0.1';

class TelevisionFixture {
  TelevisionFixture(this.http, {this.grant = 'ms.channel.connect'}) {
    http.listen((r) async {
      requests.add(r.uri);
      if (r.uri.path == '/api/v2/') {
        r.response.write(
          jsonEncode({
            'device': {
              'type': 'Samsung SmartTV',
              'name': 'Fixture screen',
              'modelName': 'Fixture One',
              'duid': 'fixture-id',
              'firmwareVersion': 'sim-1',
              'wifiMac': '02:11:22:33:44:55',
            },
          }),
        );
        await r.response.close();
      } else if (WebSocketTransformer.isUpgradeRequest(r)) {
        if (redirect != null) {
          r.response.statusCode = 302;
          r.response.headers.set('Location', redirect!);
          await r.response.close();
          return;
        }
        final ws = await WebSocketTransformer.upgrade(r);
        socket = ws;
        arrived.complete(ws);
        ws.listen((raw) {
          final map = jsonDecode(raw as String) as Map;
          frames.add(map);
          received.add(map);
          if (map['params']?['event'] == 'ed.installedApp.get' && reportList) {
            event('ed.installedApp.get', {
              'data': [
                {'name': 'Netflix', 'appId': '3201907018807', 'app_type': 2},
              ],
            });
          }
        });
        if (grant != null) event(grant!, {'token': 'fixture-grant'});
      } else if (r.uri.path == '/api/v2/applications/111299001912') {
        if (r.method == 'GET') {
          r.response.write(
            jsonEncode({
              'id': '111299001912',
              'name': 'YouTube',
              'running': false,
            }),
          );
        } else {
          launches++;
          r.response.write('{"result":true}');
        }
        await r.response.close();
      } else {
        r.response.statusCode = 404;
        await r.response.close();
      }
    }, onError: (Object _) {});
  }
  final HttpServer http;
  final String? grant;
  final received = StreamController<Map>.broadcast();
  final arrived = Completer<WebSocket>();
  final List<Map> frames = [];
  final List<Uri> requests = [];
  bool reportList = true;
  int launches = 0;
  String? redirect;
  WebSocket? socket;
  void event(String type, [Map? data]) =>
      socket?.add(jsonEncode({'event': type, 'data': ?data}));
  Future<void> close() async {
    await socket?.close();
    await http.close(force: true);
    await received.close();
  }
}

Future<SecurityContext> certificate(Directory dir, String name) async {
  final key = File('${dir.path}/$name.key'),
      cert = File('${dir.path}/$name.pem');
  final bundled = File(r'C:\Program Files\Git\usr\bin\openssl.exe');
  final exe = Platform.isWindows && bundled.existsSync()
      ? bundled.path
      : 'openssl';
  final result = await Process.run(exe, [
    'req',
    '-x509',
    '-newkey',
    'rsa:2048',
    '-nodes',
    '-days',
    '1',
    '-subj',
    '/CN=uniremote-fixture',
    '-keyout',
    key.path,
    '-out',
    cert.path,
  ], environment: Platform.isWindows ? {'MSYS2_ARG_CONV_EXCL': '*'} : null);
  if (result.exitCode != 0)
    throw StateError(
      'Could not create ephemeral test certificate: ${result.stderr}',
    );
  return SecurityContext()
    ..useCertificateChain(cert.path)
    ..usePrivateKey(key.path);
}

void main() {
  group('Local target policy', () {
    test('private IPv4 and canonical MAC validation', () {
      // Exercise each permitted address class using synthetic octets.
      for (final octets in [
        [10, 0, 0, 2],
        [172, 31, 255, 1],
        [192, 168, 5, 1],
        [169, 254, 2, 9],
      ]) {
        expect(isLocalHost(octets.join('.')), isTrue);
      }
      for (final ip in [
        'example.com',
        '8.8.8.8',
        '127.0.0.1',
        '224.0.0.1',
        '192.168.01.1',
        '10.0.1.999',
        '172.32.0.1',
        '0.0.0.0',
      ]) {
        expect(isLocalHost(ip), isFalse);
      }
      expect(cleanMac('02-11-22-33-44-55'), '02:11:22:33:44:55');
      expect(cleanMac('ff:ff:ff:ff:ff:ff'), isNull);
      expect(cleanMac('00:00:00:00:00:00'), isNull);
    });
    test(
      'production provider refuses a non-local address before opening a socket',
      () async {
        await expectLater(
          SamsungProvider().prepare(const Television(host: '203.0.113.11')),
          throwsA(isA<TvFailure>()),
        );
        await expectLater(
          SamsungProvider().identify(_host),
          throwsA(isA<TvFailure>()),
        );
      },
    );
  });
  group('Samsung WebSocket over real loopback sockets', () {
    late TelevisionFixture tv;
    late SamsungProvider p;
    const target = PairCandidate(Television(host: _host, mode: LinkMode.plain));
    Future<void> setup({String? grant = 'ms.channel.connect'}) async {
      tv = TelevisionFixture(await HttpServer.bind(_host, 0), grant: grant);
      p = SamsungProvider(
        plainPort: tv.http.port,
        testLoopback: true,
        approvalTimeout: const Duration(milliseconds: 700),
      );
      addTearDown(() async {
        await p.disconnect();
        await tv.close();
      });
    }

    test('device metadata and model; HTTP descriptions and plain WebSocket never receive a token', () async {
      await setup();
      final meta = await p.identify(_host);
      expect(meta?.model, 'Fixture One');
      expect(meta?.firmware, 'sim-1');
      final result = await p.connect(
        target,
        const Credential(token: 'fixture-existing'),
      );
      expect(result.credential.token, isNull);
      expect(
        tv.requests.every((u) => !u.queryParameters.containsKey('token')),
        isTrue,
      );
      expect(
        utf8.decode(base64Decode(tv.requests.last.queryParameters['name']!)),
        'KrisKontroller',
      );
    });
    test(
      'all remote keys and hold/release produce their Samsung frames',
      () async {
        await setup();
        await p.connect(target, const Credential());
        final count = RemoteKey.values.length + 2;
        final wire = tv.received.stream.take(count).toList();
        for (final k in RemoteKey.values) {
          await p.key(k);
        }
        await p.key(RemoteKey.right, KeyAction.press);
        await p.key(RemoteKey.right, KeyAction.release);
        final frames = await wire.timeout(const Duration(seconds: 4));
        expect(frames.every((f) => f['method'] == 'ms.remote.control'), isTrue);
        expect(
          frames
              .take(RemoteKey.values.length)
              .map((f) => f['params']['DataOfCmd']),
          RemoteKey.values.map((k) => k.wire),
        );
        expect(frames.last['params']['Cmd'], 'Release');
        expect(frames[count - 2]['params']['Cmd'], 'Press');
      },
    );
    test('TV denial blocks all commands', () async {
      await setup(grant: 'ms.channel.unauthorized');
      await expectLater(
        p.connect(target, const Credential()),
        throwsA(isA<TvFailure>()),
      );
      await expectLater(p.key(RemoteKey.home), throwsA(isA<TvFailure>()));
      expect(tv.frames, isEmpty);
    });
    test(
      'approval timeout and explicit cancel close pending sessions',
      () async {
        await setup(grant: null);
        await expectLater(
          p.connect(target, const Credential()),
          throwsA(predicate((e) => e.toString().contains('timed out'))),
        );
        await expectLater(p.key(RemoteKey.select), throwsA(isA<TvFailure>()));
      },
    );
    test(
      'cancelling while the TV is asking prevents later authorization',
      () async {
        await setup(grant: null);
        final rejected = expectLater(
          p.connect(target, const Credential()),
          throwsA(isA<TvFailure>()),
        );
        await tv.arrived.future;
        await p.disconnect();
        await rejected;
        await expectLater(p.key(RemoteKey.up), throwsA(isA<TvFailure>()));
      },
    );
    test('IME events gate UTF-8 text and the end-of-input frame', () async {
      await setup();
      await p.connect(target, const Credential());
      await expectLater(p.text('hello'), throwsA(isA<TvFailure>()));
      final started = p.events.firstWhere((e) => e.kind == EventKind.keyboard);
      tv.event('ms.remote.imeStart');
      expect((await started).value, true);
      final frames = tv.received.stream.take(3).toList();
      await p.text('café');
      final sent = await frames;
      expect(utf8.decode(base64Decode(sent[1]['params']['Cmd'])), 'café');
      expect(sent.last['params']['TypeOfRemote'], 'SendInputEnd');
      final ended = p.events.firstWhere((e) => e.kind == EventKind.keyboard);
      tv.event('ms.remote.imeEnd');
      await ended;
      await expectLater(p.text('hello'), throwsA(isA<TvFailure>()));
    });
    test('installed WS and REST records enable launches; catalog knowledge alone does not', () async {
      await setup();
      await p.connect(target, const Credential());
      await expectLater(p.launch('3201907018807'), throwsA(isA<TvFailure>()));
      List<InstalledApp> apps = [];
      final sub = p.events
          .where((e) => e.kind == EventKind.apps)
          .listen((e) => apps = e.value as List<InstalledApp>);
      await p.refreshApps();
      await sub.cancel();
      expect(apps.map((a) => a.name), containsAll(['Netflix', 'YouTube']));
      final launch = tv.received.stream.first;
      await p.launch('3201907018807');
      expect((await launch)['params']['data']['action_type'], 'DEEP_LINK');
      await p.launch('111299001912');
      expect(tv.launches, 1);
      await expectLater(p.launch('made-up'), throwsA(isA<TvFailure>()));
      await p.disconnect();
      await expectLater(p.launch('111299001912'), throwsA(isA<TvFailure>()));
    });
    test('unexpected disconnect and revocation clear authority', () async {
      await setup();
      await p.connect(target, const Credential());
      final revoked = p.events.firstWhere((e) => e.kind == EventKind.revoked);
      tv.event('ms.channel.unauthorized');
      await revoked;
      await expectLater(p.key(RemoteKey.home), throwsA(isA<TvFailure>()));
    });
    test(
      'stale plain-TV identity and cross-host redirects are rejected',
      () async {
        await setup();
        await expectLater(
          p.connect(
            const PairCandidate(
              Television(host: _host, mode: LinkMode.plain, deviceId: 'other'),
            ),
            const Credential(),
          ),
          throwsA(isA<TvFailure>()),
        );
        var hit = false;
        final other = await HttpServer.bind(_host, 0);
        other.listen((r) {
          hit = true;
          r.response.close();
        });
        tv.redirect = 'http://${other.address.address}:${other.port}/';
        await expectLater(
          p.connect(target, const Credential()),
          throwsA(isA<TvFailure>()),
        );
        expect(hit, isFalse);
        await other.close(force: true);
      },
    );
  });
  test(
    'TLS first trust, secure token reuse, and changed leaf certificate',
    () async {
      final tmp = await Directory.systemTemp.createTemp('uniremote-fixture-');
      addTearDown(() => tmp.delete(recursive: true));
      final cert = await certificate(tmp, 'a'),
          replacement = await certificate(tmp, 'b');
      var tv = TelevisionFixture(await HttpServer.bindSecure(_host, 0, cert));
      final port = tv.http.port,
          p = SamsungProvider(securePort: tv.http.port, testLoopback: true);
      addTearDown(() async {
        await p.disconnect();
        await tv.close();
      });
      const profile = Television(host: _host);
      final selected = await p.prepare(profile);
      expect(selected.pin, hasLength(64));
      expect(tv.requests, isEmpty);
      final res = await p.connect(
        selected,
        const Credential(token: 'orphaned-test-value'),
      );
      expect(tv.requests.last.queryParameters.containsKey('token'), isFalse);
      expect(res.credential.token, 'fixture-grant');
      await p.disconnect();
      await tv.close();
      tv = TelevisionFixture(await HttpServer.bindSecure(_host, port, cert));
      await p.connect(selected, res.credential);
      expect(tv.requests.last.queryParameters['token'], 'fixture-grant');
      expect(
        utf8.decode(base64Decode(tv.requests.last.queryParameters['name']!)),
        'KrisKontroller',
      );
      await p.disconnect();
      await tv.close();
      tv = TelevisionFixture(
        await HttpServer.bindSecure(_host, port, replacement),
      );
      await expectLater(
        p.connect(selected, res.credential),
        throwsA(isA<TvFailure>()),
      );
      expect(tv.requests, isEmpty);
      final changed = await p.prepare(profile);
      expect(changed.pin, isNot(selected.pin));
      await expectLater(
        p.connect(changed, res.credential),
        throwsA(isA<TvFailure>()),
      );
      expect(tv.requests, isEmpty);
    },
  );
  test('classic TV waits for an approval frame and acknowledges a key across TCP fragments', () async {
    final server = await ServerSocket.bind(_host, 0),
        wire = Completer<String>();
    final p = SamsungProvider(classicPort: server.port, testLoopback: true);
    final peers = <Socket>[];
    final handshake = <int>[];
    server.listen((sock) {
      peers.add(sock);
      var approved = false;
      sock.listen((data) async {
        if (!approved) {
          handshake.addAll(data);
          if (handshake.length < 5 ||
              handshake.length < 5 + handshake[3] + (handshake[4] << 8)) {
            return;
          }
          approved = true;
          sock.add([0, 0, 0, 1, 0, 10, 0, 0]);
          await sock.flush();
          await Future<void>.delayed(const Duration(milliseconds: 10));
          sock.add([0, 4, 0, 100, 0, 1, 0]);
        } else {
          wire.complete(
            utf8.decode(base64Decode(ascii.decode(data.sublist(10)))),
          );
          sock.add([0, 0, 0, 4, 0, 0, 0, 0, 0]);
        }
      });
    });
    addTearDown(() async {
      await p.disconnect();
      for (final peer in peers) {
        peer.destroy();
      }
      await server.close();
    });
    await p.connect(
      const PairCandidate(Television(host: _host, mode: LinkMode.legacy)),
      const Credential(),
    );
    await p.key(RemoteKey.back);
    final hello = ascii.decode(handshake, allowInvalid: true);
    expect(hello, contains(base64Encode(utf8.encode('UniRemote'))));
    expect(hello, endsWith(base64Encode(utf8.encode('KrisKontroller'))));
    expect(await wire.future, 'KEY_RETURN');
    await expectLater(
      p.key(RemoteKey.back, KeyAction.press),
      throwsA(isA<TvFailure>()),
    );
  });
  test(
    'wake packet contains 6 FF octets and sixteen copies of the selected MAC',
    () async {
      final receiver = await RawDatagramSocket.bind(_host, 0);
      final packet = Completer<List<int>>();
      receiver.listen((e) {
        if (e == RawSocketEvent.read) {
          final d = receiver.receive();
          if (d != null && !packet.isCompleted) packet.complete(d.data);
        }
      });
      final p = SamsungProvider(testLoopback: true, wakePort: receiver.port);
      await p.wake(const Television(host: _host, mac: '02:11:22:33:44:55'));
      expect(await packet.future.timeout(const Duration(seconds: 3)), [
        ...List.filled(6, 255),
        for (int i = 0; i < 16; i++) ...[2, 17, 34, 51, 68, 85],
      ]);
      receiver.close();
    },
  );
}
