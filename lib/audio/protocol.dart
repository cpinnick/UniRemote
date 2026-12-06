import '../engine/types.dart';

enum AudioKey {
  louder(5, 1),
  quieter(5, 0),
  mute(5, 3),
  unmute(5, 2),
  toggleMute(5, 4),
  powerOn(11, 1),
  powerOff(11, 0);

  const AudioKey(this.set, this.code);
  final int set, code;
}

class AudioSetting {
  const AudioSetting(
    this.id,
    this.label,
    this.value, {
    this.min,
    this.max,
    this.step = 1,
    this.choices = const [],
    this.enabled = true,
  });
  final String id, label;
  final Object value;
  final int? min, max;
  final int step;
  final List<String> choices;
  final bool enabled;
  bool get numeric =>
      value is int &&
      min != null &&
      max != null &&
      max! > min! &&
      step > 0 &&
      (id != 'volume' || min! >= 0) &&
      (value as int) >= min! &&
      (value as int) <= max!;
  bool get writable => enabled && (numeric || choices.contains(value));
  bool accepts(Object candidate) =>
      writable &&
      (choices.contains(candidate) ||
          (numeric &&
              candidate is int &&
              candidate >= min! &&
              candidate <= max! &&
              (candidate - min!) % step == 0));
  AudioSetting updated(Object next) => AudioSetting(
    id,
    label,
    next,
    min: min,
    max: max,
    step: step,
    choices: choices,
    enabled: enabled,
  );
}

abstract interface class AudioDevice {
  Future<Map<String, AudioSetting>> read();
  Future<void> key(AudioKey key);
  Future<void> set(String id, Object value);
}

typedef SmartCastRequest = Future<Map> Function(String path, {Map? body});
const audioRoot = '/menu_native/dynamic/audio_settings';
const optionsRoot = '/menu_native/static/audio_settings';

List<Map> audioItems(Map reply) {
  final raw = reply['ITEMS'] ?? [reply['ITEM']];
  return raw is List ? raw.whereType<Map>().toList() : [];
}

bool audioEnabled(Map m) => !const {
  'FALSE',
  'NO',
  '0',
}.contains(m['ENABLED']?.toString().toUpperCase());
int? _integer(Object? v) => int.tryParse('$v');

class SmartCastAudio implements AudioDevice {
  SmartCastAudio(this.request);
  final SmartCastRequest request;
  Future<Map> optional(String path) async {
    try {
      return await request(path);
    } on UnsupportedError {
      return {};
    }
  }

  @override
  Future<Map<String, AudioSetting>> read() async {
    final data = await Future.wait([
      request('$audioRoot/audio'),
      optional('$optionsRoot/audio'),
      optional('$audioRoot/input'),
      optional('$audioRoot/input/current_input'),
      optional('/state/device/power_mode'),
    ]);
    final options = {
      for (final item in audioItems(data[1])) item['CNAME']: item,
    };
    final result = <String, AudioSetting>{};
    for (final row in audioItems(data[0])) {
      final id = row['CNAME'], value = row['VALUE'];
      if (id is! String ||
          !RegExp(r'^[a-zA-Z0-9_-]{1,80}$').hasMatch(id) ||
          (value is! String && value is! int))
        continue;
      final detail = {...row, ...?options[id]};
      final elements = detail['ELEMENTS'];
      result[id] = AudioSetting(
        id,
        row['NAME'] is String ? row['NAME'] : id.replaceAll('_', ' '),
        value,
        min: _integer(detail['MINIMUM']),
        max: _integer(detail['MAXIMUM']),
        step: _integer(detail['INCREMENT']) ?? 1,
        choices: elements is List ? elements.whereType<String>().toList() : [],
        enabled:
            audioEnabled(row) &&
            audioEnabled(detail) &&
            (row['HASHVAL'] != null || id == 'volume') &&
            !['T_READ_ONLY_V1'].contains(row['TYPE']),
      );
    }
    final current = audioItems(data[3])
        .where((m) => m['CNAME'] == 'current_input')
        .firstOrNull;
    final raw = current?['VALUE'],
        active = raw is Map ? raw['NAME'] ?? raw['name'] : raw;
    final inputs = [
      for (final r in audioItems(data[2]))
        if (r['CNAME'] != 'current_input' &&
            audioEnabled(r) &&
            r['NAME'] is String)
          r['NAME'] as String,
    ];
    if (active is String)
      result['@input'] = AudioSetting(
        '@input',
        'Input',
        active,
        choices: inputs,
        enabled: current?['HASHVAL'] != null,
      );
    final power = audioItems(data[4]).firstOrNull?['VALUE'];
    if ([0, 1, '0', '1'].contains(power))
      result['@power'] = AudioSetting(
        '@power',
        'Power',
        power.toString() == '1' ? 'On' : 'Standby',
      );
    return result;
  }

