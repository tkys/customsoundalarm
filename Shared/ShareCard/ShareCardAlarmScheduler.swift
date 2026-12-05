import Foundation
import AlarmKit

/// カードで使う AlarmKit の許可状態（#393）。
enum ShareCardAlarmAuthorization: Sendable {
    case authorized
    case notAuthorized
}

/// 共有カードから主アラームを1本だけ登録する（#393）。
///
/// 最終アラーム・署名・受け取り箱は本体が受け取ってから作る。
/// ここでは `requestAuthorization()` を呼ばない（拡張では失敗するため）。
enum ShareCardAlarmScheduler {
    static func authorization() -> ShareCardAlarmAuthorization {
        switch AlarmManager.shared.authorizationState {
        case .authorized:
            return .authorized
        default:
            return .notAuthorized
        }
    }

    /// 登録できたら AlarmKit の ID を返す。
    static func schedule(
        entry: AlarmEntry,
        soundFileName: String,
        displayName: String
    ) async -> UUID? {
        guard !soundFileName.isEmpty else { return nil }
        guard (0...23).contains(entry.hour), (0...59).contains(entry.minute) else {
            return nil
        }

        let alarmID = Alarm.ID()
        let metadata = CustomAlarmMetadata(entry: entry, soundDisplayName: displayName)
        let hasSnooze = entry.snoozeMinutes > 0
        let attributes = AlarmPresentationFactory.attributes(
            label: entry.label,
            hasSnooze: hasSnooze,
            metadata: metadata
        )

        let time = Alarm.Schedule.Relative.Time(hour: entry.hour, minute: entry.minute)
        let schedule: Alarm.Schedule
        if entry.repeatWeekdays.isEmpty {
            schedule = .relative(.init(time: time, repeats: .never))
        } else {
            let weekdays = entry.repeatWeekdays.compactMap { day -> Locale.Weekday? in
                switch day {
                case 1: .sunday
                case 2: .monday
                case 3: .tuesday
                case 4: .wednesday
                case 5: .thursday
                case 6: .friday
                case 7: .saturday
                default: nil
                }
            }
            schedule = .relative(.init(
                time: time,
                repeats: .weekly(weekdays)
            ))
        }

        let countdown: Alarm.CountdownDuration?
        if hasSnooze {
            countdown = Alarm.CountdownDuration(
                preAlert: nil,
                postAlert: TimeInterval(entry.snoozeMinutes * 60)
            )
        } else {
            countdown = nil
        }

        let configuration = AlarmManager.AlarmConfiguration<CustomAlarmMetadata>(
            countdownDuration: countdown,
            schedule: schedule,
            attributes: attributes,
            stopIntent: nil,
            sound: .named(soundFileName)
        )

        do {
            _ = try await AlarmManager.shared.schedule(
                id: alarmID,
                configuration: configuration
            )
            return alarmID
        } catch {
            return nil
        }
    }
}
