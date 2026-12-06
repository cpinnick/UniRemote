import CoreBluetooth
import AVFoundation
import Darwin
import Flutter
import Network
import Security
import Speech
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var device: DeviceServices?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    device = DeviceServices(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

private final class DeviceServices {
  private let channel: FlutterMethodChannel
  private let monitor = NWPathMonitor()
  private var started = false
  private var localPath: Bool?
  private var waiting: [FlutterResult] = []
  private var search: TelevisionBrowser?
  private let audioBluetooth = AudioBluetooth()
  private let speech = LocalSpeech()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "app.uniremote/device", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, reply in
      self?.handle(call, reply)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ reply: @escaping FlutterResult) {
    switch call.method {
    case "load": reply(UserDefaults.standard.string(forKey: "preferences.v1"))
    case "store":
      guard let raw = call.arguments as? String else { reply(invalid()); return }
      UserDefaults.standard.set(raw, forKey: "preferences.v1")
      reply(nil)
    case "readSecret", "writeSecret", "eraseSecret":
      keychain(call, reply)
    case "network":
      if let value = localPath { reply(value); return }
      waiting.append(reply)
      if !started {
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
          let local = path.status == .satisfied && (path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet))
          DispatchQueue.main.async {
            guard let self = self else { return }
            let previous = self.localPath
            self.localPath = local
            let pending = self.waiting
            self.waiting.removeAll()
            pending.forEach { $0(local) }
            if previous != nil && previous != local { self.channel.invokeMethod("networkChanged", arguments: local) }
          }
        }
        monitor.start(queue: DispatchQueue(label: "app.uniremote.network"))
      }
    case "browse":
      search?.finish()
      let newSearch = TelevisionBrowser { [weak self] value in self?.search = nil; reply(value) }
      search = newSearch
      newSearch.start()
    case "bleScan": audioBluetooth.scan(reply)
    case "bleInspect": audioBluetooth.inspect(call.arguments as? String,reply)
    case "bleStop": audioBluetooth.stop(); reply(nil)
    case "voice": speech.listen(reply)
    case "stopVoice": speech.cancel(); reply(nil)
    default: reply(FlutterMethodNotImplemented)
    }
  }

  private func invalid() -> FlutterError {
    FlutterError(code: "argument", message: "Invalid local storage request.", details: nil)
  }
  private func keychain(_ call: FlutterMethodCall, _ reply: FlutterResult) {
    let fields = call.arguments as? [String: String]
    guard let id = (call.arguments as? String) ?? fields?["id"], !id.isEmpty else { reply(invalid()); return }
    do {
      switch call.method {
      case "writeSecret":
        guard let value = fields?["value"] else { reply(invalid()); return }
        try PairingVault.put(value, id: id)
      case "eraseSecret":
        try PairingVault.remove(id)
      default:
        reply(try PairingVault.read(id)); return
      }
      reply(nil)
    } catch {
      reply(FlutterError(code: "keychain", message: "Unlock the iPhone to access its pairing credentials.", details: nil))
    }
  }
}

