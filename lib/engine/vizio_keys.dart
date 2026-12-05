import 'types.dart';

// Wire values documented by the SmartCast API and vizaio. Numerals use the
// printable keyboard codes accepted by tuner and text fields.
const vizioKeys = <RemoteKey, (int, int)>{
  RemoteKey.power: (11, 2),
  RemoteKey.volumeUp: (5, 1),
  RemoteKey.volumeDown: (5, 0),
  RemoteKey.mute: (5, 4),
  RemoteKey.channelUp: (8, 1),
  RemoteKey.channelDown: (8, 0),
  RemoteKey.previous: (8, 2),
  RemoteKey.up: (3, 8),
  RemoteKey.down: (3, 0),
  RemoteKey.left: (3, 1),
  RemoteKey.right: (3, 7),
  RemoteKey.select: (3, 2),
  RemoteKey.home: (4, 15),
  RemoteKey.back: (4, 0),
  RemoteKey.exit: (9, 0),
  RemoteKey.menu: (4, 8),
  RemoteKey.settings: (4, 8),
  RemoteKey.info: (4, 6),
  RemoteKey.guide: (4, 4),
  RemoteKey.source: (7, 1),
  RemoteKey.forward: (2, 0),
  RemoteKey.rewind: (2, 1),
  RemoteKey.pause: (2, 2),
  RemoteKey.play: (2, 3),
};
(int, int)? vizioCode(RemoteKey key) => int.tryParse(key.label) == null
    ? vizioKeys[key]
    : (0, key.label.codeUnitAt(0));

const smartCastAppNames = {
  '3.1': 'Netflix',
  '5.1': 'YouTube',
  '2.4': 'Prime Video',
  '2.75': 'Disney+',
  '2.3': 'Hulu',
  '2.128': 'Max',
  '2.88': 'Peacock',
  '2.37': 'Paramount+',
  '3.4': 'Apple TV',
};
