import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../branding.dart';
import '../audio/network.dart' show AudioNetwork;
import '../audio/protocol.dart';
import 'types.dart';
import 'vizio_keys.dart';

class _ApiFailure extends TvFailure {
  _ApiFailure(this.result, String message) : super(message);
  final String result;
  bool get auth => const {
    'UNAUTHORIZED',
    'UNAUTHENTICATED',
    'AUTHENTICATION_REQUIRED',
    'INVALID_AUTH',
    'INVALID_AUTH_TOKEN',
    'AUTH_TOKEN_INVALID',
    'AUTH_REQUIRED',
    'AUTHENTICATION_ERROR',
    'AUTH_TOKEN_EXPIRED',
    'INVALID_TOKEN',
    'AUTH_REJECTED',
    'AUTH_TOKEN_REQUIRED',
    '401',
    '403',
  }.contains(result);
}

class _Challenge {
  _Challenge(this.peer, this.id);
  final PairCandidate peer;
  final String id;
  int? token, type;
  final expires = DateTime.now().add(const Duration(minutes: 3));
}

class VizioProvider implements TvProvider, SmartCastControl {
  VizioProvider({this.ports = const [7345, 9000], this.testLoopback = false});
  final List<int> ports;
  final bool testLoopback;
  static const inputsPath =
      '/menu_native/dynamic/tv_settings/devices/name_input';
  static const currentInputPath =
      '/menu_native/dynamic/tv_settings/devices/current_input';
  static const powerPath = '/state/device/power_mode';
  static const infoPath = '/state/device/deviceinfo';
  final _events = StreamController<TvEvent>.broadcast(sync: true);
  @override
  Stream<TvEvent> get events => _events.stream;
  _Challenge? _challenge;
  PairCandidate? _peer;
  String? _auth;
  Timer? _poll;
  int _generation = 0, _stateRequest = 0;
  final _apps = <String, Map<String, dynamic>>{};
  final _unsupported = <String>{};
  Map<String, String> _inputs = {};
  bool _polling = false;

  void _validate(String host) {
    if (!isLocalHost(host) &&
        !(testLoopback && host == InternetAddress.loopbackIPv4.address)) {
      throw const TvFailure(
        'Use the private IPv4 address shown on this television.',
      );
    }
  }

  static String _hash(X509Certificate c) => sha256.convert(c.der).toString();
  static String _str(dynamic v) =>
      v is String && v.length <= 160 ? v.trim() : '';
  static Map _first(Map data) {
    final rows = data['ITEMS'];
    final item =
        data['ITEM'] ?? (rows is List && rows.isNotEmpty ? rows.first : null);
    return item is Map ? item : const {};
  }

  static String _result(Map data) =>
      data['STATUS'] is Map ? _str(data['STATUS']['RESULT']).toUpperCase() : '';
  static bool? _bool(dynamic v) => switch (v) {
    true || 1 || '1' || 'On' || 'on' => true,
    false || 0 || '0' || 'Off' || 'off' => false,
    _ => null,
  };

  Future<String> _observe(String host, int port) async {
    // Trust only this leaf for the subsequent read-only identity probe. This
    // TLS handshake sends no application data, challenge, or credential.
    final sock = await SecureSocket.connect(
      host,
      port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
      timeout: const Duration(milliseconds: 1600),
    );
    try {
      return _hash(sock.peerCertificate!);
    } finally {
      sock.destroy();
    }
  }

