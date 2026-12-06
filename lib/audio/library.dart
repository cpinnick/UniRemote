import '../engine/types.dart';

enum VolumeRoute {
  television('Television'),
  direct('Soundbar'),
  cec('HDMI-CEC via TV');

  const VolumeRoute(this.label);
  final String label;
}

class TheaterRoom {
  TheaterRoom(this.name, this.tv, this.bar, this.route);
  final String name, tv, bar;
  VolumeRoute route;
  final scenes = <String, Map<String, String>>{};
  Map toJson() => {
    'name': name,
    'tv': tv,
    'bar': bar,
    'route': route.name,
    'scenes': scenes,
  };
  factory TheaterRoom.fromJson(Map data) {
    final room = TheaterRoom(
      data['name'] as String,
      data['tv'] as String,
      data['bar'] as String,
      VolumeRoute.values.byName(data['route']),
    );
    for (final entry in (data['scenes'] as Map? ?? {}).entries) {
      if (entry.key is String && entry.value is Map)
        room.scenes[entry.key] = Map<String, String>.from(entry.value);
    }
    return room;
  }
}

class AudioLibrary {
  final bars = <String, Television>{};
  final favorites = <String>{};
  final rooms = <String, TheaterRoom>{};
  final profiles = <String, Map<String, Map<String, Object>>>{};
  String preferred = '', roomName = '';
  TheaterRoom? get room => rooms[roomName];
  void restore(Map m) {
    preferred = m['preferred'] as String? ?? '';
    roomName = m['room'] as String? ?? '';
    for (final row in m['bars'] ?? []) {
      final bar = Television.fromJson(row);
      if (isLocalHost(bar.host)) bars[bar.host] = bar;
    }
    favorites.addAll((m['favorites'] as List? ?? []).whereType<String>());
    for (final row in m['rooms'] ?? []) {
      final r = TheaterRoom.fromJson(row);
      rooms[r.name] = r;
    }
    for (final device in (m['profiles'] as Map? ?? {}).entries) {
      profiles[device.key] = {
        for (final p in (device.value as Map).entries)
          p.key: Map<String, Object>.from(p.value),
      };
    }
  }

  Map toJson() => {
    'preferred': preferred,
    'room': roomName,
    'bars': bars.values.map((b) => b.toJson()).toList(),
    'favorites': favorites.toList(),
    'rooms': rooms.values.map((r) => r.toJson()).toList(),
    'profiles': profiles,
  };
}

const demoBar = Television(
  host: 'sim-audio',
  name: 'Cinema Array',
  model: 'Simulated Vizio 5.1.2',
  mode: LinkMode.smartcast,
);
