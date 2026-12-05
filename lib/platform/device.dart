import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../engine/types.dart';
import 'volatile_storage.dart'
    if (dart.library.js_interop) 'web_storage.dart'
    as browser;

class DeviceBridge {
  static const channel = MethodChannel('app.uniremote/device');
  bool get native => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  void Function(bool)? onNetwork;
  Future<Map> load() async {
    final raw = native
        ? await channel.invokeMethod<String>('load')
        : browser.read();
    if (raw == null) return {};
    final data = jsonDecode(raw);
    return data is Map ? data : {};
  }

  Future<void> store(Map value) async {
    final raw = jsonEncode(value);
    if (native) {
      await channel.invokeMethod<void>('store', raw);
    } else {
      browser.save(raw);
    }
  }

  Future<Credential> readSecret(String id) async {
    final value = await channel.invokeMethod<String>('readSecret', id);
    return value == null
        ? const Credential()
        : Credential.fromJson(jsonDecode(value));
  }

  Future<void> writeSecret(String id, Credential value) =>
      channel.invokeMethod<void>('writeSecret', {
        'id': id,
        'value': jsonEncode(value.toJson()),
      });
  Future<void> eraseSecret(String id) =>
      channel.invokeMethod<void>('eraseSecret', id);
  Future<bool> network() async {
    if (!native) return false;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'networkChanged' && call.arguments is bool)
        onNetwork?.call(call.arguments as bool);
    });
    return await channel.invokeMethod<bool>('network') ?? false;
  }

  Future<Map<String, String>> browse() async {
    if (!native) return {};
    return await channel.invokeMapMethod<String, String>('browse') ?? {};
  }

  Future<String?> listen() async =>
      native ? await channel.invokeMethod<String>('voice') : null;
  Future<void> stopVoice() async {
    if (native) await channel.invokeMethod<void>('stopVoice');
  }
}