  Future<Map> _request(
    PairCandidate peer,
    String path, {
    Map? body,
    String? auth,
    bool raw = false,
    bool audio = false,
  }) async {
    final tv = peer.tv;
    _validate(tv.host);
    if (!ports.contains(tv.port) || peer.pin == null)
      throw const TvFailure('Invalid SmartCast endpoint.');
    final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (_) => 'DIRECT';
    var mismatch = false;
    client.badCertificateCallback = (cert, host, port) {
      final valid =
          host == tv.host && port == tv.port && _hash(cert) == peer.pin;
      mismatch = !valid;
      return valid;
    };
    try {
      return await (() async {
        final uri = Uri(
          scheme: 'https',
          host: tv.host,
          port: tv.port,
          path: path,
        );
        final req = await client.openUrl(body == null ? 'GET' : 'PUT', uri);
        req.followRedirects = false;
        if (auth != null) req.headers.set('AUTH', auth);
        req.headers.contentType = ContentType.json;
        if (body != null) req.write(jsonEncode(body));
        final res = await req.close();
        if (res.statusCode == 401 || res.statusCode == 403)
          throw _ApiFailure(
            res.statusCode.toString(),
            'TV authorization expired. Pair again.',
          );
        if (res.statusCode != 200)
          throw _ApiFailure(
            res.statusCode.toString(),
            'SmartCast rejected this request (HTTP ' +
                res.statusCode.toString() +
                ').',
          );
        final bytes = <int>[];
        await for (final part in res) {
          if (bytes.length + part.length > 512 * 1024)
            throw const TvFailure('Oversized SmartCast reply.');
          bytes.addAll(part);
        }
        final data = jsonDecode(
          utf8.decode(bytes),
          reviver: audio
              ? (_, value) => value is Map
                    ? {
                        for (final e in value.entries)
                          (e.key as String).toUpperCase(): e.value,
                      }
                    : value
              : null,
        );
        if (data is! Map || _result(data).isEmpty)
          throw const TvFailure(
            'The device did not return a SmartCast response.',
          );
        final result = _result(data);
        if (result != 'SUCCESS' && !raw) {
          throw _ApiFailure(result, switch (result) {
            'PAIRING_DENIED' || 'VALUE_OUT_OF_RANGE' =>
              'The TV rejected that PIN. Check its screen and try again.',
            'CHALLENGE_INCORRECT' || 'MAX_CHALLENGES_EXCEEDED' =>
              'The challenge expired. Request a new PIN on your TV.',
            'BLOCKED' => 'Another pairing request is active on the TV.',
            _ => 'SmartCast declined the request (' + result + ').',
          });
        }
        return data;
      })().timeout(const Duration(seconds: 4));
    } on HandshakeException {
      throw TvFailure(
        mismatch
            ? 'The television certificate changed. Verify the TV before pairing again.'
            : 'SmartCast TLS connection failed.',
        retryable: !mismatch,
      );
    } on SocketException {
      throw const TvFailure(
        'SmartCast is unreachable on the local network.',
        retryable: true,
      );
    } on TimeoutException {
      throw const TvFailure('The television timed out.', retryable: true);
    } on FormatException {
      throw const TvFailure('Invalid SmartCast response.');
    } finally {
      client.close(force: true);
    }
  }

  Television _identity(Television tv, Map reply) {
    final item = _first(reply), data = item['VALUE'];
    final value = data is Map ? data : const {};
    final sys = value['SYSTEM_INFO'] is Map
        ? value['SYSTEM_INFO'] as Map
        : const {};
    final model = _str(value['MODEL_NAME'] ?? sys['MODEL_NAME']);
    final firmware = _str(
      value['FIRMWARE_VERSION'] ?? sys['FIRMWARE_VERSION'] ?? sys['VERSION'],
    );
    return Television(
      host: tv.host,
      port: tv.port,
      mode: LinkMode.smartcast,
      name: tv.name,
      model: model.isEmpty ? tv.model : model,
      firmware: firmware.isEmpty ? tv.firmware : firmware,
      deviceId: tv.deviceId,
      mac: tv.mac,
    );
  }

  Future<PairCandidate> _probe(Television tv) async {
    _validate(tv.host);
    for (final port in {if (ports.contains(tv.port)) tv.port, ...ports}) {
      try {
        final pin = await _observe(tv.host, port);
        final peer = PairCandidate(tv.edit(port: port), pin: pin);
        final data = await _request(peer, infoPath, raw: true);
        final item = _first(data), status = _result(data);
        final identity = _identity(peer.tv, data);
        final marker =
            _str(item['TYPE']).contains('VIZIO') ||
            _str(item['CNAME']).toLowerCase() == 'deviceinfo' ||
            (item['VALUE'] is Map && item['VALUE']['MODEL_NAME'] is String);
        if ((status == 'SUCCESS' && marker) || _ApiFailure(status, '').auth)
          return PairCandidate(identity, pin: pin);
      } on Exception {
        continue;
      }
    }
    throw const TvFailure(
      'No compatible SmartCast API answered on either HTTPS port. Turn on the TV and check its address.',
      retryable: true,
    );
  }

