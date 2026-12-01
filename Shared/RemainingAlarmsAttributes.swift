import ActivityKit
import Foundation

/// 試作: アラームを止めたあとに残りのアラームを出す Live Activity（#343 spike）。
struct RemainingAlarmsAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        /// 残りのアラームの次に鳴る時刻（時刻順）。
        var times: [Date]
    }
}

/// 試作の記録。App Group の UserDefaults に最大30件残す。
enum SpikeRemainingLALog {
    static let key = "spike_remaining_la_log"
    static let maxEntries = 30

    static func append(_ message: String, now: Date = Date()) {
        let enabled = ActivityAuthorizationInfo().areActivitiesEnabled
        let timestamp = ISO8601DateFormatter().string(from: now)
        let line = "\(timestamp) enabled=\(enabled) \(message)"
        var lines = AppGroup.userDefaults.stringArray(forKey: key) ?? []
        lines.insert(line, at: 0)
        if lines.count > maxEntries {
            lines.removeLast(lines.count - maxEntries)
        }
        AppGroup.userDefaults.set(lines, forKey: key)
    }
}
