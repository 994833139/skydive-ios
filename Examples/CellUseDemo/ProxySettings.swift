import Foundation
import Security
import SwiftUI

/// The selected credential is stored in the app's private Keychain, never defaults.
enum ProxySelection {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "Skydive") + ".proxy",
         kSecAttrAccount as String: "selected-node"]
    }
    static func read() -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func write(_ value: String?) throws {
        let q = query as CFDictionary
        let status: OSStatus
        if let value {
            let data = Data(value.utf8)
            let update = SecItemUpdate(q, [kSecValueData as String: data] as CFDictionary)
            if update == errSecItemNotFound {
                var attributes = query
                attributes[kSecValueData as String] = data
                attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                status = SecItemAdd(attributes as CFDictionary, nil)
            } else { status = update }
        } else { status = SecItemDelete(q) }
        guard status == errSecSuccess || (value == nil && status == errSecItemNotFound) else {
            throw ProxyImportError.keychain
        }
    }
}

private enum ProxyImportError: Error {
    case unsupported, size, response, keychain
}

private struct ImportedNode {
    let link: String
    var title: String {
        let components = URLComponents(string: link)
        return components?.fragment.flatMap { $0.isEmpty ? nil : $0 }
            ?? components?.host ?? "Proxy node"
    }
    var kind: String { String(link.prefix(while: { $0 != ":" })).uppercased() }
}

private enum ProxyImport {
    static func parse(_ input: String) throws -> [ImportedNode] {
        guard input.utf8.count <= 2_000_000 else { throw ProxyImportError.size }
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.contains("://") {
            var base64 = value.filter { !$0.isWhitespace }
                .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
            guard let bytes = Data(base64Encoded: base64),
                  let decoded = String(data: bytes, encoding: .utf8) else { throw ProxyImportError.unsupported }
            value = decoded
        }
        var set = Set<String>()
        let result = value.split(whereSeparator: { $0.isNewline }).compactMap { line -> ImportedNode? in
            let link = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let allowed = ["ss://","vless://","trojan://","vmess://","hy2://","hysteria2://"]
            guard link.utf8.count <= 16384, allowed.contains(where: { link.lowercased().hasPrefix($0) }),
                  set.insert(link).inserted else { return nil }
            return ImportedNode(link: link)
        }
        guard !result.isEmpty else { throw ProxyImportError.unsupported }
        return result
    }

    static func download(_ url: URL) async throws -> String {
        guard url.scheme?.lowercased() == "https", url.host != nil else { throw ProxyImportError.unsupported }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              response.url?.scheme?.lowercased() == "https" else { throw ProxyImportError.response }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 2_000_000 else { throw ProxyImportError.size }
            data.append(byte)
        }
        guard let result = String(data: data, encoding: .utf8) else { throw ProxyImportError.unsupported }
        return result
    }
}

struct ProxySettings: View {
    let model: ProbeModel
    @State private var input = ""
    @State private var nodes: [ImportedNode] = []
    @State private var selected = ProxySelection.read()
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        Form {
            Section("Current connection") {
                if let selected {
                    LabeledContent("Selected node", value: ImportedNode(link: selected).title)
                    Button("Disable built-in proxy", role: .destructive) { select(nil) }
                } else {
                    Text("Local phone control only")
                }
            }
            Section {
                TextEditor(text: $input)
                    .frame(minHeight: 100)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .privacySensitive()
                Button("Import subscription or share links") {
                    Task { await importNodes() }
                }.disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
                if busy { ProgressView() }
                if !status.isEmpty { Text(status).font(.footnote) }
            } header: {
                Text("Import nodes")
            } footer: {
                Text("Paste an HTTPS subscription URL, a share link, or a Base64 list. Clash YAML and legacy VMess QR links are not supported. Import before starting the VPN.")
            }
            if !nodes.isEmpty {
                Section("Available nodes") {
                    ForEach(nodes.indices, id: \.self) { index in
                        let node = nodes[index]
                        Button {
                            select(node.link)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(node.title)
                                    Text(node.kind).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selected == node.link { Image(systemName: "checkmark.circle.fill") }
                            }
                        }.disabled(busy)
                    }
                }
            }
            Section {
                Text("Experimental: routes internet traffic through the selected provider while preserving local phone control. Only select a provider you trust. Stop the live session before changing nodes.")
                    .font(.footnote)
            }
        }
        .navigationTitle("Built-in proxy")
    }

    @MainActor private func importNodes() async {
        busy = true
        defer { busy = false }
        do {
            let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
            let source: String
            if raw.lowercased().hasPrefix("https://"), let url = URL(string: raw) {
                source = try await ProxyImport.download(url)
            } else { source = raw }
            nodes = try ProxyImport.parse(source)
            input = ""
            status = "Select a node to use for the next connection."
        } catch { status = "Could not import. Check your network or subscription format." }
    }

    @MainActor private func select(_ link: String?) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try ProxySelection.write(link)
                model.localConnection.disconnect()
                if model.hasSession || model.connecting || model.discoveryActive { await model.stop() }
                model.localConnection.proxyShareLink = link
                selected = link
                status = "Saved. Return to Skydive and reconnect."
            } catch { status = "Could not save the node in Keychain." }
        }
    }
}
