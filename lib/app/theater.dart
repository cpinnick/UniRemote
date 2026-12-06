part of 'controller.dart';

extension TheaterControls on RemoteController {
  AudioLibrary get library => demo ? demoAudioLibrary : liveAudioLibrary;
  Television? get bar => demo ? demoBar : library.bars[library.preferred];
  Map<String, Map<String, Object>> get profilesForBar =>
      library.profiles.putIfAbsent(bar?.host ?? '', () => {});
  bool get barReady => _audioDevice != null;
  TheaterRoom? get activeRoom =>
      library.room?.tv == shown.id ? library.room : null;
  bool get directVolume => activeRoom?.route == VolumeRoute.direct;
  void resetAudio() {
    _audioTimer?.cancel();
    _audioEpoch++;
    _audioDevice = null;
    audioValues = {};
    audioBusy = false;
    audioLog = [];
    audioStatus = 'Offline';
    nearbyBars.clear();
    bluetoothBars.clear();
  }

  void _observeAudio() {
    _audioTimer?.cancel();
    if (demo ||
        _paused ||
        _closed ||
        !device.native ||
        library.preferred.isEmpty)
      return;
    _audioTimer = Timer(const Duration(seconds: 18), () async {
      final epoch = _audioEpoch,
          revision = _audioRevision,
          driver = _audioDevice;
      try {
        if (!audioBusy && !sceneBusy) {
          if (driver == null) {
            if (autoConnect && lan) await reconnectBar();
          } else {
            final fresh = await driver.read();
            if (epoch == _audioEpoch &&
                revision == _audioRevision &&
                !audioBusy) {
              audioValues = fresh;
              audioStatus = 'Connected';
              _audioChanged();
            }
          }
        }
      } catch (e) {
        if (epoch == _audioEpoch && revision == _audioRevision) {
          _audioDevice = null;
          audioValues = {};
          audioStatus = e.toString();
          _audioChanged();
        }
      } finally {
        if (epoch == _audioEpoch) _observeAudio();
      }
    });
  }

  void demoAudio() {
    _audioDevice = simulation;
    audioValues = Map.of(simulation.values);
    audioStatus = 'Simulated connection';
    if (demoAudioLibrary.rooms.isEmpty) {
      final r = TheaterRoom(
        'Screening Room',
        shown.id,
        demoBar.host,
        VolumeRoute.direct,
      );
      r.scenes.addAll({
        'Movie Night': {
          'tv': 'On',
          'bar': 'On',
          'input': 'HDMI eARC',
          'profile': 'Cinema Experience',
        },
        'Music': {
          'bar': 'On',
          'input': 'Bluetooth',
          'profile': 'Music Listening',
        },
        'Gaming': {'tvInput': 'HDMI 2', 'profile': 'Gaming'},
        'Goodnight': {'tv': 'Off', 'bar': 'Off'},
      });
      demoAudioLibrary.rooms[r.name] = r;
      // The TV remote keeps its original target until the owner selects a room.
      final profiles = profilesForBar;
      profiles.putIfAbsent(
        'Cinema Experience',
        () => {'eq': 'Movie', 'subwoofer': 2},
      );
      profiles.putIfAbsent('Music Listening', () => {'eq': 'Music'});
      profiles.putIfAbsent('Gaming', () => {'eq': 'Game'});
    }
  }

