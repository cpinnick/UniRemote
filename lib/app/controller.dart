import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../engine/types.dart';
import '../audio/network.dart';
import '../audio/protocol.dart';
import '../audio/library.dart';
import '../engine/vizio_keys.dart';
import '../platform/device.dart';

part 'theater.dart';

enum Session { idle, approving, online, recovering }

const demoTV = Television(
  host: 'demo',
  name: 'Living Room',
  model: 'Samsung The Frame',
  firmware: 'Demo firmware',
);

const demoVizio = Television(
  host: 'demo-vizio',
  name: 'Screening Room',
  model: 'Vizio SmartCast',
  mode: LinkMode.smartcast,
  port: 7345,
  firmware: 'Demo firmware',
);
const motionNames = [
  'Reduced Motion',
  'Minimal',
  'Standard',
  'Enhanced',
  'Cinematic',
];
const motionValues = [0.0, .25, .5, .75, 1.0];

class RemoteController extends ChangeNotifier {
  RemoteController(this.provider, this.device) {
    _events = provider.events.listen(_event);
    device.onNetwork = _networkChange;
  }
  final TvProvider provider;
  final audioNetwork = makeAudioNetwork();
  final liveAudioLibrary = AudioLibrary(), demoAudioLibrary = AudioLibrary();
  final simulation = DemoAudio();
  AudioDevice? _audioDevice;
  int _audioEpoch = 0, _audioRevision = 0, _roomSelection = 0;
  Timer? _audioTimer;
  void _audioChanged() {
    if (!_closed) notifyListeners();
  }

  Map<String, AudioSetting> audioValues = {};
  final nearbyBars = <String, PairCandidate>{};
  final bluetoothBars = <String, String>{};
  String audioStatus = 'Offline', audioHighlight = '', bleStatus = '';
  List<String> audioLog = [];
  bool audioBusy = false, sceneBusy = false;
  final DeviceBridge device;
  late final StreamSubscription<TvEvent> _events;
  bool hydrated = false,
      onboarded = false,
      demo = false,
      autoConnect = true,
      reduced = false,
      keyboard = false,
      lan = false;
  bool demoPower = true,
      demoMuted = false,
      voiceBusy = false,
      scanning = false,
      appsBusy = false;
  int theme = 1, haptics = 1, volume = 18, channel = 7, order = 0;
  int? customAccent;
  double glow = .78, motion = 1, sensitivity = .5;
  String motionName = 'Cinematic', demoVizioName = 'Screening Room';
  bool demoIsVizio = false, demoVizioSaved = true;
  String? demoVizioMac;
  final favoriteTvs = <String>{};
  TvReadings readings = const TvReadings();
  int resumeSequence = 0;
  bool get backgrounded => _paused;
  List<Television> get demoTvs => [
    if (demoSaved) demoTV.edit(name: demoName, mac: demoMac),
    if (demoVizioSaved) demoVizio.edit(name: demoVizioName, mac: demoVizioMac),
  ];
  final declinedKeys = <RemoteKey>{};
  bool supports(RemoteKey key) =>
      !shown.vizio ||
      (vizioCode(key) != null && (demo || !declinedKeys.contains(key)));
  List<String> get inputNames =>
      demo ? ['HDMI 1', 'HDMI 2', 'SmartCast'] : readings.inputs.keys.toList();
  void setMotion(String name) {
    final index = motionNames.indexOf(name);
    if (index < 0) return;
    motionName = name;
    motion = motionValues[index];
    reduced = index == 0;
    persist();
  }

  void favoriteTv(Television tv) {
    if (!favoriteTvs.remove(tv.id)) favoriteTvs.add(tv.id);
    persist();
  }

  Future<void> chooseInput(String name) async {
    if (!inputNames.contains(name)) return;
    if (demo) {
      demoInput = name;
      signal('Demo input · ' + name);
      return;
    }
    try {
      await (provider as SmartCastControl).selectInput(name);
      signal('Input change accepted.');
    } catch (e) {
      signal(_message(e), error: true);
    }
  }

