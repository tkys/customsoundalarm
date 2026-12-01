import ActivityKit
import AppIntents
import AlarmKit

/// アラーム停止Intent
///
/// 対象の AlarmKit ID をパラメータで受け取り、停止された側に応じて
/// 「今回分の取り消し」と「次回分の登録」を行う（#110）。
/// 試しに鳴らすアラーム（#109）も同じ Intent で停止する。
struct DismissAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "dismiss_alarm_intent"

    /// ショートカット App の動作一覧には出さない（#195）。
    /// アラーム ID を手で入れる作りで、単体では使えない。
    /// ライブアクティビティの停止ボタンからは今までどおり呼べる。
    static let isDiscoverable = false

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init() {
        self.alarmID = ""
    }

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    func perform() async throws -> some IntentResult {
        let now = Date()
        // バックグラウンド起動直後の同期を intent きっかけとして記録する（#163）
        AppGroup.lastStopIntentAt = now
        let hour = Calendar.current.component(.hour, from: now)
        let stoppedID = UUID(uuidString: alarmID)

        let alarms = (try? AlarmManager.shared.alarms) ?? []
        let activeIDs = Set(alarms.map(\.id))
        let alertingIDs = Set(alarms.filter { $0.state == .alerting }.map(\.id))
        let testRecords = AppGroup.testAlarmRecords

        // 1) 試しに鳴らすアラーム
        let isTestRing = stoppedID.map { id in
            testRecords.contains { $0.id == id }
        } ?? TestRingLogic.isTestStop(
            activeIDs: activeIDs,
            alertingIDs: alertingIDs,
            records: testRecords,
            now: now
        )

        if isTestRing {
            for record in testRecords {
                try? AlarmManager.shared.cancel(id: record.id)
            }
            AppGroup.testAlarmRecords = []
            await MainActor.run {
                PlaylistRenderService.shared.deleteTestRingSound()
            }
            AlarmEventBuffer.enqueue(PendingAlarmEvent(
                name: AnalyticsEvent.testRingStopped(hour: hour).name,
                properties: [:],
                hour: hour,
                timestamp: now
            ))
            return .result()
        }

        // 2) 本体 / 最終アラーム
        let primary = AlarmIDMaps.loadPrimary()
        let backup = AlarmIDMaps.loadBackup()
        let coverage = AlarmIDMaps.loadSkipCoverage()
        var stoppedSoundMode: PlaylistSoundMode = .single
        var stoppedEntry: AlarmEntry?
        var needsSkipResync = false

        if let stoppedID {
            let entries = AppGroup.savedAlarmEntries
            let action = AlarmIDMaps.stopAction(
                of: stoppedID,
                primary: primary,
                backup: backup,
                coverage: coverage
            )
            let entryID = action.entryID
            let entry = entryID.flatMap { id in entries.first { $0.id == id } }
            stoppedEntry = entry
            let playOrder = await MainActor.run {
                PlaylistStore.shared.playlist(id: entry?.playlistID)?.playOrder
            }
            stoppedSoundMode = AlarmSoundModeLogic.soundMode(
                playlistID: entry?.playlistID,
                playOrder: playOrder
            )
            let primaryID = entryID.flatMap { primary[$0] }
            let primaryState = alarms.first(where: { $0.id == primaryID })?.state

            // 一回限りの本体は「次回」が無い
            let nextDate = entry.flatMap {
                BackupAlarmLogic.nextBackupDate(
                    for: $0,
                    after: now,
                    skippingCurrentOccurrence: true
                )
            }

            let actions = StopActionPlanner.plan(
                stoppedAlarmID: stoppedID,
                primary: primary,
                backup: backup,
                primaryState: primaryState,
                hasNextBackup: nextDate != nil
            )

            var scheduledNext = false
            for stopAction in actions {
                switch stopAction {
                case .cancel(let id):
                    try? AlarmManager.shared.cancel(id: id)
                case .stop(let id):
                    // 繰り返しの本体は消さず、スヌーズのカウントダウンだけ止める
                    try? AlarmManager.shared.stop(id: id)
                case .scheduleNextBackup(let entryID):
                    guard let entry, let nextDate else { continue }
                    let newID = UUID()
                    let soundFileName = AppGroup.backupSoundNames[entryID] ?? BackupAlarmSound.fileName
                    let config = BackupAlarmFactory.configuration(
                        for: entry,
                        fireDate: nextDate,
                        alarmID: newID,
                        displayName: "",
                        soundFileName: soundFileName
                    )
                    if (try? await AlarmManager.shared.schedule(id: newID, configuration: config)) != nil {
                        var map = AlarmIDMaps.loadBackup()
                        map[entryID] = newID
                        AlarmIDMaps.saveBackup(map)
                        var signatures = AppGroup.backupAlarmSignatures
                        signatures[entryID] = BackupAlarmScheduleSignature(
                            entry: entry,
                            fireDate: nextDate,
                            soundFileName: soundFileName
                        )
                        AppGroup.backupAlarmSignatures = signatures
                        scheduledNext = true
                    }
                }
            }

            if !scheduledNext, let entryID {
                var map = AlarmIDMaps.loadBackup()
                map.removeValue(forKey: entryID)
                AlarmIDMaps.saveBackup(map)
                var signatures = AppGroup.backupAlarmSignatures
                signatures.removeValue(forKey: entryID)
                AppGroup.backupAlarmSignatures = signatures
            }

            let snoozesBefore = entryID.flatMap { AppGroup.snoozeCounts[$0] }

            if let entryID {
                var counts = AppGroup.snoozeCounts
                counts.removeValue(forKey: entryID)
                AppGroup.snoozeCounts = counts
            }

            switch action.role {
            case .primary(let entryID):
                // 直後の同期で「今回の締め切り」を復活させない
                var canceled = AppGroup.backupCanceledAt
                canceled[entryID] = now
                AppGroup.backupCanceledAt = canceled

                // 実際に今回分を取り消したときだけ計測する
                if action.counterpartAlarmID != nil {
                    AlarmEventBuffer.enqueue(PendingAlarmEvent(
                        name: AnalyticsEvent.backupAlarmCancelledByStop.name,
                        properties: [:],
                        timestamp: now
                    ))
                }

                // 全曜日を外したときの本体（.fixed）は、止めたら補完と同じように
                // 過ぎた休みを落として次の回を登録する（#197 レビュー）。
                if let entry, !entry.repeatWeekdays.isEmpty,
                   AlarmSkipLogic.primaryUsesFixed(for: entry, after: now) {
                    needsSkipResync = true
                }

                // 祝日・休みの設定があるアラームは、日付が変わった最初の停止で
                // 軽く同期する。補完が無い期間でも新しい祝日を反映する（#197 レビュー）。
                if let entry,
                   entry.skipsHolidays || !entry.skipDates.isEmpty,
                   AlarmSkipLogic.shouldReconcileOnStop(
                       entry: entry,
                       lastDay: AppGroup.lastSkipReconcileDay,
                       today: now
                   ) {
                    AppGroup.lastSkipReconcileDay = AlarmSkipLogic.dateKey(now)
                    needsSkipResync = true
                }
            case .coverage(let entryID):
                // 補完の回も本体の1回として扱う。最終アラームの取り消しは
                // StopActionPlanner の .cancel が行う（#197 レビュー）。
                var canceled = AppGroup.backupCanceledAt
                canceled[entryID] = now
                AppGroup.backupCanceledAt = canceled
                if action.counterpartAlarmID != nil {
                    AlarmEventBuffer.enqueue(PendingAlarmEvent(
                        name: AnalyticsEvent.backupAlarmCancelledByStop.name,
                        properties: [:],
                        timestamp: now
                    ))
                }
                needsSkipResync = true
            case .backup(let entryID):
                var canceled = AppGroup.backupCanceledAt
                canceled.removeValue(forKey: entryID)
                AppGroup.backupCanceledAt = canceled

                // 寝過ごし防止が鳴って止められた（主指標・#124）。
                // アプリが閉じていても AlarmEventBuffer 経由で届く。
                if let pending = BackupStopAnalytics.pendingEvent(
                    role: .backup(entryID: entryID),
                    entry: entry,
                    snoozesBefore: snoozesBefore,
                    hour: hour,
                    timestamp: now
                ) {
                    AlarmEventBuffer.enqueue(pending)
                }
            case .unknown:
                break
            }

            // アプリ停止中に鳴った分を、止めた記録から alarm_fired で補う（#263）。
            // observer / reconcile で送信済み、またはスヌーズ後の再停止なら送らない。
            switch action.role {
            case .primary, .coverage:
                if let entry = stoppedEntry,
                   let stoppedAlarm = alarms.first(where: { $0.id == stoppedID }),
                   let occurrence = AlarmFireOccurrence.date(
                       for: stoppedAlarm.schedule,
                       now: now
                   ) {
                    let uid = AlarmUIDStore.uid(for: entry.id, now: now)
                    if AlarmFireTracker.markIfNeeded(
                        alarmUID: uid,
                        occurrence: occurrence
                    ) {
                        let context = AlarmHistoryLogic.context(for: entry, now: now)
                        let firedEvent = AlarmFiredBackfill.event(
                            entry: entry,
                            soundMode: stoppedSoundMode,
                            context: context
                        )
                        AlarmLocalHistoryStore.append(
                            event: firedEvent.name,
                            properties: firedEvent.properties,
                            now: now
                        )
                        AlarmEventBuffer.enqueue(PendingAlarmEvent(
                            event: firedEvent,
                            timestamp: now
                        ))
                    }
                }
            case .backup, .unknown:
                break
            }

            // シャッフル／1曲ランダムは、停止した次の回に向けて順番を作り直す（#151）。
            if case .primary = action.role,
               let entry,
               playOrder?.changesOrderOnStop == true,
               let oldPrimaryID = primaryID,
               stoppedID == oldPrimaryID {
                if entry.repeatWeekdays.isEmpty {
                    // 1回きりは次の登録までオフになるため、印だけ残す（#212）。
                    await AlarmScheduler.shared.markPendingShuffleRefresh(for: entry)
                } else {
                    await AlarmScheduler.shared.reschedulePrimaryAfterStop(
                        entry: entry,
                        oldAlarmID: oldPrimaryID
                    )
                }
            }

            // 補完の .fixed、全曜日を外した本体、祝日・休みの設定があるアラームを
            // 止めたときは、その場で過ぎた休みを落として同期する（#197）。
            if let coverageEntryID = AlarmIDMaps.skipCoverageEntryID(
                of: stoppedID,
                map: coverage
            ) {
                await resyncSkipSchedule(
                    entryID: coverageEntryID,
                    stoppedAlarmID: stoppedID
                )
            } else if needsSkipResync, let entryID = action.entryID {
                await resyncSkipSchedule(entryID: entryID)
            }
        }

        let stoppedContext = stoppedEntry.map {
            AlarmHistoryLogic.context(for: $0, now: now)
        }
        var stoppedProperties: [String: String] = [
            "sound_mode": stoppedSoundMode.analyticsValue
        ]
        var stoppedInts: [String: Int] = [:]
        if let stoppedContext {
            for (key, value) in stoppedContext.properties {
                if let int = value as? Int {
                    stoppedInts[key] = int
                } else {
                    stoppedProperties[key] = String(describing: value)
                }
            }
            var local = stoppedContext.properties
            local["sound_mode"] = stoppedSoundMode.analyticsValue
            AlarmLocalHistoryStore.append(
                event: AnalyticsEvent.alarmStopped(hour: hour).name,
                properties: local,
                now: now
            )
        }
        AlarmEventBuffer.enqueue(PendingAlarmEvent(
            name: AnalyticsEvent.alarmStopped(
                hour: hour,
                soundMode: stoppedSoundMode
            ).name,
            properties: stoppedProperties,
            intProperties: stoppedInts.isEmpty ? nil : stoppedInts,
            hour: hour,
            timestamp: now
        ))

        // 試作（#343 spike）: 止めたあと、60分以内に鳴る残りのアラームを Live Activity に出す。
        // DismissAlarmIntent はバックグラウンドで動くため、ここから Activity.request が
        // 通るかを実機で確かめる。失敗してもアラームの停止処理には影響させない。
        let remainingTimes = AppGroup.savedAlarmEntries
            .filter { $0.isEnabled && $0.id != stoppedEntry?.id }
            .compactMap { $0.nextFireDate(from: now) }
            .filter { $0 > now && $0 <= now.addingTimeInterval(60 * 60) }
            .sorted()
        if remainingTimes.isEmpty {
            SpikeRemainingLALog.append("no remaining")
        } else {
            do {
                let content = ActivityContent(
                    state: RemainingAlarmsAttributes.ContentState(times: remainingTimes),
                    staleDate: remainingTimes.last?.addingTimeInterval(60)
                )
                let activity = try Activity<RemainingAlarmsAttributes>.request(
                    attributes: RemainingAlarmsAttributes(),
                    content: content,
                    pushType: nil
                )
                SpikeRemainingLALog.append("activity \(activity.id)")
            } catch {
                SpikeRemainingLALog.append("error \(String(describing: error))")
            }
        }

        return .result()
    }

    /// 休みの補完を止めたあと、過ぎた休みを落として元の予定に戻す（#197）。
    private func resyncSkipSchedule(
        entryID: UUID,
        stoppedAlarmID: UUID? = nil
    ) async {
        if let stoppedAlarmID {
            var map = AlarmIDMaps.loadSkipCoverage()
            map[entryID]?.removeValue(forKey: stoppedAlarmID)
            if map[entryID]?.isEmpty == true {
                map.removeValue(forKey: entryID)
            }
            AlarmIDMaps.saveSkipCoverage(map)
        }

        await MainActor.run {
            AlarmStore.shared.reload()
            if let entry = AlarmStore.shared.alarms.first(where: { $0.id == entryID }) {
                let pruned = AlarmSkipLogic.pruning(entry, now: Date())
                if pruned.skipDates != entry.skipDates
                    || pruned.holidayRingOverrides != entry.holidayRingOverrides {
                    AlarmStore.shared.update(pruned)
                }
            }
            AlarmScheduler.shared.syncAlarms(
                AlarmStore.shared.alarms,
                forceRescheduleEntryIDs: [entryID],
                trigger: .intent
            )
        }
        await AlarmScheduler.shared.waitForPendingSync()
    }
}
