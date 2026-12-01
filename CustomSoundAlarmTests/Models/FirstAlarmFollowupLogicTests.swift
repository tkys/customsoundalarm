import Testing
import Foundation
@testable import CustomSoundAlarm

/// アラーム履歴の読み方（#247 / #324）。
struct FirstAlarmFollowupLogicTests {

    private func line(
        _ event: String,
        uid: String
    ) -> String {
        let properties: [String: Any] = [
            "alarm_uid": uid,
            "alarm_time": "07:00",
            "repeat_days": ""
        ]
        let data = try! JSONSerialization.data(withJSONObject: [
            "event": event,
            "ts": "2026-11-19T07:00:00+09:00",
            "properties": properties
        ], options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    @Test
    func hasFiredAlarmIsTrueWhenAnyFiredEventExists() {
        #expect(FirstAlarmFollowupLogic.hasFiredAlarm(historyLines: [
            line("alarm_stopped", uid: "uid-1"),
            line("alarm_fired", uid: "uid-1")
        ]))
    }

    @Test
    func hasFiredAlarmIsFalseWithoutFiredEvent() {
        #expect(!FirstAlarmFollowupLogic.hasFiredAlarm(historyLines: [
            line("alarm_stopped", uid: "uid-1"),
            line("alarm_snoozed", uid: "uid-1")
        ]))
        #expect(!FirstAlarmFollowupLogic.hasFiredAlarm(historyLines: []))
        #expect(!FirstAlarmFollowupLogic.hasFiredAlarm(historyLines: ["not json"]))
    }
}
