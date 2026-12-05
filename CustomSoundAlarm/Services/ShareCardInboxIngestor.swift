import Foundation
import os

/// 共有カードの受け取り箱を、本体の記録に取り込む（#393）。
///
/// 拡張は `saved_alarms` を書かない。ここで初めて SoundStore / AlarmStore に足し、
/// 拡張が登録した AlarmKit の ID を対応表にそのまま入れる。
@MainActor
enum ShareCardInboxIngestor {
    private static let logger = Logger(
        subsystem: "com.tkysdev.customsoundalarm",
        category: "ShareCardInbox"
    )

    @discardableResult
    static func ingest() -> Int {
        let items = AppGroup.shareCardInbox
        guard !items.isEmpty else { return 0 }
        var processed = Set<UUID>()

        for item in items {
            let sound = item.sound.alarmSound()
            if !SoundStore.shared.sounds.contains(where: { $0.id == sound.id }) {
                SoundStore.shared.add(sound)
            }
            let entry = item.alarm.entry(
                entryID: item.entryID,
                soundFileName: item.sound.fileName
            )
            if !AlarmStore.shared.alarms.contains(where: { $0.id == entry.id }) {
                AlarmStore.shared.add(entry)
                AlarmUIDStore.recordCreation(entry.id, at: item.createdAt)
            }

            // 拡張が登録した ID をそのまま使う。作り直さない。
            var map = AlarmIDMaps.loadPrimary()
            map[entry.id] = item.alarmKitID
            AlarmIDMaps.savePrimary(map)

            var names = AppGroup.primarySoundNames
            names[entry.id] = item.sound.fileName
            AppGroup.primarySoundNames = names

            var signatures = AppGroup.primaryAlarmSignatures
            signatures[entry.id] = AlarmScheduleSignature(
                entry: entry,
                soundFileName: item.sound.fileName,
                displayName: item.sound.name
            )
            AppGroup.primaryAlarmSignatures = signatures

            var fireDates = AppGroup.primaryScheduledFireDates
            if let next = entry.nextFireDate(from: Date()) {
                fireDates[entry.id] = next
            } else {
                fireDates.removeValue(forKey: entry.id)
            }
            AppGroup.primaryScheduledFireDates = fireDates

            AnalyticsService.shared.capture(.shareCardIngested(
                delayBucket: ShareCardInboxLogic.delayBucket(
                    from: item.createdAt
                )
            ))
            AnalyticsService.shared.capture(.alarmCreated(
                hasCustomSound: true,
                isRepeating: !entry.repeatWeekdays.isEmpty,
                snoozeMinutes: entry.snoozeMinutes,
                backupMinutes: entry.backupMinutes ?? 0,
                soundMode: .single,
                fadeIn: .off,
                timeSuggestionUsed: false,
                carriedOver: true,
                source: .shareCard
            ))

            processed.insert(item.id)
            logger.info("Ingested share card alarm: \(entry.timeString)")
        }

        AppGroup.removeShareCardInbox(ids: processed)
        return processed.count
    }
}

/// 許可が無かったときに本体へ渡された1件（#393）。
@MainActor
enum ShareCardPendingIngestor {
    /// 保留があれば、音をライブラリに足して追加画面へ渡す。
    @discardableResult
    static func presentIfNeeded() -> Bool {
        guard let pending = AppGroup.pendingShareAlarm else { return false }
        let sound = pending.sound.alarmSound()
        if !SoundStore.shared.sounds.contains(where: { $0.id == sound.id }) {
            SoundStore.shared.add(sound)
        }
        AppGroup.pendingShareAlarm = nil
        ShareImportLanding.shared.shareCardDraft = pending.alarm
        ShareImportLanding.shared.shareCardStartedAt = pending.createdAt
        ShareImportLanding.shared.addAlarmSound = sound
        return true
    }
}
