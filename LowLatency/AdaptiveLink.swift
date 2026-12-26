// SkyPhone low-latency variant. Apache-2.0.
// No device/network addresses or media samples. All timers use monotonic time.
import Foundation

struct AdaptiveLink {
    enum Level: Int {
        case clear, loaded, constrained
        // A ceiling only. WebRTC is still free to choose a lower target.
        var bitrate: Int {
            switch self {
            case .clear: 1_450_000
            case .loaded: 750_000
            case .constrained: 360_000
            }
        }
        func interval(speaking: Bool, idle: Bool) -> Double {
            if idle && !speaking { return 0.32 }
            switch self {
            case .clear: return speaking ? 0.065 : 0.10
            case .loaded: return speaking ? 0.14 : 0.18
            case .constrained: return speaking ? 0.25 : 0.28
            }
        }
    }
    private(set) var level: Level = .clear
    private(set) var queueMs: Int?
    private var previous: (packets: Int, delay: Double)?
    private var lastSample: Double?
    private var baseline: Double?
    private var harderSince: Double?
    private var easierSince: Double?
    private var lastUseful: Double?

    // totalPacketSendDelay is a cumulative number of seconds, not an RTT.
    // Ignore stale counters, negative deltas and single-packet outliers.
    private mutating func queue(_ counters: MediaCounters) -> Int? {
        guard let total = counters.videoDelaySeconds, total.isFinite, total >= 0,
              counters.videoPackets > 0 else { previous = nil; return nil }
        let now = counters.videoPackets
        defer { previous = (now,total) }
        guard let prev = previous, now > prev.packets, total >= prev.delay,
              now - prev.packets >= 3 else { return nil }
        let ms = (total - prev.delay) * 1000 / Double(now - prev.packets)
        guard (0...5000).contains(ms) else { return nil }
        return Int(ms.rounded())
    }

    mutating func observe(_ counters: MediaCounters, now: Double) {
        guard now.isFinite else { self = Self(); return }
        if let lastSample, now < lastSample || now - lastSample > 3 { self = Self() }
        lastSample = now
        queueMs = queue(counters)
        let rtt = counters.roundTripMs.flatMap { (0...30_000).contains($0) ? $0 : nil }
        let bps = counters.availableBps
        guard rtt != nil || queueMs != nil || bps != nil else {
            easierSince = nil; harderSince = nil
            if let lastUseful, now - lastUseful >= 4 { self = Self() }
            return
        }
        lastUseful = now
        // Distinguish a long stable route from an actively growing queue.
        var excess = 0.0
        if let rtt {
            let ms = Double(rtt)
            let floor = min(ms, baseline ?? ms)
            excess = ms - floor
            baseline = floor + excess * 0.025
        }
        let queue = queueMs ?? 0
        let slow = (rtt ?? 0) >= 290 || excess >= 75 || queue >= 35 ||
            (bps ?? Int.max) < 1_050_000
        let severe = (rtt ?? 0) >= 650 || excess >= 180 || queue >= 95 ||
            (bps ?? Int.max) < 530_000
        let requested: Level = severe ? .constrained : (slow ? .loaded : .clear)
        if requested.rawValue > level.rawValue {
            easierSince = nil
            let since = harderSince ?? now
            harderSince = since
            if severe || now - since >= 0.40 {
                level = requested
                harderSince = nil
            }
        } else if requested.rawValue < level.rawValue {
            harderSince = nil
            let since = easierSince ?? now
            easierSince = since
            if now - since >= 2 {
                level = level == .constrained ? .loaded : .clear
                easierSince = nil
            }
        } else {
            harderSince = nil
            easierSince = nil
        }
    }
}
