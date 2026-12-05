import 'dart:async';

enum LinkMode { secure, plain, legacy, smartcast }

enum RemoteKey {
  power('Power', 'POWER'),
  volumeUp('Volume up', 'VOLUP'),
  volumeDown('Volume down', 'VOLDOWN'),
  mute('Mute', 'MUTE'),
  channelUp('Channel up', 'CHUP'),
  channelDown('Channel down', 'CHDOWN'),
  previous('Previous channel', 'PRECH'),
  up('Up', 'UP'),
  down('Down', 'DOWN'),
  left('Left', 'LEFT'),
  right('Right', 'RIGHT'),
  select('OK', 'ENTER'),
  home('Home', 'HOME'),
  back('Back', 'RETURN'),
  exit('Exit', 'EXIT'),
  menu('Menu', 'MENU'),
  settings('Settings', 'MENU'),
  guide('Guide', 'GUIDE'),
  info('Info', 'INFO'),
  source('Source menu', 'SOURCE'),
  hdmi('HDMI', 'HDMI'),
  tv('Live TV', 'TV'),
  hdmi1('HDMI 1', 'HDMI1'),
  hdmi2('HDMI 2', 'HDMI2'),
  hdmi3('HDMI 3', 'HDMI3'),
  hdmi4('HDMI 4', 'HDMI4'),
  play('Play', 'PLAY'),
  pause('Pause', 'PAUSE'),
  stop('Stop', 'STOP'),
  rewind('Rewind', 'REWIND'),
  forward('Fast-forward', 'FF'),
  zero('0', '0'),
  one('1', '1'),
  two('2', '2'),
  three('3', '3'),
  four('4', '4'),
  five('5', '5'),
  six('6', '6'),
  seven('7', '7'),
  eight('8', '8'),
  nine('9', '9');

  const RemoteKey(this.label, this.code);
  final String label, code;
  String get wire => 'KEY_$code';
}

enum KeyAction {
  click('Click'),
  press('Press'),
  release('Release');

  const KeyAction(this.wire);
  final String wire;
}

class TvFailure implements Exception {
  const TvFailure(this.message, {this.retryable = false});
  final String message;
  final bool retryable;
  @override
  String toString() => message;
}

bool isLocalHost(String host) {
  final parts = host.split('.');
  if (parts.length != 4 ||
      parts.any((p) => !RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(p)))
    return false;
  final n = parts.map(int.parse).toList();
  if (n.any((v) => v > 255)) return false;
  return n[0] == 10 ||
      (n[0] == 192 && n[1] == 168) ||
      (n[0] == 172 && n[1] >= 16 && n[1] <= 31) ||
      (n[0] == 169 && n[1] == 254);
}

String? cleanMac(String? input) {
  final hex = (input ?? '').replaceAll(RegExp('[:-]'), '').toUpperCase();
  if (!RegExp(r'^[0-9A-F]{12}$').hasMatch(hex) ||
      hex == '000000000000' ||
      (int.parse(hex.substring(0, 2), radix: 16) & 1) != 0)
    return null;
  return List.generate(6, (i) => hex.substring(i * 2, i * 2 + 2)).join(':');
}

class Television {
  const Television({
    required this.host,
    this.name = 'Samsung TV',
    this.model = '',
    this.firmware = '',
    this.deviceId = '',
    this.port = 0,
    this.mac,
    this.mode = LinkMode.secure,
  });
  final String host, name, model, firmware, deviceId;
  final String? mac;
  final LinkMode mode;
  final int port;
  bool get vizio => mode == LinkMode.smartcast;
  bool get protected => vizio || mode == LinkMode.secure;
  String get brand => vizio ? 'Vizio' : 'Samsung';
  String get id => '${mode.name}@$host';
  Television edit({String? name, String? mac, int? port, LinkMode? mode}) =>
      Television(
        host: host,
        name: name ?? this.name,
        model: model,
        firmware: firmware,
        deviceId: deviceId,
        mac: mac ?? this.mac,
        mode: mode ?? this.mode,
        port: port ?? this.port,
      );
  Map<String, dynamic> toJson() => {
    'host': host,
    'name': name,
    'model': model,
    'firmware': firmware,
    'deviceId': deviceId,
    'mac': mac,
    'mode': mode.name,
    if (port > 0) 'port': port,
  };
  factory Television.fromJson(Map data) => Television(
    host: data['host'] as String,
    name: data['name'] as String? ?? 'Samsung TV',
    model: data['model'] as String? ?? '',
    firmware: data['firmware'] as String? ?? '',
    deviceId: data['deviceId'] as String? ?? '',
    mac: cleanMac(data['mac'] as String?),
    port: data['port'] is int ? data['port'] : 0,
    mode: LinkMode.values.byName(data['mode'] as String? ?? 'secure'),
  );
}

