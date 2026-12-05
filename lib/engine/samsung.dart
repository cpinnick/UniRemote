import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../branding.dart';
import 'legacy.dart';
import 'types.dart';

TvProvider makeProvider() => SamsungProvider();

class SamsungProvider implements TvProvider {
  SamsungProvider({
    this.securePort = 8002,
    this.plainPort = 8001,
    this.classicPort = 55000,
    this.wakePort = 9,
    this.testLoopback = false,
    this.approvalTimeout = const Duration(seconds: 40),
  });
  final int securePort, plainPort, classicPort, wakePort;
  final bool testLoopback;
  final Duration approvalTimeout;
  final _events = StreamController<TvEvent>.broadcast(sync: true);
  @override
  Stream<TvEvent> get events => _events.stream;
  WebSocket? _socket;
  ClassicSession? _classic;
  HttpClient? _opening;
  Completer<String?>? _approval;
  PairCandidate? _peer;
  bool _ready = false, _ime = false;
  int _epoch = 0, _inventory = 0;
  final Map<String, InstalledApp> _installed = {};

  void _validate(String host) {
    if (!isLocalHost(host) && !(testLoopback && host == '127.0.0.1'))
      throw const TvFailure(
        'Enter the private IPv4 address shown in the television’s network settings.',
      );
  }

  Uri _uri(Television tv, String path) => Uri(
    scheme: tv.mode == LinkMode.secure ? 'https' : 'http',
    host: tv.host,
    port: tv.mode == LinkMode.secure ? securePort : plainPort,
    path: path,
  );
  String _fingerprint(X509Certificate cert) =>
      sha256.convert(cert.der).toString();
  HttpClient _http(PairCandidate target) {
    _validate(target.tv.host);
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (uri) => 'DIRECT';
    client.badCertificateCallback = (cert, host, port) =>
        target.tv.mode == LinkMode.secure &&
        host == target.tv.host &&
        port == securePort &&
        target.pin != null &&
        _fingerprint(cert) == target.pin;
    return client;
  }

  Future<({int status, Map data})> _request(
    PairCandidate target,
    String path, {
    String method = 'GET',
  }) async {
    final client = _http(target);
    try {
      return await (() async {
        final req = await client.openUrl(method, _uri(target.tv, path));
        req.followRedirects = false;
        final res = await req.close();
        final bytes = <int>[];
        await for (final part in res) {
          if (bytes.length + part.length > 262144)
            throw const TvFailure('TV response was too large.');
          bytes.addAll(part);
        }
        Object? data;
        if (bytes.isNotEmpty) {
          try {
            data = jsonDecode(utf8.decode(bytes));
          } on FormatException {
            data = null;
          }
        }
        return (
          status: res.statusCode,
          data: data is Map ? data : <String, dynamic>{},
        );
      })().timeout(const Duration(seconds: 4));
    } finally {
      client.close(force: true);
    }
  }

  Television? _description(String host, Map root, LinkMode mode) {
    final d = root['device'];
    if (d is! Map) return null;
    final type = '${d['type'] ?? root['type'] ?? ''}'.toLowerCase();
    final samsung =
        type.contains('samsung') ||
        (d['modelName'] != null &&
            (d.containsKey('TokenAuthSupport') ||
                d.containsKey('isSupport') ||
                d['OS'] == 'Tizen'));
    if (!samsung) return null;
    String field(Object? v) => v is String && v.length <= 256 ? v : '';
    final name = field(d['name'] ?? root['name']);
    return Television(
      host: host,
      mode: mode,
      name: name.isEmpty ? 'Samsung TV' : name,
      model: field(d['modelName'] ?? d['model']),
      firmware: field(d['firmwareVersion'] ?? d['softwareVersion']),
      deviceId: field(d['duid'] ?? root['id']),
      mac: cleanMac(field(d['wifiMac'] ?? d['mac'])),
    );
  }

  @override
  Future<Television?> identify(String host) async {
    _validate(host);
    try {
      final reply = await _request(
        PairCandidate(Television(host: host, mode: LinkMode.plain)),
        '/api/v2/',
      );
      if (reply.status == 200)
        return _description(host, reply.data, LinkMode.secure);
    } on Exception {
      return null;
    }
    return null;
  }