  Future<void> smartPower(bool on) async {
    if (demo) {
      demoPower = on;
      signal(on ? 'Demo TV awake.' : 'Demo TV in standby.');
      return;
    }
    try {
      await (provider as SmartCastControl).setPower(on);
      signal('Power command accepted.');
    } catch (e) {
      signal(_message(e), error: true);
    }
  }

  Future<void> beginPin(PairCandidate target) async {
    if (demo) return;
    final old = await device.readSecret(target.tv.id);
    if (old.pin != null && old.pin != target.pin)
      throw const TvFailure(
        'Certificate changed. Verify the TV and forget the old profile before pairing.',
      );
    await (provider as SmartCastControl).beginPin(target);
  }

  Future<void> cancelPin() async {
    if (!demo && provider is SmartCastControl)
      await (provider as SmartCastControl).cancelPin();
  }

  Future<bool> submitPin(PairCandidate target, String digits) async {
    if (demo) {
      if (digits != '2468')
        throw const TvFailure(
          'Demo PIN rejected. Use 2468 to approve this television.',
        );
      return pair(target);
    }
    final version = _session;
    final granted = await (provider as SmartCastControl).finishPin(digits);
    if (version != _session || _paused) return false;
    return pair(target, granted: granted);
  }

  String demoName = 'Living Room';
  String? demoMac;
  bool demoSaved = true;
  String digits = '';
  int priorChannel = 6;
  String demoInput = 'HDMI 1',
      demoActivity = 'Home',
      last = '',
      notice = '',
      lastProfile = '';
  bool isError = false;
  int noticeId = 0;
  final sequences = <String, List<RemoteKey>>{};
  bool runningSequence = false;
  final List<Television> saved = [], found = [];
  List<RemoteKey> favorites = [RemoteKey.back, RemoteKey.home, RemoteKey.mute];
  List<String> appOrder = services.map((s) => s.name).toList(),
      starred = ['Netflix', 'YouTube', 'Prime Video'];
  List<InstalledApp> installed = [];
  List<Service> _otherServices = [];
  Television? current;
  Session session = Session.idle;
  int _session = 0, _scan = 0, _retry = 0, _appRun = 0, _voiceRun = 0;
  bool _paused = false, _closed = false, _userDisconnected = false;
  Timer? _retryTimer;
  Future<void> _saving = Future.value();
  Television get shown => demo
      ? (demoIsVizio
            ? demoVizio.edit(name: demoVizioName, mac: demoVizioMac)
            : demoTV.edit(name: demoName, mac: demoMac))
      : current ?? const Television(host: '', name: 'Choose a TV');
  bool get active => demo ? demoPower : session == Session.online;
  bool get canHold => active && (demo || current?.mode != LinkMode.legacy);
  bool get textReady => demo ? demoPower : active && keyboard;
  bool get realSupported => device.native;
  List<Service> get sortedApps {
    final choices = {
      for (final s in services) s.shortcutId: s,
      if (!demo && active && installed.isNotEmpty)
        for (final s in _otherServices) s.shortcutId: s,
    };
    return [
      for (final id in appOrder)
        if (choices.remove(id) case final Service s) s,
      ...choices.values,
    ];
  }

  void moveAppUp(Service service) {
    final ids = sortedApps.map((s) => s.shortcutId).toList();
    final index = ids.indexOf(service.shortcutId);
    if (index <= 0) return;
    ids.removeAt(index);
    ids.insert(index - 1, service.shortcutId);
    appOrder = [...ids, ...appOrder.where((id) => !ids.contains(id))];
    persist();
  }

  bool _validShortcut(String id) =>
      services.any((s) => s.name == id) ||
      RegExp(r'^app/[A-Za-z0-9_.-]{1,120}$').hasMatch(id);
  List<InstalledApp> get apps => demo
      ? [
          for (final s in services.where(
            (v) =>
                !shown.vizio ||
                [
                  'Netflix',
                  'Prime Video',
                  'YouTube',
                  'Disney+',
                ].contains(v.name),
          ))
            InstalledApp(s.ids.first, s.name),
        ]
      : installed;
  void signal(String value, {bool error = false}) {
    if (_closed) return;
    notice = value;
    noticeId++;
    isError = error;
    notifyListeners();
  }

