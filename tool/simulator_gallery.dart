// CI-only entry point. Product builds always launch lib/main.dart.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/engine/provider.dart';
import 'package:kriskontroller/main.dart' as product;
import 'package:kriskontroller/platform/device.dart';
import 'package:kriskontroller/ui/style.dart';

void main() async {
  if (Platform.environment['KK_GALLERY'] != '1') {
    product.main();
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  final root = Directory.systemTemp;
  File flag(String name) => File('${root.path}/kk-gallery-$name');
  Future<void> sleep(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> stage(String name) async {
    await flag(name).writeAsString('ready');
    final ack = flag('$name-ok');
    for (var i = 0; i < 500; i++) {
      if (await ack.exists()) return;
      await sleep(100);
    }
    throw StateError('Capture host timed out at ' + name);
  }

  try {
    final bridge = DeviceBridge();
    final before = RemoteController(makeProvider(), bridge);
    await before.init();
    final profile = before.saved.single;
    final grant = await bridge.readSecret(profile.id);
    if (profile.name != 'Migration fixture' ||
        before.current?.id != profile.id ||
        before.autoConnect ||
        before.theme != 6 ||
        before.motion != .62 ||
        before.glow != .57 ||
        before.haptics != 2 ||
        before.order != 1 ||
        before.favorites.first.name != 'guide' ||
        !before.sequences.containsKey('Evening') ||
        before.starred.single != 'Netflix' ||
        grant.pin != 'synthetic-upgrade-pin' ||
        grant.token != 'synthetic-upgrade-grant') {
      throw StateError(
        '1.0.1 application data did not survive the simulator over-install.',
      );
    }
    // Restore the isolated simulator to first launch after checking the old vault.
    before.dispose();
    await bridge.eraseSecret(profile.id);
    await bridge.store({});
    product.main();
    final ui = LiveWidgetController(WidgetsBinding.instance);
    Future<void> tap(String label) async {
      final target = find.byWidgetPredicate(
        (w) => w is Press && w.label == label,
      );
      for (var i = 0; i < 90 && target.evaluate().isEmpty; i++) {
        await sleep(100);
      }
      if (target.evaluate().isEmpty)
        throw StateError('Missing interaction: ' + label);
      await ui.ensureVisible(target.last);
      await sleep(160);
      await ui.tap(target.last);
      await sleep(450);
    }

    await sleep(4100);
    await stage('onboarding');
    await tap('Try offline demo');
    await sleep(600);
    await stage('remote');
    await tap('Devices tab');
    await tap('Run demo discovery');
    await sleep(850);
    await stage('discovery');
    await tap('Screening Room, Demo television');
    await tap('Request demo PIN');
    await stage('vizio-pairing');
    for (final n in ['2', '4', '6', '8']) {
      await tap('PIN ' + n);
    }
    await sleep(1700);
    await tap('Apps tab');
    await stage('apps');
    await tap('Studio tab');
    await tap('App settings, Motion, haptics, reconnection and demo');
    final replay = find.byWidgetPredicate(
      (w) => w is Press && w.label.startsWith('Replay startup'),
    );
    await ui.ensureVisible(replay.last);
    await sleep(300);
    await stage('record');
    // Recording starts at the host handshake. This tap exercises the real timeline.
    await ui.tap(replay.last);
    await sleep(2200);
    await flag('hero').writeAsString('ready');
    await sleep(1220);
    await stage('end');
    await flag('complete').writeAsString('done');
  } catch (e, stack) {
    await flag('error').writeAsString('$e\n$stack');
  }
}
