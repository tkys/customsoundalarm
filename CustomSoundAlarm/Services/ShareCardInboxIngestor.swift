import Foundation
import AlarmKit
import os

/// 共有カードの受け取り箱を、本体の記録に取り込む（#393）。
///
/// 拡張は `saved_alarms` を書かない。ここで初めて SoundStore / AlarmStore に足し、
/// 拡張が登録した AlarmKit の ID を対応表にそのまま入れる。
enum ShareCardIngestDecision: Equatable, Sendable {
    /// 鳴ったあとの1回きり。ID がもう無いのでオフで足す。
    case addDisabled
    /// `.scheduled` のアラーム。ID を取り消し、署名を入れず、いつもの同期で作り直す。
    case addAfterCancelingOld
    /// 繰り返しで ID が見つからない。ID は入れて、次の同期で作り直す。
    case addAndReschedule
    /// 鳴動中・スヌーズ中・一時停止中、または状態を読めない。ID を守り、次の機会に作り直す。
    case addActive
}

@MainActor
enum ShareCardInboxIngestor {
    /// AlarmKit の状態から、足し方と作り直しを決める。
    static func decision(
        repeatWeekdays: [Int],
        state: Alarm.State?,
        didReadState: Bool
    ) -> ShareCardIngestDecision {
        guard didReadState else { return .addActive }
        if let state {
            switch state {
            case .scheduled:
                return .addAfterCancelingOld
            case .alerting, .countdown, .paused:
                return .addActive
            @unknown default:
                return .addActive
            }
        }
        if repeatWeekdays.isEmpty {
            return .addDisabled
        }
        return .addAndReschedule
    }

    private static let logger = Logger(
        subsystem: "com.tkysdev.customsoundalarm",
        category: "ShareCardInbox"
    )

    @discardableResult
    static func ingest(
        capture: (AnalyticsEvent, Date?) -> Void = { event, timestamp in
            AnalyticsService.shared.capture(event, timestamp: timestamp)
        }
    ) -> Int {
        let items = AppGroup.shareCardInbox
        guard !items.isEmpty else { return 0 }
        var processed = Set<UUID>()

        for item in items {
            let sound = item.sound.alarmSound()
            if !SoundStore.shared.sounds.contains(where: { $0.id == sound.id }) {
                SoundStore.shared.add(sound)
            }

            let plannedEntry = item.alarm.entry(
                entryID: item.entryID,
                soundFileName: item.sound.fileName
            )
            let alarms = try? AlarmManager.shared.alarms
            let state = alarms?.first(where: { $0.id == item.alarmKitID })?.state
            let decision = decision(
                repeatWeekdays: plannedEntry.repeatWeekdays,
                state: state,
                didReadState: alarms != nil
            )

            var entry = plannedEntry
            if decision == .addDisabled {
                entry.isEnabled = false
            }
            if !AlarmStore.shared.alarms.contains(where: { $0.id == entry.id }) {
                AlarmStore.shared.add(entry)
                AlarmUIDStore.recordCreation(entry.id, at: item.createdAt)
            }

            if decision == .addDisabled {
                recordAlreadyFired(
                    entry: plannedEntry,
                    createdAt: item.createdAt,
                    capture: capture
                )
                capture(
                    .shareCardIngested(
                        delayBucket: ShareCardInboxLogic.delayBucket(from: item.createdAt)
                    ),
                    nil
                )
                reportAlarmCreated(entry: plannedEntry, capture: capture)
                processed.insert(item.id)
                logger.info("Ingested an already-fired share card alarm as off: \(entry.timeString)")
                continue
            }

            if decision == .addAfterCancelingOld {
                // 停止 Intent の無い登録を残さない。対応表・署名も入れず、
                // このあとの通常の同期で DismissAlarmIntent 付きに作り直す。
                try? AlarmManager.shared.cancel(id: item.alarmKitID)
                capture(
                    .shareCardIngested(
                        delayBucket: ShareCardInboxLogic.delayBucket(from: item.createdAt)
                    ),
                    nil
                )
                reportAlarmCreated(entry: plannedEntry, capture: capture)
                processed.insert(item.id)
                logger.info("Scheduled share card alarm will be rebuilt: \(entry.timeString)")
                continue
            }

            // 鳴動中・スヌーズ中・一時停止中、または繰り返しの ID 不明。
            // ID は対応表に入れて守り、状態が変わった同期で作り直す。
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

            var pending = AppGroup.pendingShareCardRescheduleEntryIDs
            pending.insert(entry.id)
            AppGroup.pendingShareCardRescheduleEntryIDs = pending

            capture(
                .shareCardIngested(
                    delayBucket: ShareCardInboxLogic.delayBucket(
                        from: item.createdAt
                    )
                ),
                nil
            )
            reportAlarmCreated(entry: plannedEntry, capture: capture)

            processed.insert(item.id)
            logger.info("Ingested share card alarm: \(entry.timeString)")
        }

        AppGroup.removeShareCardInbox(ids: processed)
        return processed.count
    }

    /// 鳴ったあとの1回きりを、既存の遡及計測に乗せる（#393 レビュー）。
    private static func recordAlreadyFired(
        entry: AlarmEntry,
        createdAt: Date,
        capture: (AnalyticsEvent, Date?) -> Void
    ) {
        guard let planned = entry.nextFireDate(from: createdAt) else { return }
        var dates = AppGroup.primaryScheduledFireDates
        dates[entry.id] = planned
        AppGroup.primaryScheduledFireDates = dates

        let shouldReport = AlarmFireTracker.markIfNeeded(
            alarmUID: AlarmUIDStore.uid(for: entry.id, now: createdAt),
            occurrence: planned
        )
        guard shouldReport else { return }
        capture(
            .alarmFired(
                wasAppForeground: false,
                hour: entry.hour,
                isRepeating: false,
                detection: "reconcile",
                soundMode: .single,
                context: AlarmHistoryLogic.context(for: entry)
            ),
            planned
        )
    }

    /// カードで作ったアラームを、どの判断でも1回だけ記録する（#393 再レビュー）。
    private static func reportAlarmCreated(
        entry: AlarmEntry,
        capture: (AnalyticsEvent, Date?) -> Void
    ) {
        capture(
            .alarmCreated(
                hasCustomSound: true,
                isRepeating: !entry.repeatWeekdays.isEmpty,
                snoozeMinutes: entry.snoozeMinutes,
                backupMinutes: entry.backupMinutes ?? 0,
                soundMode: .single,
                fadeIn: .off,
                timeSuggestionUsed: false,
                carriedOver: true,
                source: .shareCard
            ),
            nil
        )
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
