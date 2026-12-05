import Foundation
import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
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

  func testHostAppDeclaresOnlySpecificBonjourServices() {
    let info = Bundle.main.infoDictionary ?? [:]
    XCTAssertEqual(info["CFBundleDisplayName"] as? String, "UniRemote")
    var services = Set(info["NSBonjourServices"] as? [String] ?? [])
    // Flutter adds its debugger service to the simulator's Debug host.
    services.remove("_dartVmService._tcp")
    XCTAssertEqual(services, Set(["_samsungmsf._tcp", "_airplay._tcp"]))
    let transport = info["NSAppTransportSecurity"] as? [String: Any]
    XCTAssertNotEqual(transport?["NSAllowsArbitraryLoads"] as? Bool, true)
  }
}