  Future<void> init() async {
    try {
      final m = await device.load();
      demoName = m['demoName'] is String ? m['demoName'] : 'Living Room';
      demoSaved = m['demoSaved'] != false;
      demoMac = cleanMac(m['demoMac'] as String?);
      demoPower = demoSaved;
      onboarded = m['onboarded'] == true;
      demo = m['demo'] == true;
      autoConnect = m['auto'] != false;
      reduced = m['reduced'] == true;
      theme = _integer(m['theme'], 1, 0, 7);
      haptics = _integer(m['haptics'], 1, 0, 2);
      order = _integer(m['layout'], 0, 0, 1);
      customAccent = m['accent'] is int ? m['accent'] as int : null;
      glow = _fraction(m['glow'], .78);
      motion = _fraction(m['motion'], 1);
      motionName = motionNames.contains(m['motionName'])
          ? m['motionName']
          : reduced
          ? motionNames.first
          : motionNames[(motion * 4).round()];
      sensitivity = _fraction(m['sensitivity'], .5);
      favoriteTvs.addAll(
        (m['favoriteTvs'] is List ? m['favoriteTvs'] as List : [])
            .whereType<String>(),
      );
      demoIsVizio = m['demoIsVizio'] == true;
      demoVizioSaved = m['demoVizioSaved'] != false;
      demoVizioName = m['demoVizioName'] is String
          ? m['demoVizioName']
          : 'Screening Room';
      demoVizioMac = cleanMac(m['demoVizioMac'] as String?);
      demoPower = demoIsVizio ? demoVizioSaved : demoSaved;
      lastProfile = m['lastProfile'] is String ? m['lastProfile'] : '';
      if (m['sequences'] case final Map stored) {
        for (final entry in stored.entries) {
          if (entry.key is! String || entry.value is! List) continue;
          final names = entry.value as List;
          final keys = [
            for (final n in names)
              RemoteKey.values.where((k) => k.name == n).firstOrNull,
          ];
          if (keys.isNotEmpty && keys.every((k) => k != null)) {
            sequences[entry.key] = keys.cast<RemoteKey>();
          }
        }
      }
      if (m['favorites'] is List) {
        favorites = [
          for (final k in RemoteKey.values)
            if ((m['favorites'] as List).contains(k.name)) k,
        ];
        final names = m['favorites'] as List;
        favorites.sort(
          (a, b) => names.indexOf(a.name).compareTo(names.indexOf(b.name)),
        );
      }
      if (m['appOrder'] is List) {
        final names = appOrder.toSet();
        appOrder = [
          ...(m['appOrder'] as List)
              .whereType<String>()
              .where(_validShortcut)
              .toSet(),
          ...names.where((n) => !(m['appOrder'] as List).contains(n)),
        ];
      }
      if (m['starred'] is List)
        starred = (m['starred'] as List)
            .whereType<String>()
            .where(_validShortcut)
            .toSet()
            .toList();
      for (final item in (m['profiles'] is List ? m['profiles'] : [])) {
        if (item is Map) {
          try {
            final tv = Television.fromJson(item);
            if (isLocalHost(tv.host) && !saved.any((p) => p.id == tv.id))
              saved.add(tv);
          } catch (_) {
            continue;
          }
        }
      }
      current = saved.where((v) => v.id == lastProfile).firstOrNull;
      if (m['audio'] is Map) liveAudioLibrary.restore(m['audio']);
      if (m['demoAudio'] is Map) demoAudioLibrary.restore(m['demoAudio']);
      if (demo) demoAudio();
    } catch (_) {
      notice = 'Preferences could not be read.';
      isError = true;
    }
    if (_closed) return;
    hydrated = true;
    notifyListeners();
    if (onboarded && !demo && device.native) {
      await _checkNetwork();
      if (autoConnect && lan) unawaited(reconnectBar());
      if (autoConnect && _mayRecover) unawaited(reconnect());
    }
  }

