import 'dart:async';

import 'samsung.dart' show SamsungProvider;
import 'types.dart';
import 'vizio.dart';

TvProvider makeProvider() =>
    LocalTelevisions(SamsungProvider(), VizioProvider());

class LocalTelevisions implements TvProvider, SmartCastControl {
  LocalTelevisions(this.samsung, this.vizio) {
    for (final driver in [samsung, vizio]) {
      driver.events.listen((event) {
        if (identical(driver, _active)) _events.add(event);
      });
    }
  }
  final SamsungProvider samsung;
  final VizioProvider vizio;
  final _events = StreamController<TvEvent>.broadcast(sync: true);
  TvProvider? _active;
  int _epoch = 0;
  TvProvider _for(Television tv) => tv.vizio ? vizio : samsung;
  TvProvider get _session =>
      _active ?? (throw const TvFailure('Connect a television first.'));
  @override
  Stream<TvEvent> get events => _events.stream;
  @override
  Future<Television?> identify(String host) async =>
      await samsung.identify(host) ?? await vizio.identify(host);
  @override
  Future<PairCandidate> prepare(Television tv) => _for(tv).prepare(tv);
  @override
  Future<PairResult> connect(
    PairCandidate target,
    Credential credential,
  ) async {
    final epoch = ++_epoch, driver = _for(target.tv), old = _active;
    _active = null;
    if (old != null) await old.disconnect();
    if (epoch != _epoch) throw const TvFailure('Connection canceled.');
    _active = driver;
    return driver.connect(target, credential);
  }

  @override
  Future<void> disconnect() async {
    ++_epoch;
    _active = null;
    await Future.wait([samsung.disconnect(), vizio.disconnect()]);
  }

  @override
  Future<void> beginPin(PairCandidate target) => vizio.beginPin(target);
  @override
  Future<Credential> finishPin(String digits) => vizio.finishPin(digits);
  @override
  Future<void> cancelPin() => vizio.cancelPin();
  @override
  Future<void> selectInput(String name) => identical(_active, vizio)
      ? vizio.selectInput(name)
      : Future.error(const TvFailure('Select a SmartCast television.'));
  @override
  Future<void> setPower(bool on) => identical(_active, vizio)
      ? vizio.setPower(on)
      : Future.error(const TvFailure('Select a SmartCast television.'));
  @override
  Future<void> key(RemoteKey key, [KeyAction action = KeyAction.click]) =>
      _session.key(key, action);
  @override
  Future<void> text(String text) => _session.text(text);
  @override
  Future<void> refreshApps() => _session.refreshApps();
  @override
  Future<void> launch(String id) => _session.launch(id);
  @override
  Future<void> wake(Television tv) => samsung.wake(tv);
}
