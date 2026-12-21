import XCTest
@testable import CellUseTunnel

final class ProxyTunnelConfigurationTests: XCTestCase {
    func testLocalModeRemainsDefault() throws {
        XCTAssertFalse(TunnelConfiguration.standard.proxyEnabled)
        let legacy = try TunnelConfiguration(providerValues: [
            "cellUseTunnelVersion": "1", "interfaceAddress": "10.7.1.1", "deviceAddress": "10.7.0.1"
        ])
        XCTAssertEqual(legacy, .standard)
    }

    func testProxyModeRoundTripDoesNotContainCredential() throws {
        let config = try TunnelConfiguration(interfaceAddress: "10.7.1.1", deviceAddress: "10.7.0.1", proxyEnabled: true)
        XCTAssertEqual(try TunnelConfiguration(providerValues: config.providerValues), config)
        XCTAssertNotEqual(config, .standard)
        XCTAssertEqual(Set(config.providerValues.keys), Set(["cellUseTunnelVersion", "interfaceAddress", "deviceAddress", "proxyEnabled"]))
    }
}
