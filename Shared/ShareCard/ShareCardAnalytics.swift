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
        authorized: Bool
    ) -> PendingAlarmEvent {
        PendingAlarmEvent(
            name: shown,
            properties: [
                "media": media,
                "duration_bucket": durationBucket,
                "authorized": authorized ? "true" : "false"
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
        via: String
    ) -> PendingAlarmEvent {
        PendingAlarmEvent(
            name: dismissed,
            properties: ["reason": via],
            intProperties: ["seconds_from_open": max(0, secondsFromOpen)],
            timestamp: Date()
        )
    }

    /// 通常の alarm_created も、カードで作ったことを source=share_card で残す。
    static func alarmCreatedCoreEvent(_ draft: ShareCardAlarmDraft) -> PendingAlarmEvent {
        PendingAlarmEvent(
            name: "alarm_created",
            properties: [
                "sound_mode": "single",
                "fade_in": "off",
                "source": "share_card"
            ],
            intProperties: [
                "snooze_minutes": draft.snoozeMinutes,
                "backup_minutes": draft.backupMinutes ?? 0
            ],
            boolProperties: [
                "has_custom_sound": true,
                "is_repeating": !draft.repeatWeekdays.isEmpty,
                "time_suggestion_used": false,
                "carried_over": true
            ],
            timestamp: Date()
        )
    }

    static func enqueue(_ event: PendingAlarmEvent) {
        AlarmEventBuffer.enqueue(event)
    }
}
