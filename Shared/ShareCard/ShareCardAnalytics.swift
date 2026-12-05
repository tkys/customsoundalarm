import Foundation

/// 共有カードの計測（#393）。
/// 拡張では PostHog を直接呼ばず、App Group のキューに積む。
enum ShareCardAnalytics {
    static let shown = "share_card_shown"
    static let alarmCreated = "share_alarm_created"
    static let dismissed = "share_card_dismissed"
    static let ingested = "share_card_ingested"

    static func shownEvent(
        media: String,
        durationBucket: String,
        authorization: ShareCardAlarmAuthorization
    ) -> PendingAlarmEvent {
        PendingAlarmEvent(
            name: shown,
            properties: [
                "media": media,
                "duration_bucket": durationBucket,
                "auth_state": authorization.rawValue,
                "authorized": authorization == .authorized ? "true" : "false"
            ],
            timestamp: Date()
        )
    }

    static func alarmCreatedEvent(
        secondsFromOpen: Int,
        rangeMoved: Bool,
        rangeLengthBucket: String,
        detailsOpened: Bool,
        repeatKind: String
    ) -> PendingAlarmEvent {
        PendingAlarmEvent(
            name: alarmCreated,
            properties: [
                "range_moved": rangeMoved ? "true" : "false",
                "range_length_bucket": rangeLengthBucket,
                "details_opened": detailsOpened ? "true" : "false",
                "repeat_kind": repeatKind
            ],
            intProperties: ["seconds_from_open": max(0, secondsFromOpen)],
            timestamp: Date()
        )
    }

    static func dismissedEvent(
        secondsFromOpen: Int,
        via: String,
        scheduleError: String? = nil
    ) -> PendingAlarmEvent {
        var properties = ["reason": via]
        if let scheduleError {
            properties["schedule_error"] = scheduleError
        }
        return PendingAlarmEvent(
            name: dismissed,
            properties: properties,
            intProperties: ["seconds_from_open": max(0, secondsFromOpen)],
            timestamp: Date()
        )
    }

    static func enqueue(_ event: PendingAlarmEvent) {
        AlarmEventBuffer.enqueue(event)
    }
}
