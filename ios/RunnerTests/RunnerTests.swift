import Foundation
import CoreBluetooth
import Flutter
import Security
import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
  func testReadsAnExistingPairingFromTheVersionOneKeychainService() throws {
    let id = "upgrade-fixture." + UUID().uuidString
    let record = #"{"pin":"fixture-pin","token":"fixture-token"}"#
    let item: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "app.uniremote.televisions",
      kSecAttrAccount as String: id
    ]
    let value = item.merging([kSecValueData as String: Data(record.utf8)]) { _, new in new }
    XCTAssertEqual(SecItemAdd(value as CFDictionary, nil), errSecSuccess)
    defer { SecItemDelete(item as CFDictionary) }
    XCTAssertEqual(try PairingVault.read(id), record)
  }

  func testPairingVaultCreatesRotatesAndForgetsOneProfile() throws {
    let id = "test." + UUID().uuidString
    let other = id + ".second"
    defer { try? PairingVault.remove(id); try? PairingVault.remove(other) }
    XCTAssertNil(try PairingVault.read(id))
    try PairingVault.put("first fixture", id: id)
    try PairingVault.put("separate fixture", id: other)
    try PairingVault.put("rotated fixture", id: id)
    XCTAssertEqual(try PairingVault.read(id), "rotated fixture")
    try PairingVault.remove(id)
    XCTAssertNil(try PairingVault.read(id))
    XCTAssertEqual(try PairingVault.read(other), "separate fixture")
  }

  func testBluetoothPermissionAndConnectionLifecycle() {
    XCTAssertNil(AudioBluetooth.unavailableReason(.poweredOn))
    XCTAssertNotNil(AudioBluetooth.unavailableReason(.unauthorized))
    XCTAssertNotNil(AudioBluetooth.unavailableReason(.poweredOff))
    XCTAssertNotNil(AudioBluetooth.unavailableReason(.unsupported))
    let probe = AudioBluetooth()
    var replies = 0
    probe.inspect("unknown peripheral") { result in
      XCTAssertTrue(result is FlutterError)
      replies += 1
    }
    probe.stop()
    probe.stop()
    XCTAssertEqual(replies, 1)
  }

  func testHostAppDeclaresOnlySpecificBonjourServices() {
    let info = Bundle.main.infoDictionary ?? [:]
    XCTAssertEqual(info["CFBundleDisplayName"] as? String, "KrisKontroller")
    XCTAssertEqual(info["CFBundleIdentifier"] as? String, "app.uniremote.controller")
    var services = Set(info["NSBonjourServices"] as? [String] ?? [])
    // Flutter adds its debugger service to the simulator's Debug host.
    services.remove("_dartVmService._tcp")
    XCTAssertEqual(services, Set(["_samsungmsf._tcp", "_airplay._tcp", "_viziocast._tcp", "_googlecast._tcp"]))
    XCTAssertNotNil(info["NSBluetoothAlwaysUsageDescription"])
    let transport = info["NSAppTransportSecurity"] as? [String: Any]
    XCTAssertNotEqual(transport?["NSAllowsArbitraryLoads"] as? Bool, true)
  }
}
