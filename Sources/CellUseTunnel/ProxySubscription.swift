import Foundation

/// Stage 1: parse common proxy share links without starting a VPN or sending traffic.
/// Credentials are held in memory. Callers must never log or persist them in plaintext.
public enum ProxySubscription {
    public enum Kind: String, Equatable, Sendable {
        case shadowsocks = "ss"
        case trojan
        case vless
    }

    public struct Node: Equatable, Sendable {
        public let kind: Kind
        public let label: String
        public let host: String
        public let port: UInt16
        public let credential: String
        public let cipher: String?
        /// Preserve transport/security options for a future protocol engine.
        public let options: [String: String]
    }

    public struct Result: Equatable, Sendable {
        public let nodes: [Node]
        public let rejectedCount: Int
    }

    public enum ParseError: Error, Equatable, Sendable {
        case emptyOrMalformed
        case tooLarge
    }

    /// Supports newline-separated links and Base64 (including URL-safe) subscriptions.
    /// Does not fetch URLs, resolve hosts, or interpret YAML/Clash configurations.
    public static func parse(_ input: String) throws -> Result {
        guard input.utf8.count <= 2_000_000 else { throw ParseError.tooLarge }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ParseError.emptyOrMalformed }
        let source: String
        if trimmed.contains("://") {
            source = trimmed
        } else if let decoded = decodeBase64(trimmed), decoded.contains("://") {
            source = decoded
        } else {
            throw ParseError.emptyOrMalformed
        }
        var nodes: [Node] = []
        var rejected = 0
        for raw in source.split(whereSeparator: { $0.isNewline }) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let node = parseNode(line) {
                if !nodes.contains(node) { nodes.append(node) }
            } else {
                rejected += 1
            }
        }
        guard !nodes.isEmpty else { throw ParseError.emptyOrMalformed }
        return Result(nodes: nodes, rejectedCount: rejected)
    }

    private static func parseNode(_ line: String) -> Node? {
        guard let split = line.range(of: "://"),
              let kind = Kind(rawValue: String(line[..<split.lowerBound]).lowercased())
        else { return nil }
        var normalized = line
        // SIP002 legacy SS links encode the entire method:password@host:port.
        if kind == .shadowsocks {
            let tail = String(line[split.upperBound...])
            let pieces = tail.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            let main = String(pieces[0])
            if !main.contains("@"), !main.contains("?"),
               let decoded = decodeBase64(main), decoded.contains("@"),
               let at = decoded.lastIndex(of: "@") {
                let userinfo = String(decoded[..<at])
                let encoded = Data(userinfo.utf8).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: "=", with: "")
                normalized = "ss://" + encoded + String(decoded[at...])
                if pieces.count == 2 { normalized += "#" + pieces[1] }
            }
        }
        guard let c = URLComponents(string: normalized),
              let host = c.host, !host.isEmpty,
              let rawPort = c.port, let port = UInt16(exactly: rawPort), port > 0,
              let rawUser = c.user, !rawUser.isEmpty,
              c.path.isEmpty || c.path == "/"
        else { return nil }
        var options: [String: String] = [:]
        for item in c.queryItems ?? [] {
            guard let value = item.value, options[item.name] == nil else { return nil }
            options[item.name] = value
        }
        let label = c.fragment?.isEmpty == false ? c.fragment! : host
        switch kind {
        case .shadowsocks:
            let identity: String
            if let password = c.password {
                identity = rawUser + ":" + password
            } else if let decoded = decodeBase64(rawUser) {
                identity = decoded
            } else {
                return nil
            }
            guard let colon = identity.firstIndex(of: ":") else { return nil }
            let cipher = String(identity[..<colon])
            let password = String(identity[identity.index(after: colon)...])
            guard !cipher.isEmpty, !password.isEmpty else { return nil }
            return Node(kind: kind, label: label, host: host, port: port,
                        credential: password, cipher: cipher, options: options)
        case .trojan:
            guard c.password == nil else { return nil }
            return Node(kind: kind, label: label, host: host, port: port,
                        credential: rawUser, cipher: nil, options: options)
        case .vless:
            guard c.password == nil, UUID(uuidString: rawUser) != nil else { return nil }
            return Node(kind: kind, label: label, host: host, port: port,
                        credential: rawUser, cipher: nil, options: options)
        }
    }

    private static func decodeBase64(_ input: String) -> String? {
        var value = input.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = value.utf8.count % 4
        guard remainder != 1 else { return nil }
        if remainder != 0 { value += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: value) else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