class Credential {
  const Credential({this.pin, this.token});
  final String? pin, token;
  Map<String, dynamic> toJson() => {'pin': pin, 'token': token};
  factory Credential.fromJson(Map data) =>
      Credential(pin: data['pin'] as String?, token: data['token'] as String?);
}

class PairCandidate {
  const PairCandidate(this.tv, {this.pin});
  final Television tv;
  final String? pin;
}

class InstalledApp {
  const InstalledApp(
    this.id,
    this.name, {
    this.deepLink = true,
    this.rest = false,
  });
  final String id, name;
  final bool deepLink, rest;
}

class Service {
  const Service(
    this.name,
    this.mark,
    this.color,
    this.ids, {
    this.reported = false,
  });
  final bool reported;
  String get shortcutId => reported ? 'app/${ids.first}' : name;
  final String name, mark;
  final int color;
  final List<String> ids;
  InstalledApp? match(Iterable<InstalledApp> installed) {
    for (final app in installed) {
      if (reported) {
        if (app.id == ids.first) return app;
        continue;
      }
      final normalized = app.name.toLowerCase().replaceAll(
        RegExp(r'[^a-z0-9]'),
        '',
      );
      if (ids.contains(app.id) ||
          normalized ==
              name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '') ||
          (name == 'Max' && normalized == 'hbomax') ||
          (name == 'Prime Video' && normalized == 'amazonprimevideo'))
        return app;
    }
    return null;
  }
}

const services = [
  Service('Netflix', 'N', 0xfff04255, ['3201907018807', '11101200001']),
  Service('YouTube', '▶', 0xffff5149, ['111299001912']),
  Service('Prime Video', 'prime', 0xff51c9ff, [
    '3201910019365',
    '3201512006785',
  ]),
  Service('Disney+', 'Disney+', 0xff8cb2ff, [
    '3202204027038',
    '3201901017640',
    '3202009021709',
  ]),
  Service('Hulu', 'hulu', 0xff45df97, ['3201601007625']),
  Service('Max', 'max', 0xff819bff, ['3202301029760', '3201601007230']),
  Service('Peacock', 'peacock', 0xffe8ce81, ['3202006020991']),
  Service('Paramount+', 'P+', 0xff92afff, ['3202110025305', '3201710014981']),
  Service('Apple TV', 'tv', 0xffeceff5, ['3201807016597']),
  Service('Spotify', 'Spotify', 0xff6bda8d, ['3201606009684']),
  Service('Samsung TV Plus', 'TV+', 0xffffa980, ['com.samsung.tvplus']),
];

enum EventKind {
  lost,
  revoked,
  error,
  apps,
  keyboard,
  readings,
  unsupportedKey,
}

class TvEvent {
  const TvEvent(this.kind, [this.value]);
  final EventKind kind;
  final Object? value;
}

class PairResult {
  const PairResult(this.tv, this.credential);
  final Television tv;
  final Credential credential;
}

class TvReadings {
  const TvReadings({
    this.power,
    this.volume,
    this.mute,
    this.input,
    this.inputs = const {},
  });
  final bool? power, mute;
  final int? volume;
  final String? input;
  final Map<String, String> inputs;
}

abstract interface class SmartCastControl {
  Future<void> beginPin(PairCandidate target);
  Future<Credential> finishPin(String digits);
  Future<void> cancelPin();
  Future<void> selectInput(String name);
  Future<void> setPower(bool on);
}

abstract interface class TvProvider {
  Stream<TvEvent> get events;
  Future<Television?> identify(String host);
  Future<PairCandidate> prepare(Television tv);
  Future<PairResult> connect(PairCandidate target, Credential credential);
  Future<void> disconnect();
  Future<void> key(RemoteKey key, [KeyAction action = KeyAction.click]);
  Future<void> text(String text);
  Future<void> refreshApps();
  Future<void> launch(String id);
  Future<void> wake(Television tv);
}

RemoteKey? spokenKey(String transcript) {
  final phrase = transcript
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9 ]'), '')
      .trim();
  const aliases = {
    'turn up the volume': RemoteKey.volumeUp,
    'turn down the volume': RemoteKey.volumeDown,
    'go back': RemoteKey.back,
    'go home': RemoteKey.home,
    'select': RemoteKey.select,
    'next channel': RemoteKey.channelUp,
    'last channel': RemoteKey.previous,
    'fast forward': RemoteKey.forward,
  };
  return aliases[phrase] ??
      RemoteKey.values
          .where((k) => k.label.toLowerCase().replaceAll('-', ' ') == phrase)
          .firstOrNull;
}
