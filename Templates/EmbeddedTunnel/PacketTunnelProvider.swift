import CellUseTunnel
import Foundation
#if canImport(LibXray)
import LibXray
import Darwin

// Only the extension links the native core. One engine, one packet reader.
final class PacketTunnelProvider: CellUsePacketTunnelProvider, @unchecked Sendable {
    override func startProxy(link: String, queue: DispatchQueue,
                             receive: @escaping @Sendable (Data, Int32) -> Void) throws -> any CellUseProxyEngine {
        try XrayPacketBridge(link: link, queue: queue, receive: receive)
    }
}

private enum XrayFailure: Error, LocalizedError {
    case invalidNode, nativeCore, socket
    var errorDescription: String? {
        switch self {
        case .invalidNode: "Unsupported or insecure proxy node."
        case .nativeCore: "Xray could not start."
        case .socket: "Could not create the packet bridge."
        }
    }
}

private enum Xray {
    static func invoke(_ method: String, _ payload: [String: Any] = [:]) throws -> [String: Any] {
        let data = try JSONSerialization.data(withJSONObject: [
            "apiVersion": 3, "method": method, "payload": payload
        ])
        var input = Array(String(decoding: data, as: UTF8.self).utf8CString)
        guard let response = input.withUnsafeMutableBufferPointer({ CGoInvoke($0.baseAddress) }) else {
            throw XrayFailure.nativeCore
        }
        defer { CGoFree(response) }
        let raw = Data(String(cString: response).utf8)
        guard let result = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              result["success"] as? Bool == true else { throw XrayFailure.nativeCore }
        return result["data"] as? [String: Any] ?? [:]
    }

    static func insecure(_ value: Any) -> Bool {
        if let dict = value as? [String: Any] {
            return dict.contains { key, value in
                (["allowinsecure", "insecure", "skip-cert-verify"].contains(key.lowercased())
                    && (value as? Bool == true || ["1","true"].contains(String(describing: value).lowercased())))
                    || insecure(value)
            }
        }
        if let array = value as? [Any] { return array.contains(where: insecure) }
        return false
    }

    static func start(link: String, fd: Int32) throws {
        let converted = try invoke("convertShareLinksToXrayJson", ["text": link])
        guard let nodes = converted["outbounds"] as? [[String: Any]], nodes.count == 1,
              var node = nodes.first, !insecure(node),
              let name = node["protocol"] as? String,
              ["vless", "vmess", "trojan", "shadowsocks", "hysteria2"].contains(name) else {
            throw XrayFailure.invalidNode
        }
        node["tag"] = "proxy"
        let config: [String: Any] = [
            "env": ["xray.tun.fd": String(fd)],
            "log": ["loglevel": "none"],
            "inbounds": [[
                "tag": "skydive-tun", "protocol": "tun",
                "settings": ["name": "skydive", "mtu": 1500, "autoOutboundsInterface": ""],
                "sniffing": ["enabled": true, "destOverride": ["tls", "http", "quic"], "routeOnly": true]
            ]],
            "outbounds": [node]
        ]
        let bytes = try JSONSerialization.data(withJSONObject: config)
        _ = try invoke("runXray", ["xrayJson": String(decoding: bytes, as: UTF8.self)])
    }
}

/// Datagram boundaries match IP packet boundaries. The four-byte prefix is
/// Darwin's utun address family in network byte order. No private NE API.
private final class XrayPacketBridge: CellUseProxyEngine, @unchecked Sendable {
    private let reader: Int32
    private let coreFD: Int32
    private let source: DispatchSourceRead
    private var active = true
    private let receive: @Sendable (Data, Int32) -> Void

    init(link: String, queue: DispatchQueue, receive: @escaping @Sendable (Data, Int32) -> Void) throws {
        var descriptors: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, SOCK_DGRAM, 0, &descriptors) == 0 else { throw XrayFailure.socket }
        let a = descriptors[0], b = descriptors[1]
        guard fcntl(a, F_SETFL, O_NONBLOCK) == 0,
              fcntl(b, F_SETFL, O_NONBLOCK) == 0,
              fcntl(a, F_SETFD, FD_CLOEXEC) == 0,
              fcntl(b, F_SETFD, FD_CLOEXEC) == 0 else {
            Darwin.close(a); Darwin.close(b); throw XrayFailure.socket
        }
        do { try Xray.start(link: link, fd: b) }
        catch {
            _ = try? Xray.invoke("stopXray")
            Darwin.close(a); Darwin.close(b); throw error
        }
        self.reader = a
        self.coreFD = b
        self.receive = receive
        self.source = DispatchSource.makeReadSource(fileDescriptor: a, queue: queue)
        source.setEventHandler { [weak self] in self?.drain() }
        source.setCancelHandler { _ = Darwin.close(a) }
        source.resume()
    }

    func submit(_ packet: Data, family: Int32) {
        guard active, !packet.isEmpty, packet.count <= 65535 else { return }
        var prefix = UInt32(family).bigEndian
        var frame = withUnsafeBytes(of: &prefix) { Data($0) }
        frame.append(packet)
        // Nonblocking: packet loss under congestion is handled by TCP/UDP.
        _ = frame.withUnsafeBytes { Darwin.send(reader, $0.baseAddress, $0.count, 0) }
    }

    private func drain() {
        guard active else { return }
        var buffer = [UInt8](repeating: 0, count: 65540)
        for _ in 0..<64 {
            let count = buffer.withUnsafeMutableBytes { Darwin.recv(reader, $0.baseAddress, $0.count, 0) }
            if count < 0 && errno == EINTR { continue }
            guard count > 4 else { return }
            let version = buffer[4] >> 4
            let family: Int32 = version == 4 ? AF_INET : version == 6 ? AF_INET6 : 0
            guard family != 0, buffer[0] == 0, buffer[1] == 0, buffer[2] == 0,
                  buffer[3] == UInt8(family) else { continue }
            receive(Data(buffer[4..<count]), family)
            if !active { return }
        }
    }

    func stop() {
        guard active else { return }
        active = false
        source.cancel()
        _ = Darwin.shutdown(coreFD, SHUT_RDWR)
        _ = try? Xray.invoke("stopXray")
        Darwin.close(coreFD)
    }
}

#else
final class PacketTunnelProvider: CellUsePacketTunnelProvider, @unchecked Sendable {}
#endif
