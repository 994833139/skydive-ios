#if os(iOS)
import Foundation
@preconcurrency import NetworkExtension

/// Host-app controller. Retain one instance per embedded provider identifier.
/// Starting the VPN does not establish pairing or a developer-service session.
@MainActor
public final class CellUseTunnelController {
    public let providerBundleIdentifier: String
    private var manager: NETunnelProviderManager?
    private var busy = false
    private var cancelled = false
    /// Diagnostic information omits node credentials and request contents.
    public private(set) var lastFailureSummary: String?
    /// The selected node is sent only as a transient tunnel start option.
    public var proxyShareLink: String?

    public init(providerBundleIdentifier: String) {
        self.providerBundleIdentifier = providerBundleIdentifier
    }

    public var status: NEVPNStatus { manager?.connection.status ?? .invalid }

    /// Saves the profile (iOS can ask for consent), starts it, and waits for connected.
    /// The timeout covers tunnel startup, not time spent in the system consent dialog.
    public func connect(configuration: TunnelConfiguration = .standard,
                        displayName: String = "cell-use local connection") async throws {
        let selectedLink = proxyShareLink
        let requested = try TunnelConfiguration(interfaceAddress: configuration.interfaceAddress,
            deviceAddress: configuration.deviceAddress, proxyEnabled: selectedLink != nil)
        guard !busy else { throw TunnelError.operationInProgress }
        guard !providerBundleIdentifier.isEmpty else { throw TunnelError.invalidConfiguration }
        busy = true
        cancelled = false
        defer { busy = false }

        lastFailureSummary = nil
        var stage = "Load VPN profiles"
        do {
            let saved = try await NETunnelProviderManager.loadAllFromPreferences()
            try checkCancellation()
            let matches = saved.filter {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                    == providerBundleIdentifier
            }
            guard matches.count <= 1 else { throw TunnelError.invalidConfiguration }
            let manager = matches.first ?? NETunnelProviderManager()
            self.manager = manager
            let existing = manager.protocolConfiguration as? NETunnelProviderProtocol
            let existingConfiguration = try? TunnelConfiguration(providerValues: existing?.providerConfiguration)
            // A previous connection can still be stopping when the host retries.
            // Wait for that same profile rather than asking the user to retry again.
            if manager.connection.status == .disconnecting {
                let deadline = ContinuousClock.now.advanced(by: .seconds(15))
                while manager.connection.status == .disconnecting {
                    try checkCancellation()
                    guard ContinuousClock.now < deadline else { throw TunnelError.connectionTimedOut }
                    try await Task.sleep(for: .milliseconds(150))
                }
            }
            let state = manager.connection.status
            if state == .connected || state == .connecting || state == .reasserting {
                guard existingConfiguration == requested else { throw TunnelError.configurationInUse }
                stage = "Wait for existing VPN"
                try await waitUntilConnected(manager)
                return
            }
            guard state != .disconnecting else { throw TunnelError.operationInProgress }

            let tunnel = NETunnelProviderProtocol()
            tunnel.providerBundleIdentifier = providerBundleIdentifier
            tunnel.serverAddress = configuration.deviceAddress
            tunnel.providerConfiguration = requested.providerValues
            tunnel.disconnectOnSleep = false
            manager.protocolConfiguration = tunnel
            manager.localizedDescription = displayName
            manager.isEnabled = true
            manager.isOnDemandEnabled = false
            stage = "Save VPN profile"
            try await manager.saveToPreferences()
            try checkCancellation()
            // Reload the saved configuration before requesting its connection.
            stage = "Reload VPN profile"
            try await manager.loadFromPreferences()
            try checkCancellation()
            stage = "Start VPN extension"
            if let link = selectedLink {
                guard let session = manager.connection as? NETunnelProviderSession else { throw TunnelError.invalidConfiguration }
                try session.startTunnel(options: ["skydiveProxyLink": link as NSString])
            } else {
                try manager.connection.startVPNTunnel()
            }
            stage = "Wait for VPN extension"
            try await waitUntilConnected(manager)
        } catch {
            let failure = error as NSError
            let mode = selectedLink == nil ? "local" : "proxy"
            var detail = "\(stage) [\(mode)] — \(failure.domain) (\(failure.code))"
            if let connection = self.manager?.connection,
               stage == "Start VPN extension" || stage.hasPrefix("Wait for") {
                let last: String? = await withCheckedContinuation { continuation in
                    connection.fetchLastDisconnectError { error in
                        let result = error.map { value -> String in
                            let ns = value as NSError
                            return "\(ns.domain) (\(ns.code))"
                        }
                        continuation.resume(returning: result)
                    }
                }
                if let last { detail += "; disconnect: \(last)" }
                connection.stopVPNTunnel()
            }
            lastFailureSummary = detail
            throw error
        }
    }

    /// Stops only the profile selected by this controller, including pending startup.
    public func disconnect() {
        cancelled = true
        manager?.connection.stopVPNTunnel()
    }

    private func checkCancellation() throws {
        try Task.checkCancellation()
        if cancelled { throw CancellationError() }
    }

    private func waitUntilConnected(_ manager: NETunnelProviderManager) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(15))
        var sawStarting = false
        while clock.now < deadline {
            try checkCancellation()
            switch manager.connection.status {
            case .connected: return
            case .connecting, .reasserting: sawStarting = true
            case .invalid, .disconnecting: throw TunnelError.connectionStopped
            case .disconnected:
                if sawStarting { throw TunnelError.connectionStopped }
            @unknown default: throw TunnelError.connectionStopped
            }
            try await Task.sleep(for: .milliseconds(150))
        }
        throw TunnelError.connectionTimedOut
    }
}
#endif