  @override
  Future<Television?> identify(String host) async {
    try {
      return (await _probe(
        Television(
          host: host,
          name: 'Vizio SmartCast',
          mode: LinkMode.smartcast,
        ),
      )).tv;
    } on TvFailure {
      return null;
    }
  }

  @override
  Future<PairCandidate> prepare(Television tv) => _probe(tv);

  @override
  Future<void> beginPin(PairCandidate target) async {
    await cancelPin();
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final challenge = _Challenge(target, id);
    _challenge = challenge;
    try {
      final data = await _request(
        target,
        '/pairing/start',
        body: {'DEVICE_ID': id, 'DEVICE_NAME': appDisplayName},
      );
      final item = _first(data);
      challenge.token = int.tryParse('${item['PAIRING_REQ_TOKEN']}');
      challenge.type = int.tryParse('${item['CHALLENGE_TYPE']}');
      if (challenge.token == null || challenge.type != 1)
        throw const TvFailure('This TV did not offer four-digit PIN pairing.');
      if (!identical(_challenge, challenge)) {
        await _cancel(challenge);
        throw const TvFailure('Pairing was canceled.');
      }
    } catch (_) {
      if (identical(_challenge, challenge)) {
        _challenge = null;
        if (challenge.token != null) await _cancel(challenge);
      }
      rethrow;
    }
  }

  @override
  Future<Credential> finishPin(String digits) async {
    final ch = _challenge;
    if (ch == null || ch.token == null || DateTime.now().isAfter(ch.expires))
      throw const TvFailure('Request a new PIN on the TV.');
    if (!RegExp(r'^[0-9]{4}$').hasMatch(digits))
      throw const TvFailure('Enter all four digits from the TV.');
    final reply = await _request(
      ch.peer,
      '/pairing/pair',
      body: {
        'DEVICE_ID': ch.id,
        'CHALLENGE_TYPE': ch.type,
        'PAIRING_REQ_TOKEN': ch.token,
        'RESPONSE_VALUE': digits,
      },
    );
    final token = _str(_first(reply)['AUTH_TOKEN']);
    if (!identical(ch, _challenge) || token.isEmpty)
      throw const TvFailure('Pairing ended without a usable credential.');
    _challenge = null;
    return Credential(pin: ch.peer.pin, token: token);
  }

  Future<void> _cancel(_Challenge ch) async {
    try {
      await _request(
        ch.peer,
        '/pairing/cancel',
        body: {'DEVICE_ID': ch.id, 'DEVICE_NAME': appDisplayName},
      );
    } on Exception {
      /* Best effort if the TV went offline. */
    }
  }

  @override
  Future<void> cancelPin() async {
    final ch = _challenge;
    _challenge = null;
    if (ch != null && ch.token != null) await _cancel(ch);
  }