  static int _integer(dynamic v, int fallback, int min, int max) =>
      v is int ? v.clamp(min, max) : fallback;
  static double _fraction(dynamic v, double fallback) =>
      v is num ? v.toDouble().clamp(0, 1) : fallback;
  void persist() {
    if (_closed) return;
    notifyListeners();
    final snapshot = {
      'audio': liveAudioLibrary.toJson(),
      'demoAudio': demoAudioLibrary.toJson(),
      'sequences': {
        for (final entry in sequences.entries)
          entry.key: entry.value.map((k) => k.name).toList(),
      },
      'demoName': demoName,
      'demoSaved': demoSaved,
      'demoMac': demoMac,
      'onboarded': onboarded,
      'demo': demo,
      'auto': autoConnect,
      'reduced': reduced,
      'theme': theme,
      'haptics': haptics,
      'layout': order,
      'accent': customAccent,
      'glow': glow,
      'motion': motion,
      'motionName': motionName,
      'sensitivity': sensitivity,
      'favoriteTvs': favoriteTvs.toList(),
      'demoVizioSaved': demoVizioSaved,
      'demoIsVizio': demoIsVizio,
      'demoVizioName': demoVizioName,
      'demoVizioMac': demoVizioMac,
      'lastProfile': lastProfile,
      'favorites': favorites.map((k) => k.name).toList(),
      'appOrder': [...appOrder],
      'starred': [...starred],
      'profiles': saved.map((p) => p.toJson()).toList(),
    };
    _saving = _saving.then((_) => device.store(snapshot)).catchError((
      Object _,
    ) {
      signal('Preferences could not be saved.', error: true);
    });
  }

  Future<void> setDemo(bool value) async {
    _session++;
    _scan++;
    _appRun++;
    _voiceRun++;
    _retryTimer?.cancel();
    _userDisconnected = false;
    await provider.disconnect();
    if (_closed) return;
    resetAudio();
    demo = value;
    if (demo) demoAudio();
    onboarded = true;
    session = Session.idle;
    readings = const TvReadings();
    installed = [];
    found.clear();
    keyboard = false;
    voiceBusy = false;
    appsBusy = false;
    scanning = false;
    notice = '';
    last = '';
    demoPower = demoIsVizio ? demoVizioSaved : demoSaved;
    demoMuted = false;
    demoActivity = 'Home';
    demoInput = 'HDMI 1';
    persist();
    if (!demo) await _checkNetwork();
  }

  Future<void> checkNetwork() => _checkNetwork();
  void setAutomatic(bool value) {
    autoConnect = value;
    if (value && !demo && lan && !barReady) unawaited(reconnectBar());
    if (!value) {
      _retryTimer?.cancel();
      if (session == Session.recovering) session = Session.idle;
    } else if (_mayRecover && session == Session.idle) {
      _retry = 0;
      _schedule();
    }
    persist();
  }

  Future<void> _checkNetwork() async {
    try {
      lan = await device.network();
    } catch (_) {
      lan = false;
    }
    if (!_closed) notifyListeners();
  }

