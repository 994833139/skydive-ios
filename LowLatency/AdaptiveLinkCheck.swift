import Foundation

@main struct AdaptiveLinkCheck {
    static func main() {
        func sample(_ rtt: Int?, budget: Int? = nil, packets: Int = 0, delay: Double? = nil) -> MediaCounters {
            var c = MediaCounters()
            c.roundTripMs = rtt
            c.availableBps = budget
            c.videoPackets = packets
            c.videoDelaySeconds = delay
            return c
        }
        var ordinary = AdaptiveLink()
        ordinary.observe(sample(80), now:0)
        ordinary.observe(sample(190), now:0.5)
        precondition(ordinary.level == .clear) // one non-severe spike
        ordinary.observe(sample(90), now:1)
        ordinary.observe(sample(370), now:1.5)
        precondition(ordinary.level == .constrained)
        for time in [2.0, 2.5, 3, 3.5] { ordinary.observe(sample(90), now:time) }
        precondition(ordinary.level == .constrained)
        ordinary.observe(sample(90), now:4)
        precondition(ordinary.level == .loaded)
        for time in [4.5,5,5.5,6,6.5] { ordinary.observe(sample(90), now:time) }
        precondition(ordinary.level == .clear)
        var route = AdaptiveLink()
        route.observe(sample(370), now:0)
        route.observe(sample(370), now:0.5)
        precondition(route.level == .loaded)
        let interval = route.level.interval(speaking:true,idle:false)
        precondition(interval == 0.14)
        var before = ScreenPacing(), after = ScreenPacing()
        let t = Date(timeIntervalSince1970:1000)
        precondition(before.shouldRender(t,urgent:false))
        precondition(after.shouldRender(t,urgent:false))
        precondition(!before.shouldRender(t+0.15,urgent:false,voiceActive:true,highLatency:true))
        precondition(after.shouldRender(t+0.15,urgent:false,voiceActive:true,highLatency:true,adaptiveInterval:interval))
        precondition(!after.shouldRender(t+0.15,urgent:true,adaptiveInterval:interval))
        precondition(after.shouldRender(t+0.151,urgent:true,adaptiveInterval:interval))
        var limited = AdaptiveLink()
        limited.observe(sample(65,budget:400_000),now:0)
        precondition(limited.level == .constrained && limited.level.bitrate == 360_000)
        limited.observe(sample(nil),now:4)
        precondition(limited.level == .clear)
        limited.observe(sample(80,packets:60,delay:2),now:5)
        limited.observe(sample(80,packets:70,delay:3.2),now:5.5)
        precondition(limited.queueMs == 120 && limited.level == .constrained)
        limited.observe(sample(nil,packets:3,delay:0.01),now:6)
        precondition(limited.queueMs == nil)
        limited.observe(sample(nil,packets:6,delay:.infinity),now:6.5)
        precondition(limited.queueMs == nil)
        limited.observe(sample(nil),now:.nan)
        precondition(limited.level == .clear)
        var stats = MediaCounters()
        let pair: [String:NSObject] = ["state":"succeeded" as NSString,
            "currentRoundTripTime": NSNumber(value:0.37), "availableOutgoingBitrate":NSNumber(value:470_000)]
        let transport: [String:NSObject] = ["selectedCandidatePairId":"p" as NSString]
        stats.include(type:"transport",values:transport,selectedPair:pair)
        precondition(stats.availableBps == 470_000 && stats.roundTripMs == 370)
        stats.include(type:"transport",values:transport,selectedPair:pair)
        precondition(stats.availableBps == nil && stats.roundTripMs == nil)
        let track: [String:NSObject] = ["kind":"video" as NSString,
            "packetsSent":NSNumber(value:18),"totalPacketSendDelay":NSNumber(value:0.42)]
        stats.include(type:"outbound-rtp",values:track)
        precondition(stats.videoDelaySeconds == 0.42 && stats.videoPackets == 18)
        stats.include(type:"outbound-rtp",values:track)
        precondition(stats.videoDelaySeconds == nil)
        print("Passed adaptive caps, hysteresis, invalid samples, stats reset, speech and urgent-frame tests")
    }
}