  @override
  Future<PairResult> connect(
    PairCandidate target,
    Credential credential,
  ) async {
    await disconnect();
    final epoch = _generation;
    if (credential.pin == null ||
        credential.pin != target.pin ||
        (credential.token ?? '').isEmpty)
      throw const TvFailure('Pair this Vizio TV using the PIN on its screen.');
    var peer = target;
    if (!ports.contains(peer.tv.port)) {
      peer = await prepare(target.tv);
      if (peer.pin != credential.pin)
        throw const TvFailure('The television certificate changed.');
    }
    final auth = credential.token!;
    late Map data;
    try {
      data = await _request(peer, powerPath, auth: auth);
    } on TvFailure catch (e) {
      if (!e.retryable || epoch != _generation) rethrow;
      final moved = await prepare(target.tv);
      if (moved.pin != credential.pin)
        throw const TvFailure(
          'The television certificate changed. Verify the TV before pairing again.',
        );
      if (moved.tv.port == peer.tv.port) rethrow;
      peer = moved;
      data = await _request(peer, powerPath, auth: auth);
    }
    if (_bool(_first(data)['VALUE']) == null)
      throw const TvFailure('The TV did not confirm its power state.');
    if (epoch != _generation) throw const TvFailure('Connection canceled.');
    Television identified = peer.tv;
    try {
      final info = await _request(peer, infoPath, auth: auth);
      identified = _identity(identified, info);
      if (identified.firmware.isEmpty) {
        for (final section in ['system', 'admin_and_privacy']) {
          try {
            final fw = await _request(
              peer,
              '/menu_native/dynamic/tv_settings/' +
                  section +
                  '/system_information/tv_information/version',
              auth: auth,
            );
            final version = _str(_first(fw)['VALUE']);
            if (version.isNotEmpty) {
              identified = Television(
                host: identified.host,
                port: identified.port,
                mode: identified.mode,
                name: identified.name,
                firmware: version,
                model: identified.model,
                deviceId: identified.deviceId,
                mac: identified.mac,
              );
              break;
            }
          } on _ApiFailure catch (e) {
            if (e.auth) rethrow;
          }
          if (epoch != _generation)
            throw const TvFailure('Connection canceled.');
        }
      }
    } on _ApiFailure catch (e) {
      if (e.auth) rethrow;
    }
    if (epoch != _generation) throw const TvFailure('Connection canceled.');
    _peer = peer;
    _auth = auth;
    _events.add(
      TvEvent(
        EventKind.readings,
        TvReadings(power: _bool(_first(data)['VALUE'])),
      ),
    );
    _events.add(const TvEvent(EventKind.keyboard, true));
    _poll = Timer.periodic(
      const Duration(seconds: 18),
      (_) => unawaited(_pollState()),
    );
    unawaited(_pollState());
    return PairResult(identified, credential);
  }

  Future<Map> _get(String path, {Map? body}) async {
    final peer = _peer, epoch = _generation;
    if (peer == null) throw const TvFailure('Connect the television first.');
    try {
      final data = await _request(peer, path, body: body, auth: _auth);
      if (epoch != _generation)
        throw const TvFailure('The selected television changed.');
      return data;
    } on TvFailure catch (e) {
      if (epoch == _generation &&
          ((e is _ApiFailure && e.auth) ||
              e.retryable ||
              e.message.contains('certificate changed'))) {
        await disconnect();
        _events.add(
          TvEvent(
            e.retryable ? EventKind.lost : EventKind.revoked,
            e.retryable ? null : 'Verify the TV certificate and pair again.',
          ),
        );
      }
      rethrow;
    }
  }

  Future<Map> _optional(String path) async {
    if (_unsupported.contains(path)) return {};
    try {
      return await _get(path);
    } on _ApiFailure catch (e) {
      if (e.auth) rethrow;
      if (const {
        '404',
        'URI_NOT_FOUND',
        'INVALID_URI',
        'UNSUPPORTED',
      }.contains(e.result))
        _unsupported.add(path);
      return {};
    }
  }

  Future<void> _pollState() async {
    if (_polling || _peer == null) return;
    _polling = true;
    final epoch = _generation;
    try {
      await refreshState();
    } on Exception {
      /* A transport loss is already reported by _get. */
    } finally {
      if (epoch == _generation) _polling = false;
    }
  }

  Future<void> refreshState() async {
    final epoch = _generation, order = ++_stateRequest;
    final replies = await Future.wait([
      _get(powerPath),
      _optional('/audio/volume/level'),
      _optional(inputsPath),
      _optional(currentInputPath),
    ]);
    final power = _bool(_first(replies[0])['VALUE']);
    final audio = _first(replies[1])['VALUE'];
    int? volume = audio is Map ? int.tryParse('${audio['LEVEL']}') : null;
    bool? mute = audio is Map ? _bool(audio['MUTE']) : null;
    if (epoch != _generation || order != _stateRequest) return;
    if (volume == null || mute == null) {
      final older = await Future.wait([
        _optional('/menu_native/dynamic/tv_settings/audio/volume'),
        _optional('/menu_native/dynamic/tv_settings/audio/mute'),
      ]);
      volume ??= int.tryParse('${_first(older[0])['VALUE']}');
      mute ??= _bool(_first(older[1])['VALUE']);
    }
    final inputs = <String, String>{};
    for (final item
        in (replies[2]['ITEMS'] is List ? replies[2]['ITEMS'] : const [])) {
      if (item is! Map ||
          item['ENABLED'] == false ||
          item['CNAME'] == 'current_input')
        continue;
      final name = _str(item['NAME']), value = item['VALUE'];
      if (name.isNotEmpty)
        inputs[name] = value is Map && _str(value['NAME']).isNotEmpty
            ? _str(value['NAME'])
            : name;
    }
    if (epoch != _generation || order != _stateRequest) return;
    _inputs = inputs;
    _events.add(
      TvEvent(
        EventKind.readings,
        TvReadings(
          power: power,
          volume: volume != null && volume >= 0 && volume <= 100
              ? volume
              : null,
          mute: mute,
          input: _first(replies[3])['VALUE']?.toString(),
          inputs: Map.unmodifiable(inputs),
        ),
      ),
    );
  }