  @override
  Future<PairCandidate> prepare(Television tv) async {
    _validate(tv.host);
    if (tv.mode != LinkMode.secure) return PairCandidate(tv);
    // Observe the leaf without accepting it or sending any application data.
    String? observed;
    try {
      final probe = await SecureSocket.connect(
        tv.host,
        securePort,
        context: SecurityContext(withTrustedRoots: false),
        timeout: const Duration(seconds: 4),
        onBadCertificate: (cert) {
          observed = _fingerprint(cert);
          return false;
        },
      );
      final cert = probe.peerCertificate;
      if (cert != null) observed = _fingerprint(cert);
      probe.destroy();
    } on HandshakeException {
      if (observed == null)
        throw const TvFailure('Could not read the television certificate.');
    } on SocketException {
      throw const TvFailure(
        'Secure port 8002 is unreachable. Check the TV address and local network permission.',
        retryable: true,
      );
    }
    if (observed == null)
      throw const TvFailure('The television did not present a certificate.');
    return PairCandidate(tv, pin: observed);
  }

  Future<WebSocket> _upgrade(
    PairCandidate target,
    String? token,
    int epoch,
  ) async {
    final tv = target.tv;
    final client = _opening = _http(target);
    final uri = _uri(tv, '/api/v2/channels/samsung.remote.control').replace(
      queryParameters: {
        'name': base64Encode(utf8.encode(appDisplayName)),
        if (tv.mode == LinkMode.secure && token != null && token.isNotEmpty)
          'token': token,
      },
    );
    try {
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      final random = Random.secure();
      final nonce = base64Encode(List.generate(16, (_) => random.nextInt(256)));
      req.headers
        ..set('Connection', 'Upgrade')
        ..set('Upgrade', 'websocket')
        ..set('Sec-WebSocket-Version', '13')
        ..set('Sec-WebSocket-Key', nonce);
      final response = await req.close().timeout(const Duration(seconds: 6));
      final expected = base64Encode(
        sha1
            .convert(
              ascii.encode('${nonce}258EAFA5-E914-47DA-95CA-C5AB0DC85B11'),
            )
            .bytes,
      );
      if (response.statusCode != 101 ||
          response.headers.value('sec-websocket-accept') != expected ||
          response.headers.value('upgrade')?.toLowerCase() != 'websocket') {
        throw const TvFailure('This television refused the remote connection.');
      }
      final socket = await response.detachSocket();
      if (epoch != _epoch) {
        socket.destroy();
        throw const TvFailure('Pairing cancelled.');
      }
      return WebSocket.fromUpgradedSocket(socket, serverSide: false)
        ..pingInterval = const Duration(seconds: 20);
    } finally {
      client.close(force: true);
      if (identical(_opening, client)) _opening = null;
    }
  }

  @override
  Future<PairResult> connect(
    PairCandidate target,
    Credential credential,
  ) async {
    _validate(target.tv.host);
    _reset();
    final epoch = _epoch;
    var tv = target.tv;
    if (tv.mode == LinkMode.secure &&
        (target.pin == null ||
            (credential.pin != null && credential.pin != target.pin))) {
      throw const TvFailure(
        'The TV certificate has changed. Verify the TV and pair it again.',
      );
    }
    _peer = target;
    try {
      if (tv.mode == LinkMode.legacy) {
        final socket = await Socket.connect(
          tv.host,
          classicPort,
          timeout: const Duration(seconds: 4),
        );
        if (epoch != _epoch) {
          socket.destroy();
          throw const TvFailure('Pairing cancelled.');
        }
        final classic = _classic = ClassicSession(socket, () => _lost(epoch));
        await classic.authorize(approvalTimeout);
      } else {
        try {
          final meta = await _request(target, '/api/v2/');
          final identified = _description(tv.host, meta.data, tv.mode);
          if (identified != null) {
            if (tv.deviceId.isNotEmpty && identified.deviceId != tv.deviceId)
              throw const TvFailure(
                'A different television answered at this address.',
              );
            tv = identified;
          } else if (tv.mode == LinkMode.plain && tv.deviceId.isNotEmpty) {
            throw const TvFailure(
              'Could not verify the saved television identity.',
            );
          }
        } on HandshakeException {
          throw const TvFailure(
            'The television certificate no longer matches. Verify the TV and pair again.',
          );
        } on SocketException {
          if (tv.mode == LinkMode.plain && tv.deviceId.isNotEmpty) rethrow;
        } on TimeoutException {
          if (tv.mode == LinkMode.plain && tv.deviceId.isNotEmpty) rethrow;
        }
        if (epoch != _epoch) throw const TvFailure('Pairing cancelled.');
        final reusableToken =
            credential.pin != null && credential.pin == target.pin
            ? credential.token
            : null;
        final ws = _socket = await _upgrade(target, reusableToken, epoch);
        final pending = _approval = Completer<String?>();
        ws.listen(
          (message) => _receive(message, epoch, pending),
          onDone: () => _lost(epoch),
          onError: (Object _) => _lost(epoch),
          cancelOnError: true,
        );
        final issued = await pending.future.timeout(
          approvalTimeout,
          onTimeout: () => throw const TvFailure(
            'Approval timed out. Check the prompt on the television.',
          ),
        );
        if (epoch != _epoch) throw const TvFailure('Pairing cancelled.');
        _ready = true;
        return PairResult(
          tv,
          Credential(
            pin: target.pin,
            token: tv.mode == LinkMode.secure ? issued ?? reusableToken : null,
          ),
        );
      }
      if (epoch != _epoch) throw const TvFailure('Pairing cancelled.');
      _ready = true;
      return PairResult(tv, const Credential());
    } catch (error) {
      if (epoch == _epoch) await disconnect();
      if (error is TvFailure) rethrow;
      if (error is HandshakeException)
        throw const TvFailure('The television certificate no longer matches.');
      throw const TvFailure(
        'Could not reach the television. Check power, Wi-Fi and local network access.',
        retryable: true,
      );
    }
  }

