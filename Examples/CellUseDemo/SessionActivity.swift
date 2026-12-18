@preconcurrency import ActivityKit
import Foundation

@MainActor final class SessionActivity {
    private var current: Activity<SkydiveAttributes>?
    private var pending: Task<Void,Never>?
    private var state = SkydiveAttributes.ContentState(phase:.ready)
    private var staleDate: Date?

    static func clearPreviousSessions() {
        for activity in Activity<SkydiveAttributes>.activities {
            Task { await activity.end(nil,dismissalPolicy:.immediate) }
        }
    }

    func start() {
        guard current == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        state = SkydiveAttributes.ContentState(phase:.ready)
        staleDate = nil
        current = try? Activity.request(attributes:SkydiveAttributes(),
            content:ActivityContent(state:state,staleDate:nil),pushType:nil)
    }

    func update(_ phase:SkydiveAttributes.Phase) {
        guard state.phase != phase else { return }
        state = SkydiveAttributes.ContentState(phase:phase,reply:phase.isSharing ? state.reply : nil)
        publish()
    }

    func showReply(_ text: String?, alertUser: Bool = false) {
        guard state.reply != text else { return }
        state.reply = text
        let alert = alertUser && text != nil
            ? AlertConfiguration(title:"Skydive replied",body:"Open Skydive to read the reply.",sound:.default)
            : nil
        publish(alert:alert)
    }

    func refreshIfNeeded() {
        guard let staleDate, staleDate.timeIntervalSinceNow <= 10 else { return }
        publish()
    }

    private func publish(alert: AlertConfiguration? = nil) {
        guard let current else { return }
        staleDate = state.phase.isSharing ? Date().addingTimeInterval(25) : nil
        let content = ActivityContent(state:state,staleDate:staleDate)
        let previous = pending
        pending = Task {
            await previous?.value
            await current.update(content,alertConfiguration:alert)
        }
    }

    func end(_ failure: SkydiveAttributes.Phase? = nil) {
        guard let current else { return }
        self.current = nil
        staleDate = nil
        let previous = pending
        pending = nil
        Task {
            await previous?.value
            if let failure {
                let finalState = SkydiveAttributes.ContentState(phase:failure)
                await current.end(ActivityContent(state:finalState,staleDate:nil),
                                  dismissalPolicy:.after(Date().addingTimeInterval(120)))
            } else {
                await current.end(nil,dismissalPolicy:.immediate)
            }
        }
    }
}