enum PairingVault {
  private static func item(_ id: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: "app.uniremote.televisions", kSecAttrAccount as String: id]
  }
  private static func check(_ status: OSStatus) throws {
    if status != errSecSuccess { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
  }
  static func read(_ id: String) throws -> String? {
    var query = item(id)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var value: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &value)
    if status == errSecItemNotFound { return nil }
    try check(status)
    guard let data = value as? Data, let secret = String(data: data, encoding: .utf8) else {
      throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecDecode))
    }
    return secret
  }
  static func put(_ value: String, id: String) throws {
    let query = item(id)
    let changes: [String: Any] = [kSecValueData as String: Data(value.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
    let status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
    if status == errSecItemNotFound {
      try check(SecItemAdd(query.merging(changes) { _, new in new } as CFDictionary, nil))
    } else { try check(status) }
  }
  static func remove(_ id: String) throws {
    let status = SecItemDelete(item(id) as CFDictionary)
    if status != errSecItemNotFound { try check(status) }
  }
}

private final class TelevisionBrowser: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
  private var completion: FlutterResult?
  private var browsers: [NetServiceBrowser] = []
  private var services: [NetService] = []
  // An empty name indicates an AirPlay hint that still needs Samsung identification.
  private var addresses: [String: String] = [:]
  private var errors = 0
  init(_ completion: @escaping FlutterResult) { self.completion = completion }
  func start() {
    for type in ["_samsungmsf._tcp.", "_airplay._tcp.", "_viziocast._tcp.", "_googlecast._tcp."] {
      let browser = NetServiceBrowser()
      browsers.append(browser)
      browser.delegate = self
      browser.searchForServices(ofType: type, inDomain: "local.")
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self] in self?.finish() }
  }
  func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
    guard completion != nil, services.count < 48 else { return }
    services.append(service)
    service.delegate = self
    service.resolve(withTimeout: 2)
  }
  func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
    errors += 1
  }
  func netServiceDidResolveAddress(_ service: NetService) {
    for data in service.addresses ?? [] {
      guard data.count >= MemoryLayout<sockaddr_in>.size else { continue }
      var address = sockaddr_in()
      _ = withUnsafeMutableBytes(of: &address) { data.copyBytes(to: $0) }
      guard Int32(address.sin_family) == AF_INET else { continue }
      var ip = address.sin_addr
      var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
      let length = socklen_t(buffer.count)
      if inet_ntop(AF_INET, &ip, &buffer, length) != nil {
        let host = String(cString: buffer)
        if service.type.lowercased().contains("_viziocast.") {
          addresses[host] = "vizio:" + String(service.name.prefix(100))
        } else if service.type.lowercased().contains("_samsungmsf.") {
          addresses[host] = String(service.name.prefix(100))
        } else if service.type.lowercased().contains("_googlecast."), addresses[host] == nil, let data = service.txtRecordData(), let model = NetService.dictionary(fromTXTRecord: data)["md"], let label = String(data: model, encoding: .utf8), label.range(of: "vizio|sound ?bar|^SB[0-9]|^P514", options: [.regularExpression, .caseInsensitive]) != nil {
          addresses[host] = "cast:" + label
        } else if addresses[host] == nil && !service.type.lowercased().contains("_googlecast.") {
          addresses[host] = ""
        }
      }
    }
  }
  func finish() {
    guard let reply = completion else { return }
    completion = nil
    browsers.forEach { $0.delegate = nil; $0.stop() }
    services.forEach { $0.delegate = nil; $0.stop() }
    if errors == browsers.count && addresses.isEmpty {
      reply(FlutterError(code: "bonjour", message: "Check Local Network access in iPhone Settings.", details: nil))
    } else { reply(addresses) }
  }
}

private final class LocalSpeech {
  private var result: FlutterResult?
  private var engine: AVAudioEngine?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var recognizer: SFSpeechRecognizer?
  private var timeout: DispatchWorkItem?
  private var sessionID = UUID()
  private var partial = ""
  private var audioActive = false
  private func error(_ message: String) -> FlutterError { FlutterError(code: "voice", message: message, details: nil) }

  func listen(_ reply: @escaping FlutterResult) {
    guard result == nil else { reply(error("Voice recognition is already running.")); return }
    guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
          recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
      reply(error("On-device English recognition is unavailable on this iPhone.")); return
    }
    let id = UUID()
    sessionID = id
    result = reply
    self.recognizer = recognizer
    SFSpeechRecognizer.requestAuthorization { [weak self] state in
      DispatchQueue.main.async {
        guard let self = self, self.sessionID == id else { return }
        guard state == .authorized else { self.finish(self.error("Allow speech recognition in iPhone Settings to use voice control.")); return }
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
          DispatchQueue.main.async {
            guard self.sessionID == id else { return }
            guard allowed else { self.finish(self.error("Microphone access is required for voice commands.")); return }
            self.record(recognizer, id)
          }
        }
      }
    }
  }
  private func record(_ recognizer: SFSpeechRecognizer, _ id: UUID) {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode: .measurement)
      try session.setActive(true)
      audioActive = true
      let engine = AVAudioEngine()
      let request = SFSpeechAudioBufferRecognitionRequest()
      request.requiresOnDeviceRecognition = true
      request.shouldReportPartialResults = true
      request.taskHint = .confirmation
      let input = engine.inputNode
      let format = input.outputFormat(forBus: 0)
      guard format.sampleRate > 0, format.channelCount > 0 else { finish(error("No microphone input is available.")); return }
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
      self.engine = engine
      self.request = request
      engine.prepare()
      try engine.start()
      task = recognizer.recognitionTask(with: request) { [weak self] transcription, failure in
        DispatchQueue.main.async {
          guard let self = self, self.sessionID == id else { return }
          if let value = transcription { self.partial = value.bestTranscription.formattedString }
          if transcription?.isFinal == true { self.finish(self.partial) }
          else if failure != nil { self.finish(self.error("Speech recognition ended. Try again.")) }
        }
      }
      let deadline = DispatchWorkItem { [weak self] in
        guard let self = self, self.sessionID == id else { return }
        if self.partial.isEmpty { self.finish(self.error("No voice command heard.")) }
        else { self.finish(self.partial) }
      }
      timeout = deadline
      DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: deadline)
    } catch { finish(self.error("The iPhone microphone could not start.")) }
  }
  func cancel() { if result != nil { finish(nil) } }
  private func finish(_ value: Any?) {
    let reply = result
    result = nil
    sessionID = UUID()
    timeout?.cancel()
    timeout = nil
    engine?.stop()
    engine?.inputNode.removeTap(onBus: 0)
    request?.endAudio()
    task?.cancel()
    if audioActive { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    audioActive = false
    engine = nil; task = nil; request = nil; recognizer = nil; partial = ""
    reply?(value)
  }
}