  void _receive(dynamic raw, int epoch, Completer<String?> grant) {
    if (epoch != _epoch || raw is! String || raw.length > 524288) return;
    Object? obj;
    try {
      obj = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (obj is! Map) return;
    final event = obj['event'], data = obj['data'];
    if (event == 'ms.channel.unauthorized' || event == 'ms.channel.timeOut') {
      const error = TvFailure(
        'The television denied or timed out on approval. Allow $appDisplayName on the TV and pair again.',
      );
      if (!grant.isCompleted) {
        grant.completeError(error);
      } else {
        _reset();
        _events.add(const TvEvent(EventKind.revoked, error));
      }
    } else if (event == 'ms.channel.connect' && !grant.isCompleted) {
      final token = data is Map ? data['token'] : null;
      grant.complete(token is String && token.length <= 2048 ? token : null);
    } else if (_ready &&
        event == 'ed.installedApp.get' &&
        data is Map &&
        data['data'] is List) {
      _installed.removeWhere((_, record) => !record.rest);
      for (final item in (data['data'] as List).whereType<Map>().take(512)) {
        final id = item['appId'], name = item['name'];
        if (id is String &&
            _goodId(id) &&
            name is String &&
            name.isNotEmpty &&
            name.length <= 180) {
          _installed[id] = InstalledApp(
            id,
            name,
            deepLink: '${item['app_type'] ?? item['appType']}' == '2',
          );
        }
      }
      _publishApps();
    } else if (_ready &&
        (event == 'ms.remote.imeStart' || event == 'ms.remote.imeEnd')) {
      _ime = event == 'ms.remote.imeStart';
      _events.add(TvEvent(EventKind.keyboard, _ime));
    } else if (event == 'ms.error') {
      const error = TvFailure('The television rejected this operation.');
      if (!grant.isCompleted) {
        grant.completeError(error);
      } else {
        _events.add(const TvEvent(EventKind.error, error));
      }
    }
  }

  bool _goodId(String id) => RegExp(r'^[a-zA-Z0-9_.-]{1,120}$').hasMatch(id);
  void _publishApps() => _events.add(
    TvEvent(EventKind.apps, List<InstalledApp>.unmodifiable(_installed.values)),
  );
  void _lost(int epoch) {
    if (epoch != _epoch) return;
    final active = _ready;
    _ready = false;
    final grant = _approval;
    if (grant != null && !grant.isCompleted)
      grant.completeError(
        const TvFailure(
          'The TV closed the connection before approval.',
          retryable: true,
        ),
      );
    if (active) _events.add(const TvEvent(EventKind.lost));
  }

  @override
  Future<void> disconnect() async => _reset();

  void _reset() {
    _epoch++;
    _inventory++;
    _ready = false;
    _ime = false;
    _peer = null;
    _installed.clear();
    final grant = _approval;
    _approval = null;
    if (grant != null && !grant.isCompleted)
      grant.completeError(const TvFailure('Pairing cancelled.'));
    _opening?.close(force: true);
    _opening = null;
    _classic?.close();
    _classic = null;
    final ws = _socket;
    _socket = null;
    if (ws != null)
      unawaited(
        ws
            .close()
            .timeout(const Duration(seconds: 2), onTimeout: () => null)
            .catchError((Object _) => null),
      );
  }

  void _send(String method, Map params) {
    if (!_ready || _socket?.readyState != WebSocket.open)
      throw const TvFailure('Connect to the television first.');
    _socket!.add(jsonEncode({'method': method, 'params': params}));
  }

  @override
  Future<void> key(RemoteKey key, [KeyAction action = KeyAction.click]) async {
    if (!_ready) throw const TvFailure('Connect to the television first.');
    if (_classic != null) {
      if (action != KeyAction.click)
        throw const TvFailure(
          'Holding a key is unavailable on this classic connection.',
        );
      await _classic!.key(key);
      return;
    }
    _send('ms.remote.control', {
      'Cmd': action.wire,
      'DataOfCmd': key.wire,
      'Option': 'false',
      'TypeOfRemote': 'SendRemoteKey',
    });
  }

  @override
  Future<void> text(String value) async {
    if (!_ime)
      throw const TvFailure('Open a compatible text field on the TV first.');
    if (value.isEmpty || utf8.encode(value).length > 2048)
      throw const TvFailure('Use between 1 and 2048 bytes of text.');
    _send('ms.channel.emit', {
      'event': 'custom.remote.textReceived',
      'to': 'broadcast',
    });
    _send('ms.remote.control', {
      'Cmd': base64Encode(utf8.encode(value)),
      'DataOfCmd': 'base64',
      'TypeOfRemote': 'SendInputString',
    });
    _send('ms.remote.control', {'TypeOfRemote': 'SendInputEnd'});
  }

  @override
  Future<void> refreshApps() async {
    final target = _peer;
    if (!_ready || target == null || target.tv.mode == LinkMode.legacy) return;
    final epoch = _epoch, run = ++_inventory;
    _installed.clear();
    _publishApps();
    _send('ms.channel.emit', {'event': 'ed.installedApp.get', 'to': 'host'});
    await Future<void>.delayed(const Duration(milliseconds: 500));
    for (final service in services) {
      if (epoch != _epoch || run != _inventory || !_ready) return;
      if (service.match(_installed.values) != null) continue;
      for (final id in service.ids) {
        try {
          final reply = await _request(target, '/api/v2/applications/$id');
          if (epoch != _epoch || run != _inventory || !_ready) return;
          final d = reply.data;
          if (reply.status == 200 &&
              d['id']?.toString() == id &&
              d['name'] is String &&
              (d['name'] as String).isNotEmpty) {
            _installed[id] = InstalledApp(id, d['name'], rest: true);
            _publishApps();
            break;
          }
          if (reply.status == 401 || reply.status == 403 || reply.status == 405)
            return;
        } on Exception {
          return;
        }
      }
    }
  }

  @override
  Future<void> launch(String id) async {
    final app = _installed[id], target = _peer;
    if (!_ready || app == null || target == null)
      throw const TvFailure(
        'This app has not been confirmed on the connected TV.',
      );
    if (app.rest) {
      final reply = await _request(
        target,
        '/api/v2/applications/$id',
        method: 'POST',
      );
      if (reply.status < 200 ||
          reply.status >= 300 ||
          reply.data['result'] == false)
        throw const TvFailure('The television declined the launch request.');
    } else {
      _send('ms.channel.emit', {
        'event': 'ed.apps.launch',
        'to': 'host',
        'data': {
          'appId': id,
          'action_type': app.deepLink ? 'DEEP_LINK' : 'NATIVE_LAUNCH',
          'metaTag': '',
        },
      });
    }
  }

  @override
  Future<void> wake(Television tv) async {
    _validate(tv.host);
    final mac = cleanMac(tv.mac);
    if (mac == null)
      throw const TvFailure(
        'Add the television’s network MAC address to its saved profile.',
      );
    final bytes = mac.split(':').map((v) => int.parse(v, radix: 16)).toList();
    final packet = [
      ...List.filled(6, 255),
      for (var i = 0; i < 16; i++) ...bytes,
    ];
    final udp = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      if (udp.send(packet, InternetAddress(tv.host), wakePort) != packet.length)
        throw const TvFailure('The wake packet could not be sent.');
    } finally {
      udp.close();
    }
  }
}
