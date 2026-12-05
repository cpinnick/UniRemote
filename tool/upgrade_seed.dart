// Simulator-only entry point built against the published 1.0.1 revision.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:kriskontroller/engine/types.dart';
import 'package:kriskontroller/platform/device.dart';
import 'package:kriskontroller/main.dart' as product;

void main() async {
  product.main();
  await WidgetsBinding.instance.endOfFrame;
  final bridge = DeviceBridge();
  final tv = Television(
    host: [10, 254, 253, 250].join('.'),
    name: 'Migration fixture',
  );
  await bridge.store({
    'onboarded': true,
    'demo': true,
    'auto': false,
    'lastProfile': tv.id,
    'profiles': [tv.toJson()],
    'theme': 6,
    'motion': .62,
    'glow': .57,
    'haptics': 2,
    'favorites': ['guide', 'back'],
    'starred': ['Netflix'],
    'layout': 1,
    'sequences': {
      'Evening': ['home', 'select'],
    },
  });
  await bridge.writeSecret(
    tv.id,
    const Credential(
      pin: 'synthetic-upgrade-pin',
      token: 'synthetic-upgrade-grant',
    ),
  );
  await Future<void>.delayed(const Duration(seconds: 1));
  await File('${Directory.systemTemp.path}/kk-seeded')
      .writeAsString('ready', flush: true);
}