  @override
  Future<void> selectInput(String name) async {
    if (!_inputs.containsKey(name))
      throw const TvFailure(
        'This input has not been reported by the selected TV.',
      );
    final current = _first(await _get(currentInputPath));
    if (current['HASHVAL'] is! int || current['ENABLED'] == false)
      throw const TvFailure('The TV did not authorize an input change.');
    await _get(
      currentInputPath,
      body: {'REQUEST': 'MODIFY', 'HASHVAL': current['HASHVAL'], 'VALUE': name},
    );
    await refreshState();
  }

  Future<void> _send(int set, int code, KeyAction action) async {
    await _get(
      '/key_command/',
      body: {
        'KEYLIST': [
          {
            'CODESET': set,
            'CODE': code,
            'ACTION': switch (action) {
              KeyAction.click => 'KEYPRESS',
              KeyAction.press => 'KEYDOWN',
              KeyAction.release => 'KEYUP',
            },
          },
        ],
      },
    );
  }

  @override
  Future<void> key(RemoteKey key, [KeyAction action = KeyAction.click]) async {
    final code = vizioCode(key);
    if (code == null)
      throw const TvFailure('This control has no verified SmartCast command.');
    try {
      await _send(code.$1, code.$2, action);
    } on _ApiFailure catch (e) {
      if (action == KeyAction.click &&
          const {
            'INVALID_PARAMETER',
            'UNSUPPORTED',
            'NOT_SUPPORTED',
          }.contains(e.result)) {
        _events.add(TvEvent(EventKind.unsupportedKey, key));
      }
      rethrow;
    }
    if (action != KeyAction.press &&
        [
          RemoteKey.volumeUp,
          RemoteKey.volumeDown,
          RemoteKey.mute,
          RemoteKey.power,
          RemoteKey.source,
        ].contains(key))
      unawaited(_pollState());
  }

  @override
  Future<void> setPower(bool on) async {
    await _send(11, on ? 1 : 0, KeyAction.click);
    unawaited(_pollState());
  }

  @override
  Future<void> text(String text) async {
    final chars = text.codeUnits;
    if (chars.isEmpty ||
        chars.length > 256 ||
        chars.any((v) => v < 32 || v > 126))
      throw const TvFailure(
        'SmartCast accepts up to 256 printable ASCII characters in a TV text field.',
      );
    final epoch = _generation;
    for (var i = 0; i < chars.length; i += 8) {
      if (epoch != _generation)
        throw const TvFailure('The selected television changed.');
      await _get(
        '/key_command/',
        body: {
          'KEYLIST': [
            for (final code in chars.skip(i).take(8))
              {'CODESET': 0, 'CODE': code, 'ACTION': 'KEYPRESS'},
          ],
        },
      );
    }
  }

