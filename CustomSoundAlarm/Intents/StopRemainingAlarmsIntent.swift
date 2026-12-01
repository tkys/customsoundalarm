import ActivityKit
import AppIntents

/// 試作: 残りのアラームの Live Activity を止める（#343 spike）。
/// アラームそのものは止めない・休ませない。
struct StopRemainingAlarmsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "stop_remaining_alarms_intent"
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        SpikeRemainingLALog.append("button tapped")
        for activity in Activity<RemainingAlarmsAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        return .result()
    }
}
