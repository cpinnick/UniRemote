import 'dart:async';
import 'dart:convert';

import 'package:kriskontroller/platform/device.dart';
import 'package:kriskontroller/engine/types.dart';

// Synthetic RFC 1918 hosts for the in-memory television provider.
String fixtureHost(int node) => '10.255.255.$node';

class LocalMemory extends DeviceBridge {
  LocalMemory([Map? seed]) : preferences = seed ?? {};
  Map preferences;
  bool available = true;
  int networkCalls = 0, browseCalls = 0, voiceCalls = 0;
  final vault = <String, Credential>{};
  @override
  bool get native => true;
  @override
  Future<Map> load() async => jsonDecode(jsonEncode(preferences)) as Map;
  @override
  Future<void> store(Map m) async {
    preferences = jsonDecode(jsonEncode(m));
  }

  @override
  Future<bool> network() async {
    networkCalls++;
    return available;
  }

  @override
  Future<Map<String, String>> browse() async {
    browseCalls++;
    return {fixtureHost(30): 'Fixture television', fixtureHost(31): ''};
  }

  @override
  Future<Credential> readSecret(String id) async =>
      vault[id] ?? const Credential();
  @override
  Future<void> writeSecret(String id, Credential value) async {
    vault[id] = value;
  }

  @override
  Future<void> eraseSecret(String id) async {
    vault.remove(id);
  }

  @override
  Future<String?> listen() async {
    voiceCalls++;
    return 'go home';
  }

  @override
  Future<void> stopVoice() async {}
}

class VirtualProvider implements TvProvider {
  final bus = StreamController<TvEvent>.broadcast(sync: true);
  int connections = 0, probes = 0, scans = 0;
  final List<(RemoteKey, KeyAction)> commands = [];
  TvFailure? nextFailure;
  @override
  Stream<TvEvent> get events => bus.stream;
  @override
  Future<Television?> identify(String host) async {
    scans++;
    return Television(host: host, name: 'Simulated TV', model: 'Fixture');
  }

  @override
  Future<PairCandidate> prepare(Television tv) async {
    probes++;
    return PairCandidate(tv, pin: 'fixture-pin');
  }

  @override
  Future<PairResult> connect(
    PairCandidate target,
    Credential credential,
  ) async {
    connections++;
    final failure = nextFailure;
    nextFailure = null;
    if (failure != null) throw failure;
    return PairResult(
      target.tv,
      Credential(pin: target.pin, token: 'fixture-only'),
    );
  }

  @override
  Future<void> disconnect() async {}
  @override
  Future<void> key(RemoteKey key, [KeyAction action = KeyAction.click]) async {
    commands.add((key, action));
  }

  @override
  Future<void> text(String text) async {}
  @override
  Future<void> refreshApps() async {}
  @override
  Future<void> launch(String id) async {}
  @override
  Future<void> wake(Television tv) async {}
}