  Future<bool> connectBar(PairCandidate peer, {bool trust = false}) async {
    if (demo || _paused || !device.native) return false;
    final epoch = ++_audioEpoch;
    _audioDevice = null;
    audioValues = {};
    audioBusy = true;
    audioStatus = 'Connecting';
    _audioChanged();
    try {
      final id = 'audio@' + peer.tv.host, secret = await device.readSecret(id);
      if (secret.pin != null && peer.pin != secret.pin)
        throw const TvFailure(
          'Soundbar certificate changed. Verify identity and remove the previous pairing first.',
        );
      if (secret.pin == null && !trust)
        throw const TvFailure('Review the soundbar fingerprint first.');
      final driver = audioNetwork.open(
        peer,
        current: () => epoch == _audioEpoch && !_closed && !_paused && !demo,
      );
      final values = await driver.read();
      if (epoch != _audioEpoch || _closed) return false;
      if (secret.pin == null)
        await device.writeSecret(id, Credential(pin: peer.pin));
      if (epoch != _audioEpoch || _closed) return false;
      final prior = library.bars[peer.tv.host];
      library.bars[peer.tv.host] = peer.tv.edit(name: prior?.name);
      library.preferred = peer.tv.host;
      _audioDevice = driver;
      audioValues = values;
      audioStatus = 'Connected';
      _observeAudio();
      persist();
      return true;
    } catch (e) {
      if (epoch == _audioEpoch) {
        audioStatus = e.toString();
        if (e is TvFailure && e.retryable) _observeAudio();
      }
      return false;
    } finally {
      if (epoch == _audioEpoch && !_closed) {
        audioBusy = false;
        _audioChanged();
      }
    }
  }

  Future<void> reconnectBar([String? host]) async {
    final address = host ?? library.preferred;
    if (demo ||
        address.isEmpty ||
        _paused ||
        !device.native ||
        (audioBusy && host == null))
      return;
    final epoch = ++_audioEpoch;
    if (library.bars.containsKey(address)) library.preferred = address;
    _audioDevice = null;
    audioValues = {};
    audioBusy = true;
    audioStatus = 'Connecting';
    persist();
    try {
      final secret = await device.readSecret('audio@' + address);
      if (secret.pin == null)
        throw const TvFailure('Pair this soundbar again.');
      final peer = await audioNetwork.probe(address, pin: secret.pin);
      if (epoch == _audioEpoch && !_closed) await connectBar(peer);
    } catch (e) {
      if (epoch == _audioEpoch) {
        audioStatus = e.toString();
        if (e is TvFailure && e.retryable) _observeAudio();
      }
    } finally {
      if (epoch == _audioEpoch && !_closed) {
        audioBusy = false;
        _audioChanged();
      }
    }
  }

  Future<bool> audioAction(
    Future<void> Function(AudioDevice) action,
    String label,
  ) async {
    final driver = _audioDevice, epoch = _audioEpoch;
    if (driver == null || audioBusy) return false;
    _audioRevision++;
    audioBusy = true;
    _audioChanged();
    try {
      await action(driver);
      if (epoch != _audioEpoch) return false;
      final fresh = await driver.read();
      if (epoch != _audioEpoch) return false;
      audioValues = fresh;
      audioStatus = demo ? 'Simulated connection' : 'Connected';
      audioHighlight = label;
      signal((demo ? 'Simulated · ' : 'Soundbar accepted · ') + label);
      return true;
    } catch (e) {
      if (epoch == _audioEpoch) {
        audioStatus = e.toString();
        if (e is TvFailure && e.retryable) {
          _audioDevice = null;
          audioValues = {};
        }
        signal(audioStatus, error: true);
      }
      return false;
    } finally {
      if (epoch == _audioEpoch && !_closed) {
        audioBusy = false;
        _audioChanged();
      }
    }
  }

  Future<bool> audioKey(AudioKey key) =>
      audioAction((d) => d.key(key), key.name);
  Future<bool> adjust(String id, Object value) =>
      audioAction((d) => d.set(id, value), id);
  void saveProfile(String name) {
    if (name.trim().isEmpty || !barReady) return;
    profilesForBar[name] = {
      for (final row in audioValues.values)
        if (row.writable && !row.id.startsWith('@')) row.id: row.value,
    };
    persist();
  }

