import Foundation
import AlarmKit
import os

/// カードで使う AlarmKit の許可状態（#393）。
enum ShareCardAlarmAuthorization: String, Sendable {
    case authorized
    case denied
    case notDetermined = "not_determined"
    case unknown
}

/// 登録を試した結果（#410）。
struct ShareCardScheduleOutcome: Sendable, Equatable {
    let alarmID: UUID?
    /// 失敗したときの NSError.code（数字だけ）。
    let errorCode: String?
}

/// 共有カードから主アラームを1本だけ登録する（#393）。
///
/// 最終アラーム・署名・受け取り箱は本体が受け取ってから作る。
/// ここでは `requestAuthorization()` を呼ばない（拡張では失敗するため）。
enum ShareCardAlarmScheduler {
    private static let logger = Logger(
        subsystem: "com.tkysdev.customsoundalarm.share",
        category: "ShareCardAlarm"
    )

    static func authorization() -> ShareCardAlarmAuthorization {
        let result: ShareCardAlarmAuthorization
        switch AlarmManager.shared.authorizationState {
        case .authorized:
            result = .authorized
        case .denied:
            result = .denied
        case .notDetermined:
            result = .notDetermined
        @unknown default:
            result = .unknown
        }
        // 拡張の中の状態が本体とずれることがある（#410）。あとで原因を見られるように残す。
        logger.notice("authorizationState=\(result.rawValue, privacy: .public)")
        return result
    }

    /// 登録を1回試す。許可状態では止めない（.notDetermined / .denied でも試す）。
    static func schedule(
        entry: AlarmEntry,
        soundFileName: String,
        displayName: String
    ) async -> ShareCardScheduleOutcome {
        let auth = authorization()
        guard !soundFileName.isEmpty,
              (0...23).contains(entry.hour),
              (0...59).contains(entry.minute) else {
            logger.error("schedule invalid input auth=\(auth.rawValue, privacy: .public)")
            return ShareCardScheduleOutcome(alarmID: nil, errorCode: "invalid")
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
            logger.info("schedule ok auth=\(auth.rawValue, privacy: .public)")
            return ShareCardScheduleOutcome(alarmID: alarmID, errorCode: nil)
        } catch {
            let nsError = error as NSError
            logger.error(
                "schedule failed auth=\(auth.rawValue, privacy: .public) domain=\(nsError.domain, privacy: .public) code=\(nsError.code, privacy: .public)"
            )
            return ShareCardScheduleOutcome(
                alarmID: nil,
                errorCode: String(nsError.code)
            )
        }
    }
}
