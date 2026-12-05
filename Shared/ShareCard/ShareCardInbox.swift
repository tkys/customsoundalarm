import Foundation

/// 共有カードの受け取り箱（#393）。
/// 拡張は `append` するだけで、本体が起動・前面復帰のときに読んで取り込む。
extension AppGroup {
    private static let shareCardInboxKey = "share_card_inbox"
    private static let pendingShareAlarmKey = "pending_share_alarm"

    static var shareCardInbox: [ShareCardInboxItem] {
        get {
            guard let data = userDefaults.data(forKey: shareCardInboxKey),
                  let items = try? JSONDecoder().decode([ShareCardInboxItem].self, from: data)
            else { return [] }
            return items
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            userDefaults.set(data, forKey: shareCardInboxKey)
        }
    }

    /// 追記だけする。既にある ID は足さない。
    static func appendShareCardInbox(_ item: ShareCardInboxItem) {
        var items = shareCardInbox
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.append(item)
        shareCardInbox = items
        userDefaults.synchronize()
    }

    static func removeShareCardInbox(ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        shareCardInbox = shareCardInbox.filter { !ids.contains($0.id) }
        userDefaults.synchronize()
    }

    static var pendingShareAlarm: PendingShareAlarm? {
        get {
            guard let data = userDefaults.data(forKey: pendingShareAlarmKey),
                  let item = try? JSONDecoder().decode(PendingShareAlarm.self, from: data)
            else { return nil }
            return item
        }
        set {
            guard let newValue else {
                userDefaults.removeObject(forKey: pendingShareAlarmKey)
                return
            }
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            userDefaults.set(data, forKey: pendingShareAlarmKey)
            userDefaults.synchronize()
        }
    }
}

/// 受け取り箱の純ロジック（#393）。
enum ShareCardInboxLogic {
    /// 受け取り箱にある AlarmKit の ID。本体の孤児掃除から守る。
    static func alarmKitIDs(in items: [ShareCardInboxItem]) -> Set<UUID> {
        Set(items.map(\.alarmKitID))
    }

    /// 作ってから取り込むまでの遅れ（#393）。
    static func delayBucket(from createdAt: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(createdAt))
        switch seconds {
        case ..<60: return "under_1min"
        case ..<300: return "1_5min"
        case ..<1800: return "5_30min"
        case ..<86400: return "30min_1day"
        default: return "over_1day"
        }
    }
}