  @override
  Future<void> key(AudioKey key) async {
    await request(
      '/key_command/',
      body: {
        'KEYLIST': [
          {'CODESET': key.set, 'CODE': key.code, 'ACTION': 'KEYPRESS'},
        ],
      },
    );
  }

  @override
  Future<void> set(String id, Object value) async {
    final settings = await read(), item = settings[id];
    if (item == null || !item.accepts(value))
      throw const TvFailure('Value outside the current device capabilities.');
    if (item.value == value) return;
    final path = id == '@input'
        ? '$audioRoot/input/current_input'
        : '$audioRoot/audio/$id';
    Future<Map> leaf() async =>
        audioItems(await request(path))
            .where((m) => m['CNAME'] == (id == '@input' ? 'current_input' : id))
            .firstOrNull ??
        {};
    if (id == 'volume' && value is int) {
      var level = item.value as int;
      for (var i = 0; i < 128 && level != value; i++) {
        final up = level < value;
        await key(up ? AudioKey.louder : AudioKey.quieter);
        final next = (await leaf())['VALUE'];
        if (next is! int || next != level + (up ? 1 : -1))
          throw const TvFailure('Volume step could not be confirmed. Stopped.');
        level = next;
      }
      if (level != value)
        throw const TvFailure('Volume target was not reached.');
      return;
    }
    final row = await leaf();
    if (row['HASHVAL'] is! int || !audioEnabled(row))
      throw const TvFailure('The soundbar did not offer a writable setting.');
    await request(
      path,
      body: {'REQUEST': 'MODIFY', 'HASHVAL': row['HASHVAL'], 'VALUE': value},
    );
    var actual = (await leaf())['VALUE'];
    if (actual is Map) actual = actual['NAME'] ?? actual['name'];
    if (actual != value)
      throw const TvFailure(
        'Command accepted, but the requested value was not confirmed.',
      );
  }
}

class DemoAudio implements AudioDevice {
  final values = <String, AudioSetting>{
    'volume': const AudioSetting('volume', 'Volume', 18, min: 0, max: 31),
    for (final item in {
      'bass': 'Bass',
      'treble': 'Treble',
      'subwoofer': 'Subwoofer',
      'center': 'Center channel',
      'surround_level': 'Rear speakers',
      'height': 'Height speakers',
      'balance': 'Balance',
      'rear_balance': 'Rear balance',
      'dialogue': 'Dialogue',
    }.entries)
      item.key: AudioSetting(item.key, item.value, 0, min: -6, max: 6),
    'eq': const AudioSetting(
      'eq',
      'Equalizer',
      'Movie',
      choices: ['Movie', 'Music', 'Game', 'Direct'],
    ),
    for (final id in ['Night mode', 'Surround', 'Virtual:X', 'Volume leveling'])
      id: AudioSetting(id, id, 'Off', choices: const ['Off', 'On']),
    'delay': const AudioSetting(
      'delay',
      'Lip sync (ms)',
      0,
      min: 0,
      max: 200,
      step: 10,
    ),
    '@input': const AudioSetting(
      '@input',
      'Input',
      'HDMI eARC',
      choices: ['HDMI eARC', 'HDMI', 'Optical', 'Bluetooth', 'AUX', 'Wi-Fi'],
    ),
    '@power': const AudioSetting('@power', 'Power', 'On'),
    'mute': const AudioSetting('mute', 'Mute', 'Off', choices: ['On', 'Off']),
    'format': const AudioSetting('format', 'Audio format', 'Dolby Atmos'),
  };
  @override
  Future<Map<String, AudioSetting>> read() async => Map.of(values);
  @override
  Future<void> set(String id, Object value) async {
    final row = values[id];
    if (row == null || !row.accepts(value))
      throw const TvFailure('Unsupported simulated value.');
    values[id] = row.updated(value);
  }

  @override
  Future<void> key(AudioKey key) async {
    final level = values['volume']!.value as int;
    switch (key) {
      case AudioKey.louder:
        await set('volume', (level + 1).clamp(0, 31));
      case AudioKey.quieter:
        await set('volume', (level - 1).clamp(0, 31));
      case AudioKey.mute:
        await set('mute', 'On');
      case AudioKey.unmute:
        await set('mute', 'Off');
      case AudioKey.toggleMute:
        await set('mute', values['mute']!.value == 'Off' ? 'On' : 'Off');
      case AudioKey.powerOn || AudioKey.powerOff:
        values['@power'] = values['@power']!.updated(
          key == AudioKey.powerOn ? 'On' : 'Standby',
        );
    }
  }
}