  Future<List<String>> applyProfile(String name) async {
    final profile = profilesForBar[name], log = <String>[], epoch = _audioEpoch;
    if (profile == null || profile.isEmpty)
      return ['Failed · profile unavailable'];
    for (final row in profile.entries) {
      if (epoch != _audioEpoch || _paused) {
        log.add('Stopped · device changed');
        break;
      }
      if (audioValues[row.key]?.accepts(row.value) != true) {
        log.add('Skipped · ' + row.key + ' unavailable');
        continue;
      }
      final ok = await adjust(row.key, row.value);
      log.add(
        (ok ? (demo ? 'Simulated' : 'Confirmed') : 'Failed') + ' · ' + row.key,
      );
    }
    if (epoch != _audioEpoch) return log;
    final completed = log
        .where(
          (line) =>
              line.startsWith('Confirmed') || line.startsWith('Simulated'),
        )
        .length;
    final outcome = completed == log.length
        ? 'Applied'
        : completed == 0
        ? 'Failed'
        : 'Partially applied';
    audioLog = [(demo ? 'Simulated · ' : '') + outcome + ' · ' + name, ...log];
    if (!_closed) _audioChanged();
    return log;
  }

  Future<bool> selectRoom(TheaterRoom room) async {
    final tv = (demo ? demoTvs : saved)
        .where((v) => v.id == room.tv)
        .firstOrNull;
    if (tv == null) {
      signal('Room television is unavailable.', error: true);
      return false;
    }
    if (demo) {
      if (shown.id != tv.id && !await pair(await prepare(tv))) return false;
      library.roomName = room.name;
      persist();
      return true;
    }
    // Select the saved endpoints independently. An offline TV must not prevent a music scene.
    final generation = ++_roomSelection;
    if (current?.id != tv.id) {
      await disconnect();
      if (_closed || _paused || demo || generation != _roomSelection)
        return false;
      current = tv;
      lastProfile = tv.id;
    }
    library.roomName = room.name;
    persist();
    final selectedSession = _session;
    Future<void> openTelevision() async {
      if (active) return;
      try {
        final target = await prepare(tv);
        if (_closed ||
            _paused ||
            demo ||
            generation != _roomSelection ||
            selectedSession != _session)
          return;
        await pair(target, remembered: true);
      } catch (e) {
        if (generation == _roomSelection && !_closed)
          signal(e.toString(), error: true);
      }
    }

    await Future.wait([
      openTelevision(),
      if (room.bar.isNotEmpty && (bar?.host != room.bar || !barReady))
        reconnectBar(room.bar),
    ]);
    return true;
  }

  Future<void> scene(Map<String, String> steps) async {
    final room = activeRoom, log = <String>[], epoch = _audioEpoch;
    if (room == null || sceneBusy) return;
    sceneBusy = true;
    audioLog = [];
    _audioChanged();
    try {
      for (final op in ['tv', 'bar', 'tvInput', 'input', 'profile']) {
        final target = steps[op];
        if (target == null || target.isEmpty) continue;
        if (_paused || _closed || activeRoom != room || epoch != _audioEpoch) {
          log.add('Stopped · room changed');
          break;
        }
        bool ok = false;
        if (op == 'tv') {
          if (demo || shown.vizio) {
            await smartPower(target == 'On');
            ok = !isError;
          } else if (target == 'On' && shown.mac != null) {
            await wake();
            ok = !isError;
          } else {
            log.add('Skipped · discrete Samsung power unavailable');
            continue;
          }
        } else if (op == 'tvInput') {
          if ((demo || shown.vizio) && inputNames.contains(target)) {
            await chooseInput(target);
            ok = !isError;
          } else if (!shown.vizio) {
            final key = [
              RemoteKey.hdmi1,
              RemoteKey.hdmi2,
              RemoteKey.hdmi3,
              RemoteKey.hdmi4,
            ].where((k) => k.label == target).firstOrNull;
            if (key != null) ok = await press(key);
          }
        } else if (room.bar.isEmpty || room.bar != bar?.host || !barReady) {
          log.add('Skipped · linked soundbar offline');
          continue;
        } else if (op == 'bar') {
          ok = await audioKey(
            target == 'On' ? AudioKey.powerOn : AudioKey.powerOff,
          );
        } else if (op == 'input') {
          ok = await adjust('@input', target);
        } else {
          log.addAll(await applyProfile(target));
          continue;
        }
        log.add(
          (ok ? (demo ? 'Simulated' : 'Sent') : 'Failed') +
              ' · ' +
              op +
              ' ' +
              target,
        );
      }
    } finally {
      sceneBusy = false;
      audioLog = log;
      if (!_closed) _audioChanged();
    }
  }
}