  Future<void> discover() async {
    final run = ++_scan;
    found.clear();
    nearbyBars.clear();
    scanning = true;
    notifyListeners();
    try {
      if (demo) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (run == _scan)
          found.addAll([
            demoTV.edit(name: demoName),
            demoVizio.edit(name: demoVizioName),
          ]);
        return;
      }
      if (!device.native)
        throw const TvFailure(
          'Local discovery is available in the iPhone app.',
        );
      await _checkNetwork();
      if (!lan)
        throw const TvFailure(
          'Connect your iPhone to the same Wi-Fi or Ethernet network as the TV.',
        );
      final hints = <String, String>{
        for (final tv in saved) tv.host: tv.vizio ? 'vizio:' + tv.name : '',
      };
      try {
        final advertised = await device.browse();
        for (final entry in advertised.entries) {
          if (entry.value.isNotEmpty || !hints.containsKey(entry.key))
            hints[entry.key] = entry.value;
        }
      } on PlatformException {
        signal(
          'Bonjour is unavailable. Enter the TV address or check Local Network permission.',
          error: true,
        );
      }
      for (final host in hints.keys.where(isLocalHost).take(32)) {
        if (run != _scan) return;
        final hint = hints[host]!;
        if (hint.startsWith('vizio:') || hint.startsWith('cast:')) {
          try {
            final peer = await audioNetwork.probe(host);
            if (run != _scan) return;
            nearbyBars[host] = peer;
            notifyListeners();
            continue;
          } on TvFailure {
            if (hint.startsWith('cast:')) continue;
          }
        }
        Television? tv;
        if (hint.startsWith('vizio:')) {
          try {
            tv = (await provider.prepare(
              Television(
                host: host,
                name: hint.substring(6),
                mode: LinkMode.smartcast,
              ),
            )).tv;
          } on TvFailure {
            continue;
          }
        } else {
          tv = await provider.identify(host);
          // Samsung-specific Bonjour service is a direct manufacturer advertisement.
          if (tv == null && hint.isNotEmpty)
            tv = Television(host: host, name: hint);
        }
        if (tv != null && run == _scan) {
          found.add(tv);
          notifyListeners();
        }
      }
    } catch (e) {
      if (run == _scan) signal(_message(e), error: true);
    } finally {
      if (run == _scan && !_closed) {
        scanning = false;
        notifyListeners();
      }
    }
  }

  Future<PairCandidate> prepare(Television tv) async {
    if (demo) return PairCandidate(tv.host.startsWith('demo') ? tv : shown);
    if (!device.native)
      throw const TvFailure('Pairing requires the iPhone app.');
    if (!isLocalHost(tv.host))
      throw const TvFailure('Enter a private local IPv4 address.');
    await _checkNetwork();
    if (!lan)
      throw const TvFailure('Connect to the television’s local network first.');
    return provider.prepare(tv);
  }

  Future<bool> pair(
    PairCandidate target, {
    bool remembered = false,
    Credential? granted,
  }) async {
    final run = ++_session;
    _retryTimer?.cancel();
    _userDisconnected = false;
    installed = [];
    keyboard = false;
    readings = const TvReadings();
    declinedKeys.clear();
    session = Session.approving;
    notice = '';
    notifyListeners();
    try {
      if (demo) {
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (run != _session) return false;
        demoPower = true;
        demoIsVizio = target.tv.vizio;
        if (demoIsVizio) {
          demoVizioSaved = true;
        } else {
          demoSaved = true;
        }
        demoInput = 'HDMI 1';
        demoMuted = false;
        session = Session.online;
        persist();
        signal('Demo TV paired.');
        return true;
      }
      final old = await device.readSecret(target.tv.id);
      if (run != _session) return false;
      if (old.pin != null && old.pin != target.pin)
        throw const TvFailure(
          'The certificate changed. Verify the television, forget its old profile, then pair again.',
        );
      final result = await provider.connect(target, granted ?? old);
      if (run != _session) return false;
      if (result.tv.protected)
        await device.writeSecret(target.tv.id, result.credential);
      if (run != _session) return false;
      final prior = saved.where((v) => v.id == target.tv.id).firstOrNull;
      current = result.tv.edit(
        name: prior?.name,
        mac: prior?.mac ?? result.tv.mac,
      );
      saved.removeWhere((s) => s.id == current!.id);
      saved.add(current!);
      lastProfile = current!.id;
      onboarded = true;
      session = Session.online;
      _retry = 0;
      persist();
      signal('Connected to ${current!.name}.');
      unawaited(refreshApps());
      return true;
    } catch (e) {
      if (run == _session) {
        await provider.disconnect();
        if (run != _session) return false;
        session = Session.idle;
        signal(_message(e), error: true);
        if (remembered && e is TvFailure && e.retryable) {
          _schedule();
        } else if (remembered) {
          _userDisconnected = true;
        }
      }
      return false;
    }
  }

  bool get _mayRecover =>
      !demo &&
      !_paused &&
      !_userDisconnected &&
      lan &&
      current != null &&
      current!.protected;
  Future<void> reconnect() async {
    final tv = current;
    if (tv == null ||
        !_mayRecover ||
        session == Session.approving ||
        session == Session.online)
      return;
    final run = _session;
    try {
      final cred = await device.readSecret(tv.id);
      if (run != _session || !_mayRecover) return;
      if (cred.pin == null) {
        signal(
          'Pair this television again to trust its certificate.',
          error: true,
        );
        return;
      }
      await pair(PairCandidate(tv, pin: cred.pin), remembered: true);
    } catch (e) {
      if (run == _session) signal(_message(e), error: true);
    }
  }

  void _schedule() {
    _retryTimer?.cancel();
    if (!autoConnect || !_mayRecover || _retry >= 4) {
      session = Session.idle;
      notifyListeners();
      return;
    }
    session = Session.recovering;
    notifyListeners();
    _retryTimer = Timer(Duration(seconds: 1 << _retry++), () {
      unawaited(reconnect());
    });
  }

  void _networkChange(bool online) {
    if (_closed || demo) return;
    lan = online;
    if (online && autoConnect && !_paused && !barReady)
      unawaited(reconnectBar());
    if (!online) {
      resetAudio();
      _session++;
      _retryTimer?.cancel();
      unawaited(provider.disconnect());
      session = Session.idle;
      readings = const TvReadings();
      installed = [];
      keyboard = false;
    } else if (autoConnect && _mayRecover && session == Session.idle) {
      _retry = 0;
      _schedule();
    }
    notifyListeners();
  }

  void lifecycle(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    if (!paused) resumeSequence++;
    if (paused) {
      _voiceRun++;
      voiceBusy = false;
      unawaited(device.stopVoice());
      _retryTimer?.cancel();
      if (!demo) {
        resetAudio();
        _session++;
        unawaited(provider.disconnect());
        session = Session.idle;
        readings = const TvReadings();
        installed = [];
        keyboard = false;
      }
    } else if (!demo && onboarded) {
      unawaited(_resume());
    }
    if (!_closed) notifyListeners();
  }

  Future<void> _resume() async {
    await _checkNetwork();
    if (autoConnect && lan) unawaited(reconnectBar());
    if (autoConnect && _mayRecover) {
      _retry = 0;
      await reconnect();
    }
  }

  void _event(TvEvent e) {
    if (demo || _closed) return;
    switch (e.kind) {
      case EventKind.readings:
        readings = e.value as TvReadings;
      case EventKind.unsupportedKey:
        declinedKeys.add(e.value as RemoteKey);
      case EventKind.apps:
        installed = e.value as List<InstalledApp>;
        _otherServices = [
          for (final item in installed)
            if (!services.any((s) => s.match([item]) != null))
              Service(
                item.name,
                String.fromCharCodes(item.name.trim().runes.take(2))
                    .toUpperCase(),
                0xff98bddb,
                [item.id],
                reported: true,
              ),
        ];
      case EventKind.keyboard:
        keyboard = e.value == true;
      case EventKind.error:
        signal(_message(e.value), error: true);
      case EventKind.revoked:
        _userDisconnected = true;
        _retryTimer?.cancel();
        session = Session.idle;
        readings = const TvReadings();
        installed = [];
        keyboard = false;
        signal(_message(e.value), error: true);
      case EventKind.lost:
        readings = const TvReadings();
        installed = [];
        keyboard = false;
        session = Session.idle;
        signal('Television disconnected.', error: true);
        _schedule();
    }
    notifyListeners();
  }

  Future<void> disconnect() async {
    _session++;
    _retryTimer?.cancel();
    _userDisconnected = true;
    await provider.disconnect();
    session = Session.idle;
    readings = const TvReadings();
    installed = [];
    keyboard = false;
    signal('Disconnected.');
  }

  Future<void> forget(Television tv) async {
    if (current?.id == tv.id) {
      await disconnect();
      current = null;
      lastProfile = '';
    }
    try {
      await device.eraseSecret(tv.id);
      saved.removeWhere((s) => s.id == tv.id);
      favoriteTvs.remove(tv.id);
      persist();
    } catch (_) {
      signal('Could not remove the saved pairing.', error: true);
    }
  }

  void editTv(Television tv, String name, String mac) {
    final trimmed = name.trim();
    if (trimmed.isEmpty ||
        (mac.trim().isNotEmpty && cleanMac(mac.trim()) == null))
      throw const TvFailure(
        'Enter a nickname and a valid unicast MAC address.',
      );
    final updated = Television(
      host: tv.host,
      name: trimmed,
      mode: tv.mode,
      port: tv.port,
      model: tv.model,
      firmware: tv.firmware,
      deviceId: tv.deviceId,
      mac: cleanMac(mac.trim()),
    );
    final idx = saved.indexWhere((v) => v.id == tv.id);
    if (idx < 0) return;
    saved[idx] = updated;
    if (current?.id == tv.id) current = updated;
    persist();
  }

  void feedback() {
    if (haptics == 0) return;
    if (haptics == 1) {
      HapticFeedback.selectionClick();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  Future<bool> press(RemoteKey k, [KeyAction action = KeyAction.click]) async {
    if (action != KeyAction.release) feedback();
    if (directVolume &&
        [
          RemoteKey.volumeUp,
          RemoteKey.volumeDown,
          RemoteKey.mute,
        ].contains(k)) {
      if (action == KeyAction.release) return true;
      if (activeRoom?.bar != bar?.host || !barReady) {
        signal('Linked soundbar is offline.', error: true);
        return false;
      }
      return audioKey(
        k == RemoteKey.volumeUp
            ? AudioKey.louder
            : k == RemoteKey.volumeDown
            ? AudioKey.quieter
            : AudioKey.toggleMute,
      );
    }
    try {
      if (!active)
        throw TvFailure(
          demo
              ? 'Wake the demo television first.'
              : 'Connect a television first.',
        );
      if (!supports(k))
        throw const TvFailure(
          'This control has no verified SmartCast command.',
        );
      if (!demo) {
        await provider.key(k, action);
      } else if (action != KeyAction.release) {
        switch (k) {
          case RemoteKey.power:
            demoPower = false;
          case RemoteKey.volumeUp:
            volume = (volume + 1).clamp(0, 100);
            demoMuted = false;
          case RemoteKey.volumeDown:
            volume = (volume - 1).clamp(0, 100);
            demoMuted = false;
          case RemoteKey.mute:
            demoMuted = !demoMuted;
          case RemoteKey.channelUp:
            priorChannel = channel;
            channel++;
            digits = '';
          case RemoteKey.previous:
            final old = channel;
            channel = priorChannel;
            priorChannel = old;
            digits = '';
          case RemoteKey.channelDown:
            priorChannel = channel;
            digits = '';
            channel = (channel - 1).clamp(1, 9999);
          case RemoteKey.hdmi1 ||
              RemoteKey.hdmi2 ||
              RemoteKey.hdmi3 ||
              RemoteKey.hdmi4 ||
              RemoteKey.tv:
            demoInput = k.label;
          default:
            if (RegExp(r'^[0-9]$').hasMatch(k.label)) {
              if (digits.length >= 4) digits = '';
              if (digits.isEmpty) priorChannel = channel;
              digits += k.label;
              channel = int.parse(digits);
            } else {
              digits = '';
            }
            demoActivity = k.label;
        }
      }
      if (action != KeyAction.release) {
        last = k.label;
        signal(demo ? 'Demo · ${k.label}' : 'Sent · ${k.label}');
      }
      return true;
    } catch (e) {
      signal(_message(e), error: true);
      return false;
    }
  }

  Future<void> runSequence(String name) async {
    final keys = sequences[name];
    if (runningSequence || keys == null || keys.isEmpty) return;
    if (!active) {
      signal('Connect or wake the TV first.', error: true);
      return;
    }
    final generation = _session;
    runningSequence = true;
    notifyListeners();
    try {
      for (var i = 0; i < keys.length; i++) {
        if (i > 0)
          await Future<void>.delayed(const Duration(milliseconds: 300));
        if (_closed || generation != _session || !active || _paused) return;
        if (!await press(keys[i])) return;
      }
      signal(demo ? 'Demo · $name' : 'Sequence sent · $name');
    } finally {
      runningSequence = false;
      if (!_closed) notifyListeners();
    }
  }

  Future<void> wake([Television? target]) async {
    if (demo) {
      demoPower = true;
      signal('Demo TV awake.');
      return;
    }
    final tv = target ?? current;
    if (tv == null) {
      signal('Choose a saved TV first.', error: true);
      return;
    }
    try {
      await provider.wake(tv);
      signal('Wake packet sent. Check the TV.');
      if (autoConnect &&
          tv.id == current?.id &&
          session == Session.idle &&
          tv.protected) {
        _userDisconnected = false;
        _retry = 0;
        _schedule();
      }
    } catch (e) {
      signal(_message(e), error: true);
    }
  }

  Future<void> sendText(String value) async {
    try {
      if (!textReady || value.trim().isEmpty)
        throw const TvFailure(
          'Select a compatible TV text field and enter some text.',
        );
      if (!demo) await provider.text(value);
      signal(demo ? 'Demo text entered.' : 'Text sent to the TV.');
    } catch (e) {
      signal(_message(e), error: true);
    }
  }

  Future<void> refreshApps() async {
    final run = ++_appRun;
    if (demo) {
      signal('Demo launcher refreshed.');
      return;
    }
    if (!active) return;
    appsBusy = true;
    notifyListeners();
    try {
      await provider.refreshApps();
    } catch (e) {
      if (run == _appRun) signal(_message(e), error: true);
    } finally {
      if (run == _appRun && !_closed) {
        appsBusy = false;
        notifyListeners();
      }
    }
  }

  Future<void> launch(Service s) async {
    try {
      final app = s.match(apps);
      if (!active || app == null)
        throw const TvFailure('This shortcut is unavailable.');
      feedback();
      if (!demo) {
        await provider.launch(app.id);
      } else {
        demoActivity = s.name;
      }
      signal(demo ? 'Demo · ${s.name}' : 'Launch requested · ${s.name}');
    } catch (e) {
      signal(_message(e), error: true);
    }
  }

  Future<void> voice({String? demoPhrase}) async {
    if (voiceBusy) return;
    if (!active) {
      signal('Connect or wake the TV first.', error: true);
      return;
    }
    final run = ++_voiceRun;
    voiceBusy = true;
    notifyListeners();
    try {
      final phrase = demo ? demoPhrase : await device.listen();
      if (run != _voiceRun || phrase == null) return;
      final key = spokenKey(phrase);
      if (key == null)
        throw const TvFailure(
          'Command not recognized. Try “volume up” or “go home”.',
        );
      await press(key);
    } catch (e) {
      if (run == _voiceRun) signal(_message(e), error: true);
    } finally {
      if (run == _voiceRun && !_closed) {
        voiceBusy = false;
        notifyListeners();
      }
    }
  }

  static String _message(Object? e) => e is TvFailure
      ? e.message
      : e is PlatformException
      ? (e.message ?? 'Device service unavailable.')
      : 'The operation could not be completed.';
  @override
  void dispose() {
    _closed = true;
    resetAudio();
    _session++;
    _scan++;
    _appRun++;
    _voiceRun++;
    device.onNetwork = null;
    _events.cancel();
    _retryTimer?.cancel();
    unawaited(provider.disconnect());
    super.dispose();
  }
}
