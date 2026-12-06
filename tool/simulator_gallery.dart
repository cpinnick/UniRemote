// CI-only entry point. Product builds always launch lib/main.dart.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:kriskontroller/app/controller.dart';
import 'package:kriskontroller/engine/provider.dart';
import 'package:kriskontroller/main.dart' as product;
import 'package:kriskontroller/platform/device.dart';
import 'package:kriskontroller/ui/style.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = Directory.systemTemp;
  File flag(String name) => File('${root.path}/kk-gallery-$name');
  Future<void> sleep(int ms) =>
      Future<void>.delayed(Duration(milliseconds: ms));
  Future<void> stage(String name) async {
    debugPrint('Gallery reached ' + name);
    await flag(name).writeAsString('ready');
    final ack = flag('$name-ok');
    for (var i = 0; i < 500; i++) {
      if (await ack.exists()) return;
      await sleep(100);
    }
    throw StateError('Capture host timed out at ' + name);
  }

  try {
    await flag('started').writeAsString('ready', flush: true);
    final bridge = DeviceBridge();
    final before = RemoteController(makeProvider(), bridge);
    // The native implicit engine registers the bridge while presenting its
    // first Flutter view. Read the old vault through the normal app startup.
    runApp(product.KrisKontrollerApp(controller: before));
    await WidgetsBinding.instance.endOfFrame;
    for (var i = 0; i < 250 && !before.hydrated; i++) {
      await sleep(80);
    }
    if (!before.hydrated)
      throw StateError('The upgraded app did not load its preferences.');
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
    await flag('migrated').writeAsString('verified', flush: true);
    runApp(const SizedBox());
    await WidgetsBinding.instance.endOfFrame;
    before.dispose();
    await bridge.eraseSecret(profile.id);
    await bridge.store({});
    product.main();
    Element? control(String label) {
      Element? match;
      void visit(Element node) {
        final w = node.widget;
        if (w is Press &&
            w.onTap != null &&
            (w.label == label || w.label.startsWith(label + ', ')))
          match = node;
        node.visitChildren(visit);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(visit);
      return match;
    }

    Future<Element> reveal(String label) async {
      for (var i = 0; i < 120; i++) {
        if (control(label) case final Element node) {
          await Scrollable.ensureVisible(node, alignment: .5);
          return node;
        }
        await sleep(90);
      }
      throw StateError('Missing interaction: ' + label);
    }

    Future<void> tap(String label) async {
      final node = await reveal(label);
      (node.widget as Press).onTap!();
      await sleep(500);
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
    await tap('Audio tab');
    await stage('audio-center');
    await stage('audio-record');
    await tap('Louder');
    await tap('Mute');
    await tap('Music');
    await tap('Advanced audio');
    await sleep(900);
    await tap('Home Theater');
    await tap('Screening Room');
    await sleep(1000);
    await stage('home-theater');
    await tap('Movie Night');
    await sleep(850);
    await stage('audio-end');
    await tap('Studio tab');
    await tap('App settings, Motion, haptics, reconnection and demo');
    final replay = await reveal('Replay startup');
    await sleep(300);
    await stage('record');
    // Recording starts at the host handshake. This tap exercises the real timeline.
    (replay.widget as Press).onTap!();
    await sleep(2200);
    await flag('hero').writeAsString('ready');
    await sleep(1220);
    await stage('end');
    await flag('complete').writeAsString('done');
  } catch (e, stack) {
    await flag('error').writeAsString('$e\n$stack');
  }
}