// Diagnostics are opt-in. A nearby name is a discovery hint, never a command profile.
final class AudioBluetooth: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  private var central: CBCentralManager?
  private var scanResult: FlutterResult?
  private var inspection: FlutterResult?
  private var timeout: DispatchWorkItem?
  private var nearby: [String: CBPeripheral] = [:]
  private var target: CBPeripheral?
  private var outstanding = 0
  private var inventory: [String] = []

  private func error(_ message: String) -> FlutterError {
    FlutterError(code: "audioBluetooth", message: message, details: nil)
  }
  private func deadline(_ seconds: Double, _ work: @escaping () -> Void) {
    timeout?.cancel()
    let task = DispatchWorkItem(block: work)
    timeout = task
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: task)
  }
  func scan(_ reply: @escaping FlutterResult) {
    stop()
    scanResult = reply
    nearby.removeAll()
    deadline(25) { [weak self] in self?.finishScan("Bluetooth permission or radio timed out.") }
    if central == nil {
      central = CBCentralManager(delegate: self, queue: .main)
    } else if let central = central { centralManagerDidUpdateState(central) }
  }
  static func unavailableReason(_ state: CBManagerState) -> String? {
    switch state {
    case .unauthorized: return "Allow Bluetooth access for KrisKontroller in Settings."
    case .poweredOff: return "Turn Bluetooth on to find nearby soundbars."
    case .unsupported: return "This device does not support Bluetooth LE discovery."
    default: return nil
    }
  }
  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if central.state != .poweredOn, inspection != nil { finishInspection("Bluetooth connection interrupted.") }
    guard scanResult != nil else { return }
    if let reason = Self.unavailableReason(central.state) { finishScan(reason); return }
    switch central.state {
    case .poweredOn:
      central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
      deadline(4) { [weak self] in self?.finishScan(nil) }
    default: break
    }
  }
  func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
    let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
    guard scanResult != nil, name.localizedCaseInsensitiveContains("vizio") else { return }
    nearby[peripheral.identifier.uuidString] = peripheral
  }
  private func finishScan(_ issue: String?) {
    guard let reply = scanResult else { return }
    scanResult = nil
    timeout?.cancel()
    central?.stopScan()
    if let issue = issue { reply(error(issue)) }
    else { reply(nearby.mapValues { $0.name ?? "Vizio advertisement" }) }
  }
  func inspect(_ id: String?, _ reply: @escaping FlutterResult) {
    guard inspection == nil, scanResult == nil, central?.state == .poweredOn,
      let id = id, let peer = nearby[id] else { reply(error("Scan again and select a nearby Vizio device.")); return }
    inspection = reply
    target = peer
    peer.delegate = self
    inventory = []
    deadline(15) { [weak self] in self?.finishInspection("Service discovery timed out.") }
    central?.connect(peer, options: nil)
  }
  func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
    guard peripheral === target else { return }
    peripheral.discoverServices(nil)
  }
  func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
    if peripheral === target { finishInspection("Connection failed. Move closer and close other soundbar controllers.") }
  }
  func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
    if peripheral === target { finishInspection("Peripheral disconnected.") }
  }
  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    guard peripheral === target else { return }
    guard error == nil, let services = peripheral.services, !services.isEmpty else {
      finishInspection("No accessible GATT services."); return
    }
    outstanding = services.count
    services.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
  }
  func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
    guard peripheral === target else { return }
    guard error == nil else { finishInspection("Could not read the service inventory."); return }
    inventory.append(service.uuid.uuidString + " · " + (service.characteristics ?? []).map { $0.uuid.uuidString }.joined(separator: ", "))
    outstanding -= 1
    if outstanding == 0 { finishInspection(nil) }
  }
  private func finishInspection(_ issue: String?) {
    guard let reply = inspection else { return }
    inspection = nil
    timeout?.cancel()
    if let peer = target { target = nil; peer.delegate = nil; central?.cancelPeripheralConnection(peer) }
    if let issue = issue { reply(error(issue)) } else { reply(inventory.sorted().joined(separator: "\n")) }
  }
  func stop() { finishScan("Scan stopped."); finishInspection("Inspection stopped.") }
}
