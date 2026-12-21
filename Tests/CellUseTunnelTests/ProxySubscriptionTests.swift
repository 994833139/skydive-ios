import Foundation
import XCTest
@testable import CellUseTunnel

final class ProxySubscriptionTests: XCTestCase {
    func testPlainMixedSubscription() throws {
        let links = [
            "ss://YWVzLTI1Ni1nY206cGFzcw@example.invalid:443#Test%20SS",
            "trojan://dummy%40secret@example.invalid:8443?sni=example.invalid#Test",
            "vless://00000000-0000-0000-0000-000000000001@example.invalid:443?security=reality&type=tcp#VLESS",
            "vmess://unsupported"
        ]
        let result = try ProxySubscription.parse(links.joined(separator: "\n"))
        XCTAssertEqual(result.nodes.map(\.kind), [.shadowsocks, .trojan, .vless])
        XCTAssertEqual(result.rejectedCount, 1)
        XCTAssertEqual(result.nodes[0].cipher, "aes-256-gcm")
        XCTAssertEqual(result.nodes[0].credential, "pass")
        XCTAssertEqual(result.nodes[0].label, "Test SS")
        XCTAssertEqual(result.nodes[1].credential, "dummy@secret")
        XCTAssertEqual(result.nodes[2].options["security"], "reality")
    }

    func testWrappedAndLegacySS() throws {
        let legacy = Data("aes-128-gcm:dummy@example.invalid:1234".utf8).base64EncodedString()
        let link = "ss://" + legacy + "#Legacy"
        let wrapped = Data(link.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let result = try ProxySubscription.parse(wrapped)
        XCTAssertEqual(result.nodes.first?.host, "example.invalid")
        XCTAssertEqual(result.nodes.first?.port, 1234)
        XCTAssertEqual(result.nodes.first?.credential, "dummy")
    }

    func testMalformedAndDuplicateParameters() throws {
        XCTAssertThrowsError(try ProxySubscription.parse("vless://invalid@example.invalid:443"))
        XCTAssertThrowsError(try ProxySubscription.parse("trojan://dummy@example.invalid:0"))
        XCTAssertThrowsError(try ProxySubscription.parse("trojan://dummy@example.invalid:443?sni=a&sni=b"))
        XCTAssertThrowsError(try ProxySubscription.parse("https://example.invalid/subscription"))
    }

    func testDuplicateNodes() throws {
        let link = "trojan://dummy@example.invalid:443"
        let result = try ProxySubscription.parse(link + "\n" + link)
        XCTAssertEqual(result.nodes.count, 1)
    }
}
