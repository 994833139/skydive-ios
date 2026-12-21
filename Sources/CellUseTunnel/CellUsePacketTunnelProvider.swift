#if os(iOS)
import Foundation
@preconcurrency import NetworkExtension
import Darwin

/// The extension implements the engine; the Swift package remains independently testable.
public protocol CellUseProxyEngine: AnyObject {
    func submit(_ packet: Data, family: Int32)
    func stop()
}

/// Subclass in your app's packet-tunnel extension and select it as the principal class.
open class CellUsePacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {
    // All mutable provider state is confined to this queue. Generation checks
    // discard callbacks from a stopped/replaced packet flow.
    private let queue = DispatchQueue(label: "dev.celluse.packet-route")
    private var generation: UUID?
    private var route: LocalPacketRoute?
    private var proxy: (any CellUseProxyEngine)?

    open func startProxy(link: String, queue: DispatchQueue,
                         receive: @escaping @Sendable (Data, Int32) -> Void) throws -> any CellUseProxyEngine {
        throw TunnelError.invalidConfiguration
    }

    open override func startTunnel(options: [String: NSObject]?,
                                   completionHandler: @escaping (Error?) -> Void) {
        let completion = StartCompletion(completionHandler)
        let link = options?["skydiveProxyLink"] as? String
        queue.async {
            do {
                guard let tunnelProtocol = self.protocolConfiguration as? NETunnelProviderProtocol else {
                    throw TunnelError.invalidConfiguration
                }
                let configuration = try TunnelConfiguration(providerValues: tunnelProtocol.providerConfiguration)
                let id = UUID()
                self.generation = id
                self.route = LocalPacketRoute(configuration: configuration)
                let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: configuration.deviceAddress)
                let ipv4 = NEIPv4Settings(addresses: [configuration.interfaceAddress],
                                         subnetMasks: ["255.255.255.255"])
                ipv4.includedRoutes = [NEIPv4Route(destinationAddress: configuration.deviceAddress,
                                                  subnetMask: "255.255.255.255")]
                if configuration.proxyEnabled {
                    guard let link, !link.isEmpty else { throw TunnelError.invalidConfiguration }
                    ipv4.includedRoutes = [.default()]
                    let ipv6 = NEIPv6Settings(addresses: ["fd7a:736b:7964::1"], networkPrefixLengths: [64])
                    ipv6.includedRoutes = [.default()]
                    settings.ipv6Settings = ipv6
                    let dns = NEDNSSettings(servers: ["1.1.1.1", "1.0.0.1"])
                    dns.matchDomains = [""]
                    settings.dnsSettings = dns
                    self.proxy = try self.startProxy(link: link, queue: self.queue) { [weak self] packet, family in
                        guard let self, self.generation == id else { return }
                        if !self.packetFlow.writePackets([packet], withProtocols: [NSNumber(value: family)]) {
                            self.invalidate()
                            self.cancelTunnelWithError(TunnelError.packetWriteFailed)
                        }
                    }
                } else {
                    ipv4.excludedRoutes = [.default()]
                }
                settings.ipv4Settings = ipv4
                settings.mtu = 1500
                // Default-route interception is opt-in only.
                self.setTunnelNetworkSettings(settings) { error in
                    self.queue.async {
                        guard self.generation == id else {
                            completion.call(TunnelError.connectionStopped)
                            return
                        }
                        if let error {
                            self.invalidate()
                            completion.call(error)
                            return
                        }
                        self.readPackets(generation: id)
                        completion.call(nil)
                    }
                }
            } catch {
                self.invalidate()
                completion.call(error)
            }
        }
    }

    private func readPackets(generation id: UUID) {
        guard generation == id else { return }
        packetFlow.readPackets { packets, families in
            self.queue.async {
                guard self.generation == id, let route = self.route else { return }
                var reflected: [Data] = []
                for (packet, family) in zip(packets, families) {
                    if family.int32Value == AF_INET, let output = route.reflect(packet) {
                        reflected.append(output)
                    } else if family.int32Value == AF_INET || family.int32Value == AF_INET6 {
                        self.proxy?.submit(packet, family: family.int32Value)
                    }
                }
                if !reflected.isEmpty && !self.packetFlow.writePackets(
                    reflected, withProtocols: reflected.map { _ in NSNumber(value: AF_INET) }) {
                    self.invalidate()
                    self.cancelTunnelWithError(TunnelError.packetWriteFailed)
                    return
                }
                self.readPackets(generation: id)
            }
        }
    }

    private func invalidate() {
        generation = nil
        route = nil
        proxy?.stop()
        proxy = nil
    }

    open override func stopTunnel(with reason: NEProviderStopReason,
                                  completionHandler: @escaping () -> Void) {
        let completion = StopCompletion(completionHandler)
        queue.async {
            self.invalidate()
            completion.call()
        }
    }
}

// NetworkExtension's completion blocks predate Sendable annotations. Each is
// transferred to the serial provider queue and invoked exactly once there.
private final class StartCompletion: @unchecked Sendable {
    let call: (Error?) -> Void
    init(_ call: @escaping (Error?) -> Void) { self.call = call }
}
private final class StopCompletion: @unchecked Sendable {
    let call: () -> Void
    init(_ call: @escaping () -> Void) { self.call = call }
}
#endif