  @override
  Future<void> refreshApps() async {
    final value = _first(await _optional('/app/current'))['VALUE'];
    if (value is Map &&
        value['NAME_SPACE'] is int &&
        value['APP_ID'] is String &&
        RegExp(r'^[\w.-]{1,64}$').hasMatch(value['APP_ID'])) {
      final ns = value['NAME_SPACE'],
          id = value['APP_ID'],
          key = '$ns.$id',
          msg = value['MESSAGE'];
      if (ns != 0 && (msg == null || (msg is String && msg.length <= 1024))) {
        _apps[key] = {
          'NAME_SPACE': ns,
          'APP_ID': id,
          if (value.containsKey('MESSAGE')) 'MESSAGE': msg,
        };
      }
    }
    _events.add(
      TvEvent(EventKind.apps, [
        for (final id in _apps.keys)
          InstalledApp(
            'vizio.$id',
            smartCastAppNames[id] ??
                (id.startsWith('4.')
                    ? smartCastAppNames['2.' + id.substring(2)]
                    : null) ??
                'SmartCast app $id',
          ),
      ]),
    );
  }

  @override
  Future<void> launch(String id) async {
    final value = id.startsWith('vizio.') ? _apps[id.substring(6)] : null;
    if (value == null)
      throw const TvFailure(
        'This television has not reported that application.',
      );
    await _get('/app/launch', body: {'VALUE': value});
  }

  @override
  Future<void> wake(Television tv) =>
      throw const TvFailure('Use the saved television wake address.');
  @override
  Future<void> disconnect() async {
    ++_generation;
    _poll?.cancel();
    _polling = false;
    _peer = null;
    _auth = null;
    _inputs = {};
    _apps.clear();
    _unsupported.clear();
    await cancelPin();
  }
}

AudioNetwork makeAudioNetwork() => VizioAudioNetwork();

class VizioAudioNetwork implements AudioNetwork {
  VizioAudioNetwork({VizioProvider? transport})
    : transport = transport ?? VizioProvider(ports: const [9000, 7345]);
  final VizioProvider transport;
  @override
  Future<PairCandidate> probe(String host, {String? pin}) async {
    transport._validate(host);
    TvFailure? failure;
    for (final port in transport.ports) {
      try {
        final leaf = await transport._observe(host, port);
        if (pin != null && leaf != pin) {
          failure = const TvFailure(
            'Saved soundbar certificate changed. Verify the device before trusting it again.',
          );
          continue;
        }
        final peer = PairCandidate(
          Television(host: host, port: port, mode: LinkMode.smartcast),
          pin: leaf,
        );
        final info = VizioProvider._first(
          await transport._request(peer, VizioProvider.infoPath, audio: true),
        )['VALUE'];
        if (info is! Map) continue;
        final sys = info['SYSTEM_INFO'];
        final model = VizioProvider._str(
          (sys is Map ? sys['MODEL_NAME'] : null) ?? info['MODEL_NAME'],
        );
        final name = VizioProvider._str(info['NAME']);
        if (model.toUpperCase().startsWith('SP') ||
            name.toLowerCase().contains('crave'))
          continue;
        final settings = await transport._request(
          peer,
          '$audioRoot/audio',
          audio: true,
        );
        if (!audioItems(settings)
            .any((m) => m['CNAME'] is String && m['VALUE'] != null))
          continue;
        return PairCandidate(
          Television(
            host: host,
            port: port,
            mode: LinkMode.smartcast,
            model: model,
            name: name.isEmpty ? 'Vizio soundbar' : name,
          ),
          pin: leaf,
        );
      } on _ApiFailure catch (e) {
        if (e.auth)
          failure = const TvFailure(
            'This endpoint requires authorization. Use TV pairing for a television. This audio driver supports token-free SmartCast bars.',
          );
      } on Exception {
        continue;
      }
    }
    throw failure ??
        const TvFailure(
          'No SmartCast soundbar audio menu answered on ports 9000 or 7345.',
          retryable: true,
        );
  }

  @override
  AudioDevice open(PairCandidate target, {bool Function()? current}) =>
      SmartCastAudio((path, {body}) async {
        try {
          if (current?.call() == false)
            throw const TvFailure('Audio device selection changed.');
          return await transport._request(
            target,
            path,
            body: body,
            audio: true,
          );
        } on _ApiFailure catch (e) {
          if (body == null &&
              [
                'URI_NOT_FOUND',
                '404',
                'FAILURE',
                'ITEM_NOT_FOUND',
                'NOT_FOUND',
                'INVALID_PARAMETER',
              ].contains(e.result))
            throw UnsupportedError('Menu unavailable');
          rethrow;
        }
      });
}
