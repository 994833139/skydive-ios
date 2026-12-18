import ActivityKit

struct SkydiveAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let phase: Phase
        var reply: String? = nil
    }

    enum Phase: String, Codable, Hashable {
        case ready, sharing, paused, microphoneMuted, audioInterrupted
        case waitingForScreen, waitingForTouch, holdUpright, safetyCheck, noSound
        case phoneDisconnected, serviceDisconnected, confirmationNeeded, sessionFailed

        var isSharing: Bool {
            switch self {
            case .sharing, .waitingForScreen, .waitingForTouch, .holdUpright, .safetyCheck, .noSound: true
            default: false
            }
        }

        var title: String {
            switch self {
            case .ready: "Ready to share"
            case .sharing: "Sharing screen and microphone"
            case .paused: "Sharing paused"
            case .microphoneMuted: "Paused · Microphone muted"
            case .audioInterrupted: "Paused · Audio interrupted"
            case .waitingForScreen: "Waiting for an updated screen"
            case .waitingForTouch: "Waiting for touch control"
            case .holdUpright: "Hold your iPhone upright"
            case .safetyCheck: "Waiting for a safety check"
            case .noSound: "No microphone sound detected"
            case .phoneDisconnected: "Phone control disconnected"
            case .serviceDisconnected: "Live connection ended"
            case .confirmationNeeded: "Session stopped for your confirmation"
            case .sessionFailed: "Session stopped · Open Skydive for details"
            }
        }
    }
}

extension SkydiveAttributes.ContentState {
    init(from decoder: Decoder) throws {
        if let previous = try? decoder.singleValueContainer().decode(SkydiveAttributes.Phase.self) {
            self.init(phase:previous)
            return
        }
        let fields = try decoder.container(keyedBy:CodingKeys.self)
        self.init(phase:try fields.decode(SkydiveAttributes.Phase.self,forKey:.phase),
                  reply:try fields.decodeIfPresent(String.self,forKey:.reply))
    }
}
