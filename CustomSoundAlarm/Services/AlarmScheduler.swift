import Foundation
import AlarmKit
import SwiftUI
import os

// MARK: - TestRingPermission

/// 試しに鳴らすボタンの有効/無効を決めるための権限状態（#109）。
enum TestRingPermission: Equatable, Sendable {
    case unknown
    case allowed
    case denied
}

/// 試し鳴らしの登録結果（#150）。
/// 失敗時は理由を添え、画面のその場表示と `test_ring_failed` 計測に使う。
enum TestRingResult: Equatable, Sendable {
    /// 登録した試しアラームの ID（鳴り始めの検知に使う・#310）。
    case scheduled(id: UUID)
    case failed(TestRingFailureReason)
}

// MARK: - AlarmScheduler

@Observable
@MainActor
final class AlarmScheduler {
    static let shared = AlarmScheduler()

    private let logger = Logger(subsystem: "com.tkysdev.customsoundalarm", category: "AlarmScheduler")
    private nonisolated(unsafe) let manager: any AlarmManaging

    private(set) var scheduledAlarmCount: Int = 0

    /// いま AlarmKit に登録されている数（本体・寝過ごし防止・試しアラーム）。
    /// 連続アラームの提案で、上限に近いかを判断する（#198）。
    var registeredAlarmCount: Int {
        alarmIDMap.count
            + backupAlarmIDMap.count
            + AppGroup.testAlarmRecords.count
    }

    /// 試しに鳴らすボタンの権限状態（#109）
    private(set) var testRingPermission: TestRingPermission = .unknown

    /// AlarmKit の許可状態（#230）
    private(set) var permissionStatus: AlarmPermissionStatus = .unknown

    /// いずれかのアラームが鳴動中か（アップデート案内の抑制・#116）
    private(set) var isAlarmRinging: Bool = false

    /// 試しに鳴らすアラームが登録中/鳴動中か（アップデート案内の抑制・#116）
    var isTestRingActive: Bool {
        !AppGroup.testAlarmRecords.isEmpty
    }

    /// 登録中の試しアラームの ID（#310）。止めた・掃除されたら減る。
    private(set) var testRingActiveIDs: Set<UUID> = []

    /// いま鳴っている試しアラームの ID（#310）。`.alerting` の間だけ入る。
    private(set) var testRingAlertedIDs: Set<UUID> = []

    /// `test_ring_alerted` を同じアラームで二重に送らないための記録
    @ObservationIgnored
    private var reportedTestRingAlertIDs: Set<UUID> = []

    /// 試しアラームの記録ごとの掃除タスク（60秒後にキャンセルする）
    @ObservationIgnored
    private var testRingCleanupTasks: [UUID: Task<Void, Never>] = [:]

    /// AlarmEntry.id → AlarmKit Alarm.ID のマッピング
    private var alarmIDMap: [UUID: Alarm.ID] = [:]

    /// AlarmEntry.id → 最終アラームの AlarmKit Alarm.ID のマッピング（#110）
    private var backupAlarmIDMap: [UUID: Alarm.ID] = [:]

    /// sync の直列化用（実行中の同期を止めず、終わってから次を実行する）
    private var syncTask: Task<Void, Never>?

    /// 短い間に続いた同期をまとめるための、次に実行する1件（#342）。
    private var pendingSync: PendingSync?
    /// まとめた同期を実行するワーカー（#342）。
    private var syncWorker: Task<Void, Never>?
    /// 続けて呼ばれた同期を待つ時間（#342）。テストで短くできる。
    var syncDebounceMilliseconds: Int = 500

    private struct PendingSync {
        var entries: [AlarmEntry]
        var forceRescheduleEntryIDs: Set<UUID>
        var editedEntryIDs: Set<UUID>
        var trigger: AlarmSyncTrigger
    }

    /// その同期で AlarmKit に送った予約・取消の回数（#342）。
    private final class SyncCallCounts {
        var scheduled = 0
        var cancelled = 0
    }
    private var syncCallCounts: SyncCallCounts?

    /// 延期した作り直しの再試行（#163）。アプリが生きている間のベストエフォート。
    private var deferredRetryTask: Task<Void, Never>?

    /// 状態監視タスク（重複防止用にハンドル保持）
    private var observationTask: Task<Void, Never>?

    /// ID マッピングの永続化キー
    private var idMapKey: String { AlarmIDMaps.primaryKey }

    /// 最終アラームの ID マッピングの永続化キー（#110）
    private var backupIDMapKey: String { AlarmIDMaps.backupKey }

    /// 同一 AlarmEntry.ID に対して alarm_fired を1回だけ送るための記録（observer 系）
    @ObservationIgnored
    private var firedReportedThisSession: Set<Alarm.ID> = []

    /// 最終アラームの backup_alarm_fired を1回だけ送るための記録（#110）
    @ObservationIgnored
    private var backupFiredReportedThisSession: Set<Alarm.ID> = []

    /// 本番は `shared` を使う。テストでは偽の `AlarmManaging` を渡す。
    init(manager: any AlarmManaging = SystemAlarmManager()) {
        self.manager = manager
        loadIDMap()
        loadBackupIDMap()
        refreshTestRingPermission()
        refreshPermissionStatus()
    }

    /// アラーム一覧の許可バナー用に、現在の許可状態を更新する（#230）。
    func refreshPermissionStatus() {
        #if DEBUG
        if let override = Self.uiTestAlarmPermissionOverride {
            permissionStatus = override
            return
        }
        #endif
        switch manager.authorizationState {
        case .authorized: permissionStatus = .authorized
        case .denied: permissionStatus = .denied
        case .notDetermined: permissionStatus = .notDetermined
        @unknown default: permissionStatus = .unknown
        }
    }

    /// 試しに鳴らすボタンの権限状態を更新する（#109）
    func refreshTestRingPermission() {
        #if DEBUG
        if let override = Self.uiTestPermissionOverride {
            testRingPermission = override
            return
        }
        #endif
        switch manager.authorizationState {
        case .authorized: testRingPermission = .allowed
        case .denied: testRingPermission = .denied
        case .notDetermined: testRingPermission = .unknown
        @unknown default: testRingPermission = .unknown
        }
    }

    #if DEBUG
    /// UIテスト用: 許可バナーの状態を強制する（#230）。
    static var uiTestAlarmPermissionOverride: AlarmPermissionStatus? {
        if CommandLine.arguments.contains("-uitest-alarm-permission-denied") { return .denied }
        if CommandLine.arguments.contains("-uitest-alarm-permission-not-determined") { return .notDetermined }
        if CommandLine.arguments.contains("-uitest-alarm-permission-authorized") { return .authorized }
        return nil
    }

    /// UIテスト用: 「今すぐ鳴らす」の権限状態を強制する（#150）。
    /// 引数なしなら nil（実際の状態を使う）。
    static var uiTestPermissionOverride: TestRingPermission? {
        if CommandLine.arguments.contains("-uitest-test-ring-denied") { return .denied }
        if CommandLine.arguments.contains("-uitest-test-ring-not-determined") { return .unknown }
        // シミュレータで「押すと試し鳴らしが始まる」ところまで確かめる用（#309）
        if CommandLine.arguments.contains("-uitest-test-ring-allowed") { return .allowed }
        return nil
    }
    #endif

    /// 試しに鳴らせる状態か（ボタンの有効条件）
    var canScheduleTestRing: Bool {
        testRingPermission == .allowed
    }

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        switch manager.authorizationState {
        case .notDetermined:
            do {
                let state = try await manager.requestAuthorization()
                if state == .authorized {
                    recordPermissionStatus(.authorized)
                    return true
                } else {
                    recordPermissionStatus(.denied)
                    return false
                }
            } catch {
                logger.error("AlarmKit authorization failed: \(error.localizedDescription)")
                recordPermissionStatus(.requestFailed)
                return false
            }
        case .authorized:
            recordPermissionStatus(.authorized)
            return true
        case .denied:
            recordPermissionStatus(.denied)
            return false
        @unknown default:
            recordPermissionStatus(.unknown)
            return false
        }
    }

    /// 権限状態を計測する（#91-2）。
    /// **前回送信時と状態が変わったときだけ**送る（状態を永続化して比較）。
    /// 従来はセッション内メモリ比較だったため実質起動ごとに送信され、
    /// 6.8回/人を消費していた。判定は `AnalyticsThrottle`（純粋関数）。
    private func recordPermissionStatus(_ status: AlarmPermissionStatus) {
        let lastSent = AppGroup.lastReportedPermissionStatus
            .flatMap { AlarmPermissionStatus(rawValue: $0) }
        guard AnalyticsThrottle.shouldSendPermissionStatus(current: status, lastSent: lastSent) else { return }
        AppGroup.lastReportedPermissionStatus = status.rawValue
        AnalyticsService.shared.capture(.alarmPermission(status: status))
    }

    /// 1回きりのランダム／シャッフルが鳴ったあと、次に登録するとき新しい順番にする印（#212）。
    /// 発火後にオフになっても、エントリが存在する間は消さない。
    func markPendingShuffleRefresh(for entry: AlarmEntry) {
        guard entry.repeatWeekdays.isEmpty,
              AlarmSoundModeResolver.changesOrderOnStop(for: entry) else {
            return
        }
        var pending = AppGroup.pendingShuffleRefreshEntryIDs
        pending.insert(entry.id)
        AppGroup.pendingShuffleRefreshEntryIDs = pending
    }

    // MARK: - Reconciliation (起動時の整合性チェック)

    /// アプリ起動時に AlarmKit の状態と AlarmStore を突合し、
    /// 発火済みの一回限りアラームを自動 OFF にする
    func reconcileOnLaunch() {
        // 試しのアラームは永続化しない。前回起動時に残っていれば確実にキャンセルする（#109）
        cancelAllTestAlarms()

        let activeAlarmIDs: Set<Alarm.ID>
        do {
            let alarms = try manager.alarmSnapshots()
            activeAlarmIDs = Set(alarms.map(\.id))
            isAlarmRinging = alarms.contains { $0.state == .alerting }
        } catch {
            logger.error("Failed to fetch alarms for reconciliation: \(error.localizedDescription)")
            return
        }

        let store = AlarmStore.shared
        let reconcileNow = Date()
        var didChange = false

        // 全体の休みの間に鳴るはずだった1回きりが時刻を過ぎたら、
        // 鳴った扱いにせずオフにして休みの対象から外す（#305）。
        AlarmSkipService.expireGloballySkippedOneTimeAlarms(now: reconcileNow)

        // 計測用の発火予定日時は、有効なアラームの分だけ残す（#263）
        var scheduledFireDates = AppGroup.primaryScheduledFireDates
        let enabledEntryIDs = Set(store.alarms.filter(\.isEnabled).map(\.id))
        scheduledFireDates = scheduledFireDates.filter { enabledEntryIDs.contains($0.key) }
        AppGroup.primaryScheduledFireDates = scheduledFireDates

        let todayKey = AlarmSkipLogic.dateKey(reconcileNow)
        for alarm in store.alarms where alarm.isEnabled && alarm.repeatWeekdays.isEmpty {
            // まだ来ていない休みの日がある一回限りは、鳴らずに終わる日まで残す（#197）
            if alarm.skipDates.contains(where: { $0 >= todayKey }) {
                continue
            }
            // 全体の休みで止めている1回きりも、鳴るはずの時刻までは残す（#305）。
            // ここで continue しないと「AlarmKit に無い＝鳴った」と見なしてしまう。
            if let skip = AppGroup.globalSkip,
               let occurrence = AlarmSkipLogic.globallySkippedOneTimeOccurrence(
                   for: alarm,
                   globalSkip: skip
               ),
               occurrence > reconcileNow {
                continue
            }
            if let mappedID = alarmIDMap[alarm.id], !activeAlarmIDs.contains(mappedID) {
                // 発火済みの一回限りアラーム → 遡及記録してから無効化
                let scheduledAt = AppGroup.primaryScheduledFireDates[alarm.id]
                let shouldReport: Bool
                if let scheduledAt {
                    shouldReport = AlarmFireTracker.markIfNeeded(
                        alarmUID: AlarmUIDStore.uid(for: alarm.id),
                        occurrence: scheduledAt
                    )
                } else {
                    shouldReport = true
                }
                if shouldReport {
                    AnalyticsService.shared.capture(
                        .alarmFired(
                            wasAppForeground: false,
                            hour: alarm.hour,
                            isRepeating: false,
                            detection: "reconcile",
                            soundMode: AlarmSoundModeResolver.soundMode(for: alarm),
                            context: AlarmHistoryLogic.context(for: alarm)
                        ),
                        timestamp: scheduledAt
                    )
                }
                if scheduledAt != nil {
                    var dates = AppGroup.primaryScheduledFireDates
                    dates.removeValue(forKey: alarm.id)
                    AppGroup.primaryScheduledFireDates = dates
                }
                markPendingShuffleRefresh(for: alarm)
                store.toggleEnabled(alarm, recordEvent: false)
                alarmIDMap.removeValue(forKey: alarm.id)
                var primaryNames = AppGroup.primarySoundNames
                primaryNames.removeValue(forKey: alarm.id)
                AppGroup.primarySoundNames = primaryNames
                if let backupID = backupAlarmIDMap.removeValue(forKey: alarm.id) {
                    try? manager.cancel(id: backupID)
                    var soundNames = AppGroup.backupSoundNames
                    soundNames.removeValue(forKey: alarm.id)
                    AppGroup.backupSoundNames = soundNames
                    logger.info("Reconcile: cancelled backup for one-time alarm: \(alarm.label)")
                }
                var counts = AppGroup.snoozeCounts
                counts.removeValue(forKey: alarm.id)
                AppGroup.snoozeCounts = counts
                didChange = true
                logger.info("Reconcile: one-time alarm auto-disabled: \(alarm.label)")
            }
        }

        if didChange {
            saveIDMap()
            saveBackupIDMap()
        }

        // 最終アラームの整合性（無効/削除されたアラームの取り残しを消す）
        cancelOrphanBackupAlarms(entries: store.alarms)

        // スヌーズ待機中（.countdown）のアラームを遡及記録（App Group 永続化で二重計上防止）
        var snoozedIDs = AppGroup.snoozedAlarmEntryIDs
        for alarm in (try? manager.alarmSnapshots()) ?? [] where alarm.state == .countdown {
            guard let entryID = alarmIDMap.first(where: { $0.value == alarm.id })?.key,
                  !snoozedIDs.contains(entryID)
            else { continue }
            snoozedIDs.insert(entryID)
            var counts = AppGroup.snoozeCounts
            counts[entryID, default: 0] += 1
            AppGroup.snoozeCounts = counts
            let entry = AlarmStore.shared.alarms.first { $0.id == entryID }
            AnalyticsService.shared.capture(.alarmSnoozed(
                from: "reconcile",
                context: entry.map { AlarmHistoryLogic.context(for: $0) }
            ))
            logger.info("Reconcile: detected snoozing alarm: \(alarm.id)")
        }
        // .countdown でなくなったアラームをクリーンアップ
        let currentCountdownEntryIDs = Set(((try? manager.alarmSnapshots()) ?? []).compactMap { alarm in
            alarm.state == .countdown
                ? alarmIDMap.first(where: { $0.value == alarm.id })?.key
                : nil
        })
        snoozedIDs.formIntersection(currentCountdownEntryIDs)
        AppGroup.snoozedAlarmEntryIDs = snoozedIDs
    }

    // MARK: - Scheduling

    /// 全アラームを同期（直列化: 連続呼び出し時は前回をキャンセルし最新のみ実行）
    func syncAlarms(
        _ entries: [AlarmEntry],
        forceRescheduleEntryIDs: Set<UUID> = [],
        editedEntryIDs: Set<UUID> = [],
        trigger: AlarmSyncTrigger
    ) {
        #if DEBUG
        // UIテストでオンのアラームを入れても、シミュレータで鳴らさない（#206 / #230）
        if AppGroup.isUITestSkipAlarmSync { return }
        #endif

        // 短い間に続いた同期は1回にまとめる（#342）。中身は最後の呼び出しを採り、
        // 強制・即時反映の ID は落とさないように和を取る。
        if var pending = pendingSync {
            pending.entries = entries
            pending.forceRescheduleEntryIDs.formUnion(forceRescheduleEntryIDs)
            pending.editedEntryIDs.formUnion(editedEntryIDs)
            // .intent は「バックグラウンドかもしれないので描画しない・掃除しない」を
            // 表す。まとめる要求のどれかが .intent なら、制約の強い .intent を残す。
            pending.trigger = (pending.trigger == .intent || trigger == .intent)
                ? .intent
                : trigger
            pendingSync = pending
        } else {
            pendingSync = PendingSync(
                entries: entries,
                forceRescheduleEntryIDs: forceRescheduleEntryIDs,
                editedEntryIDs: editedEntryIDs,
                trigger: trigger
            )
        }
        startSyncWorkerIfNeeded()
    }

    /// まとめた同期を実行するワーカーを、まだ無ければ始める（#342）。
    private func startSyncWorkerIfNeeded() {
        guard syncWorker == nil, pendingSync != nil else { return }
        syncWorker = Task { [weak self] in
            await self?.runSyncWorker()
        }
    }

    /// デバウンスしてから、その時点の最後の1件を実行する（#342）。
    /// `syncTask` の鎖には乗せるので、実行中の同期や停止後の作り直しとは重ならない。
    private func runSyncWorker() async {
        while !Task.isCancelled {
            if syncDebounceMilliseconds > 0 {
                try? await Task.sleep(for: .milliseconds(syncDebounceMilliseconds))
            }
            guard !Task.isCancelled else { break }
            guard let request = pendingSync else { break }
            pendingSync = nil
            await enqueueSync(request)
        }
        syncWorker = nil
        // 終わる直前に次の要求が来ていたら、もう一度始める。
        if pendingSync != nil { startSyncWorkerIfNeeded() }
    }

    /// 実行中の同期の後ろに、1件の同期を直列でつなぐ（#163 の取り残し防止）。
    private func enqueueSync(_ request: PendingSync) async {
        let previous = syncTask
        let task = Task { [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.performSync(
                request.entries,
                forceRescheduleEntryIDs: request.forceRescheduleEntryIDs,
                editedEntryIDs: request.editedEntryIDs,
                trigger: request.trigger
            )
        }
        syncTask = task
        await task.value
    }

    /// 実行中の同期が終わるまで待つ（テスト用）。
    /// まとめ待ち・実行中のワーカー・停止後の作り直しの鎖をすべて待つ（#342）。
    func waitForPendingSync() async {
        while true {
            if let worker = syncWorker {
                await worker.value
            } else if pendingSync != nil {
                startSyncWorkerIfNeeded()
                continue
            }
            if let tail = syncTask {
                await tail.value
            }
            if syncWorker == nil, pendingSync == nil {
                return
            }
        }
    }

    /// 本体アラームの対応表（テスト・デバッグ表示用）。
    var primaryAlarmIDMap: [UUID: Alarm.ID] { alarmIDMap }

    /// プレイリストの編集・音削除後に、そのプレイリストを使うアラームを再登録する（#160）。
    func resync(entriesUsingPlaylist playlistID: UUID) {
        let entries = AlarmStore.shared.alarms
        let entryIDs = PlaylistResyncLogic.entryIDs(
            entries: entries,
            playlistID: playlistID
        )
        guard !entryIDs.isEmpty else { return }
        // 書き出しファイル名は署名に入る。中身が変われば prepareSound が
        // 新しいファイル名を返し、署名比較だけで作り直される（#342）。
        syncAlarms(entries, trigger: .playlist)
    }

    private func performSync(
        _ entries: [AlarmEntry],
        forceRescheduleEntryIDs: Set<UUID> = [],
        editedEntryIDs: Set<UUID> = [],
        trigger: AlarmSyncTrigger
    ) async {
        guard !Task.isCancelled else { return }
        let callCounts = SyncCallCounts()
        syncCallCounts = callCounts
        defer { syncCallCounts = nil }

        // 現在 AlarmKit に登録中のファイル名を渡し、鳴らす予定のファイルを消さない（#151）
        let registeredSoundFileNames = Set(AppGroup.primarySoundNames.values)
            .union(AppGroup.backupSoundNames.values)
        PlaylistRenderService.shared.cleanupUnusedFiles(
            inputs: entries.map(\.playlistRenderInput),
            keeping: registeredSoundFileNames
        )

        guard await requestAuthorization() else {
            logger.warning("AlarmKit not authorized, skipping alarm sync")
            return
        }

        let activeStates: [Alarm.ID: Alarm.State]
        do {
            activeStates = Dictionary(uniqueKeysWithValues: try manager.alarmSnapshots().map { ($0.id, $0.state) })
        } catch {
            logger.error("Failed to fetch alarm states: \(error.localizedDescription)")
            return
        }

        // 停止時に発火分のため延期したシャッフル順の作り直し（#163）。
        // 1回きりのアラームは発火後にオフになるため、有効な ID ではなく
        // 「存在するエントリ」と交差して、オフの間も印を残す（#212）。
        let enabledEntryIDs = Set(entries.filter(\.isEnabled).map(\.id))
        var pendingShuffleRefresh = AppGroup.pendingShuffleRefreshEntryIDs
        pendingShuffleRefresh.formIntersection(Set(entries.map(\.id)))
        AppGroup.pendingShuffleRefreshEntryIDs = pendingShuffleRefresh
        // バックグラウンド起動（intent）では新しい順番の書き出しをせず、
        // 前面復帰か次の同期に回す（#163 レビュー）。
        let pendingShuffleForThisSync = trigger == .intent
            ? Set<UUID>()
            : pendingShuffleRefresh
        var effectiveForceEntryIDs = forceRescheduleEntryIDs
        effectiveForceEntryIDs.formUnion(pendingShuffleForThisSync)

        // 署名計算（#163）。プレイリストは内容が変わっていなければキャッシュを使う。
        // 計測イベントは実際に登録するときだけ送る（reportEvents: false）。
        var desiredSignatures: [UUID: AlarmScheduleSignature] = [:]
        for entry in entries where entry.isEnabled {
            guard !Task.isCancelled else { return }
            if trigger == .intent {
                // バックグラウンド起動では描画しない。キャッシュがあればその署名、
                // 無ければ署名を作らず既存の登録を維持する。
                if let soundFileName = PlaylistRenderService.shared.cachedSoundFileName(
                    for: entry.playlistRenderInput
                ) {
                    desiredSignatures[entry.id] = AlarmScheduleSignature(
                        entry: entry,
                        soundFileName: soundFileName,
                        displayName: soundDisplayName(for: entry)
                    )
                }
                continue
            }
            let resolution = await PlaylistRenderService.shared.prepareSound(
                for: entry.playlistRenderInput,
                forceNewOrder: pendingShuffleForThisSync.contains(entry.id),
                reportEvents: false
            )
            desiredSignatures[entry.id] = AlarmScheduleSignature(
                entry: entry,
                soundFileName: resolution.fileName,
                displayName: soundDisplayName(for: entry)
            )
        }

        let syncNow = Date()
        let diff = computeSyncDiff(
            oldMap: alarmIDMap,
            entries: entries,
            activeStates: activeStates,
            forceRescheduleEntryIDs: effectiveForceEntryIDs,
            signatures: AppGroup.primaryAlarmSignatures,
            desiredSignatures: desiredSignatures,
            editedEntryIDs: editedEntryIDs,
            now: syncNow
        )

        // Cancel alarms for disabled/deleted entries
        for entryID in diff.cancelEntryIDs {
            guard let alarmID = alarmIDMap[entryID] else { continue }
            do {
                syncCallCounts?.cancelled += 1
                try manager.cancel(id: alarmID)
                logger.info("Cancelled alarm for removed entry: \(entryID)")
            } catch {
                logger.error("Failed to cancel alarm \(alarmID): \(error.localizedDescription)")
            }
        }

        // Cancel old alarms for entries being rescheduled (before scheduling new ones).
        // プレイリストのアラームは、新しい登録に成功するまで古い方を残す
        // （差し替えに失敗しても前の音で鳴る・#151）。
        let playlistEntryIDs = Set(
            entries.filter(\.usesPlaylistFeatures).map(\.id)
        )
        var deferredOldAlarmIDs: [UUID: Alarm.ID] = [:]
        for (entryID, oldAlarmID) in diff.rescheduleAlarmIDs {
            if playlistEntryIDs.contains(entryID) {
                deferredOldAlarmIDs[entryID] = oldAlarmID
                continue
            }
            do {
                syncCallCounts?.cancelled += 1
                try manager.cancel(id: oldAlarmID)
                logger.info("Cancelled old alarm for reschedule: \(oldAlarmID)")
            } catch {
                logger.error("Failed to cancel old alarm \(oldAlarmID): \(error.localizedDescription)")
            }
        }

        // 無効・削除されたアラームの登録中ファイル名を落とす（掃除は次回同期で行う）
        let enabledIDs = enabledEntryIDs
        let backupIDs = Set(
            entries.filter { $0.isEnabled && $0.backupMinutes != nil }.map(\.id)
        )
        var primaryNames = AppGroup.primarySoundNames
        primaryNames = primaryNames.filter { enabledIDs.contains($0.key) }
        AppGroup.primarySoundNames = primaryNames
        var backupNames = AppGroup.backupSoundNames
        backupNames = backupNames.filter { backupIDs.contains($0.key) }
        AppGroup.backupSoundNames = backupNames

        // Schedule new/changed entries
        var newMap = diff.keptMap
        var newlyScheduledIDs = Set<UUID>()
        for entry in diff.scheduleEntries {
            guard !Task.isCancelled else { break }
            if let alarmID = await scheduleAlarm(for: entry) {
                newMap[entry.id] = alarmID
                newlyScheduledIDs.insert(entry.id)
                if let oldAlarmID = deferredOldAlarmIDs.removeValue(forKey: entry.id) {
                    syncCallCounts?.cancelled += 1
                    try? manager.cancel(id: oldAlarmID)
                }
            } else if let oldAlarmID = deferredOldAlarmIDs[entry.id] {
                // 新しい登録に失敗したので、前のアラームを残す（#151）
                newMap[entry.id] = oldAlarmID
                AnalyticsService.shared.capture(.playlistRescheduleFailed(
                    reason: "schedule_failed"
                ))
                logger.warning("Reschedule failed; keeping previous alarm for entry: \(entry.id)")
            }
        }
        // 差し替えずに終わったプレイリストの古いアラームは対応表に残す（取り残し防止）
        for (entryID, oldAlarmID) in deferredOldAlarmIDs where newMap[entryID] == nil {
            newMap[entryID] = oldAlarmID
        }

        // 署名の保存（#163）。延期・鳴動中のエントリは古い署名を残す。
        var primarySignatures = AppGroup.primaryAlarmSignatures
        primarySignatures = primarySignatures.filter { enabledIDs.contains($0.key) }
        for (entryID, signature) in diff.signatureUpdates {
            primarySignatures[entryID] = signature
        }
        AppGroup.primaryAlarmSignatures = primarySignatures

        // 作り直しが完了したシャッフル順の待ちを外す（延期・失敗は残す）
        AppGroup.pendingShuffleRefreshEntryIDs = pendingShuffleRefresh
            .subtracting(newlyScheduledIDs)

        // 最終アラーム（#110）: 本体と必ず一緒に同期する。
        // 停止 Intent が次回分を登録している場合があるので、永続化された最新マップを読む。
        backupAlarmIDMap = AlarmIDMaps.loadBackup()
        let backupNow = Date()
        let suppressedEntryIDs = Set(entries.compactMap { entry -> UUID? in
            guard let canceledAt = AppGroup.backupCanceledAt[entry.id],
                  let nextDate = BackupAlarmLogic.nextBackupDate(
                      for: entry,
                      after: backupNow,
                      skippingCurrentOccurrence: false
                  ),
                  BackupAlarmLogic.isSuppressed(nextFireDate: nextDate, canceledAt: canceledAt)
            else { return nil }
            return entry.id
        })

        // 生成方式の版が古い .loud.caf は次の同期で作り直す（#134）。
        // プレイリストの寝過ごし防止も、存在する最初の曲の「大きくした版」を使う（#151）。
        for entry in entries where entry.isEnabled && entry.backupMinutes != nil {
            if let source = backupSourceFileName(for: entry), !source.isEmpty {
                _ = await BackupLoudVariantService.ensureVariant(for: source)
            }
        }

        var desiredBackupSignatures: [UUID: BackupAlarmScheduleSignature] = [:]
        for entry in entries where entry.isEnabled && entry.backupMinutes != nil {
            guard let nextDate = BackupAlarmLogic.nextBackupDate(
                for: entry,
                after: backupNow,
                skippingCurrentOccurrence: false
            ) else { continue }
            let source = backupSourceFileName(for: entry) ?? ""
            let soundFileName = BackupLoudVariantService.resolvedSoundFileName(
                forSourceFileName: source
            )
            desiredBackupSignatures[entry.id] = BackupAlarmScheduleSignature(
                entry: entry,
                fireDate: nextDate,
                soundFileName: soundFileName
            )
        }

        let backupDiff = BackupAlarmLogic.computeBackupSyncDiff(
            oldMap: backupAlarmIDMap,
            entries: entries,
            activeStates: activeStates,
            suppressedEntryIDs: suppressedEntryIDs,
            forceRescheduleEntryIDs: effectiveForceEntryIDs,
            signatures: AppGroup.backupAlarmSignatures,
            desiredSignatures: desiredBackupSignatures
        )

        for entryID in backupDiff.cancelEntryIDs {
            guard let backupID = backupAlarmIDMap[entryID] else { continue }
            syncCallCounts?.cancelled += 1
            try? manager.cancel(id: backupID)
            var soundNames = AppGroup.backupSoundNames
            soundNames.removeValue(forKey: entryID)
            AppGroup.backupSoundNames = soundNames
            logger.info("Cancelled backup alarm for removed entry: \(entryID)")
        }
        for (_, oldBackupID) in backupDiff.rescheduleAlarmIDs {
            syncCallCounts?.cancelled += 1
            try? manager.cancel(id: oldBackupID)
        }

        var newBackupMap = backupDiff.keptMap
        var newlyScheduledBackupIDs = Set<UUID>()
        for entry in backupDiff.scheduleEntries {
            guard !Task.isCancelled else { break }
            if let backupID = await scheduleBackupAlarm(for: entry) {
                newBackupMap[entry.id] = backupID
                newlyScheduledBackupIDs.insert(entry.id)
            }
        }

        // 登録した分は打ち切られても必ず対応表に保存する（取り残し防止）
        // 最終アラームの署名保存（#163）
        var backupSignatures = AppGroup.backupAlarmSignatures
        backupSignatures = backupSignatures.filter { backupIDs.contains($0.key) }
        for (entryID, signature) in backupDiff.signatureUpdates {
            backupSignatures[entryID] = signature
        }
        for entryID in newlyScheduledBackupIDs {
            if let signature = desiredBackupSignatures[entryID] {
                backupSignatures[entryID] = signature
            }
        }
        AppGroup.backupAlarmSignatures = backupSignatures

        alarmIDMap = newMap
        backupAlarmIDMap = newBackupMap
        scheduledAlarmCount = newMap.count
        saveIDMap()
        saveBackupIDMap()

        // 休みでくり返しから外した曜日の補完（#197）。
        // 取り残しの掃除より前に登録して対応表に載せる。
        await syncSkipCoverage(
            entries: entries,
            signatures: desiredSignatures,
            forceRecreateEntryIDs: Set(diff.scheduleEntries.map(\.id))
                .union(effectiveForceEntryIDs)
                .union(diff.rescheduleAlarmIDs.keys),
            trigger: trigger
        )

        // 取り残し（対応表に無いのに AlarmKit に残っているアラーム）を取り消す
        cancelUnmappedAlarms(trigger: trigger)

        // 同期の記録（#163）。原因切り分け用に最新50件を残す。
        // 実際に登録できたものだけを「作り直した」として数える。
        let allReasons = Array(diff.rescheduleReasons.filter {
            newlyScheduledIDs.contains($0.key)
        }.values)
            + Array(backupDiff.rescheduleReasons.filter {
                newlyScheduledBackupIDs.contains($0.key)
            }.values)
        let changedCount = allReasons.filter { $0 == .changed }.count
        let missingCount = allReasons.filter { $0 == .missing }.count
        let forcedCount = allReasons.filter { $0 == .forced }.count
        let rescheduledCount = allReasons.count
        let deferredCount = diff.deferredEntryIDs.count

        if rescheduledCount > 0 {
            AnalyticsService.shared.capture(.alarmSyncRescheduled(
                trigger: trigger,
                changed: changedCount,
                missing: missingCount,
                forced: forcedCount
            ))
        }
        if deferredCount > 0 {
            AnalyticsService.shared.capture(.alarmSyncDeferred(
                trigger: trigger,
                count: deferredCount
            ))
            scheduleDeferredRetry()
        } else {
            deferredRetryTask?.cancel()
            deferredRetryTask = nil
        }

        let logEntry = AlarmSyncLogEntry(
            trigger: trigger,
            timestamp: Date(),
            rescheduledCount: rescheduledCount,
            deferredCount: deferredCount,
            changedCount: changedCount,
            missingCount: missingCount,
            forcedCount: forcedCount,
            scheduledCount: callCounts.scheduled,
            cancelledCount: callCounts.cancelled
        )
        AppGroup.alarmSyncLog = AlarmSyncLog.appending(
            logEntry,
            to: AppGroup.alarmSyncLog
        )

        logger.info("Synced \(self.scheduledAlarmCount) alarms (\(diff.keptMap.count) kept, \(diff.scheduleEntries.count) scheduled, \(diff.cancelEntryIDs.count) cancelled, \(diff.rescheduleAlarmIDs.count) rescheduled, \(deferredCount) deferred, trigger: \(trigger.rawValue)), backups: \(newBackupMap.count)")
    }

    /// 延期した作り直しを90秒後に再試行する（#163）。
    /// 分が変わった後のベストエフォート。アプリが停止・終了したら次回起動時に任せる。
    private func scheduleDeferredRetry() {
        deferredRetryTask?.cancel()
        deferredRetryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(90))
            guard !Task.isCancelled else { return }
            self?.syncAlarms(
                AlarmStore.shared.alarms,
                trigger: .deferredRetry
            )
        }
    }

    /// 単一アラームをスケジュール（成功時に Alarm.ID を返す）
    private func scheduleAlarm(for entry: AlarmEntry) async -> Alarm.ID? {
        // 休みのため次回が無い（一回限りを休む等）ときは登録しない（#197）
        guard entry.nextFireDate(from: Date()) != nil else {
            logger.info("No next fire date (skipped); not scheduling: \(entry.label)")
            return nil
        }
        let resolution = await PlaylistRenderService.shared.prepareSound(
            for: entry.playlistRenderInput
        )
        let alarmID = Alarm.ID()
        // AlarmKit の設定は値型のみで不変。SDK の nonisolated API に渡すため
        // 明示的に unsafe を付ける（既存の scheduleAlarm と同じ扱い）。
        nonisolated(unsafe) let config = makeAlarmConfiguration(
            for: entry,
            soundFileName: resolution.fileName,
            displayName: soundDisplayName(for: entry),
            alarmID: alarmID
        )

        do {
            syncCallCounts?.scheduled += 1
            try await manager.schedule(id: alarmID, configuration: config)
            var names = AppGroup.primarySoundNames
            names[entry.id] = resolution.fileName
            AppGroup.primarySoundNames = names
            // 実際に登録した内容の署名を保存する（#163）
            var signatures = AppGroup.primaryAlarmSignatures
            signatures[entry.id] = AlarmScheduleSignature(
                entry: entry,
                soundFileName: resolution.fileName,
                displayName: soundDisplayName(for: entry)
            )
            AppGroup.primaryAlarmSignatures = signatures
            // 1回きりの reconcile で発火予定時刻を使うための計測用メタデータ（#263）
            var fireDates = AppGroup.primaryScheduledFireDates
            if let nextFireDate = entry.nextFireDate(from: Date()) {
                fireDates[entry.id] = nextFireDate
            } else {
                fireDates.removeValue(forKey: entry.id)
            }
            AppGroup.primaryScheduledFireDates = fireDates
            // 新しい発火サイクルなのでスヌーズ回数をリセット（#110）
            var counts = AppGroup.snoozeCounts
            if counts.removeValue(forKey: entry.id) != nil {
                AppGroup.snoozeCounts = counts
            }
            logger.info("Scheduled alarm: \(entry.timeString) - \(entry.label)")
            return alarmID
        } catch {
            logger.error("Failed to schedule alarm \(entry.label): \(error.localizedDescription)")
            return nil
        }
    }

    /// AlarmKit の設定を組み立てる（通常同期と停止後の再登録で共用）。
    private func makeAlarmConfiguration(
        for entry: AlarmEntry,
        soundFileName: String,
        displayName: String,
        alarmID: Alarm.ID,
        fireDate: Date? = nil
    ) -> AlarmManager.AlarmConfiguration<CustomAlarmMetadata> {
        let metadata = CustomAlarmMetadata(entry: entry, soundDisplayName: displayName)

        let hasSnooze = entry.snoozeMinutes > 0

        let alert: AlarmPresentation.Alert
        if hasSnooze {
            if #available(iOS 26.1, *) {
                alert = AlarmPresentation.Alert(
                    title: LocalizedStringResource(stringLiteral: entry.label),
                    secondaryButton: AlarmButton(
                        text: "snooze",
                        textColor: .blue,
                        systemImageName: "clock.fill"
                    ),
                    secondaryButtonBehavior: .countdown
                )
            } else {
                alert = AlarmPresentation.Alert(
                    title: LocalizedStringResource(stringLiteral: entry.label),
                    stopButton: AlarmButton(
                        text: "stop_alarm",
                        textColor: .red,
                        systemImageName: "stop.fill"
                    ),
                    secondaryButton: AlarmButton(
                        text: "snooze",
                        textColor: .blue,
                        systemImageName: "clock.fill"
                    ),
                    secondaryButtonBehavior: .countdown
                )
            }
        } else {
            if #available(iOS 26.1, *) {
                alert = AlarmPresentation.Alert(
                    title: LocalizedStringResource(stringLiteral: entry.label)
                )
            } else {
                alert = AlarmPresentation.Alert(
                    title: LocalizedStringResource(stringLiteral: entry.label),
                    stopButton: AlarmButton(
                        text: "stop_alarm",
                        textColor: .red,
                        systemImageName: "stop.fill"
                    )
                )
            }
        }

        let countdownPresentation: AlarmPresentation.Countdown?
        if hasSnooze {
            countdownPresentation = AlarmPresentation.Countdown(
                title: LocalizedStringResource(stringLiteral: entry.label),
                pauseButton: nil
            )
        } else {
            countdownPresentation = nil
        }

        let attributes = AlarmAttributes<CustomAlarmMetadata>(
            presentation: AlarmPresentation(
                alert: alert,
                countdown: countdownPresentation,
                paused: nil
            ),
            metadata: metadata,
            tintColor: .orange
        )

        let alarmTime = Alarm.Schedule.Relative.Time(
            hour: entry.hour,
            minute: entry.minute
        )

        let schedule: Alarm.Schedule
        if let fireDate {
            // 休みで外した曜日を補う1回（#197）
            schedule = .fixed(fireDate)
        } else if entry.repeatWeekdays.isEmpty {
            schedule = .relative(.init(time: alarmTime, repeats: .never))
        } else {
            let now = Date()
            let effective = AlarmSkipLogic.effectiveWeekdays(for: entry, after: now)
            if effective.isEmpty {
                // 休みが続いて全曜日を外す場合は、次の1回だけ .fixed で登録する（#197）
                if let next = entry.nextFireDate(from: now) {
                    schedule = .fixed(next)
                } else {
                    schedule = .relative(.init(time: alarmTime, repeats: .never))
                }
            } else {
                let weekdays = effective.compactMap { dayInt -> Locale.Weekday? in
                    switch dayInt {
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
                let recurrence = Alarm.Schedule.Relative.Recurrence.weekly(weekdays)
                schedule = .relative(.init(time: alarmTime, repeats: recurrence))
            }
        }

        let countdownDuration: Alarm.CountdownDuration?
        if hasSnooze {
            #if DEBUG
            let useSeconds = UserDefaults.standard.bool(forKey: "SnoozeDebugUseSeconds")
            #else
            let useSeconds = false
            #endif
            countdownDuration = Alarm.CountdownDuration(
                preAlert: nil,
                postAlert: snoozeInterval(minutes: entry.snoozeMinutes, useSeconds: useSeconds)
            )
        } else {
            countdownDuration = nil
        }

        return AlarmManager.AlarmConfiguration<CustomAlarmMetadata>(
            countdownDuration: countdownDuration,
            schedule: schedule,
            attributes: attributes,
            stopIntent: DismissAlarmIntent(alarmID: alarmID.uuidString),
            sound: soundFileName.isEmpty ? .default : .named(soundFileName)
        )
    }

    /// プレイリストのバックアップ用に、存在する最初の曲を返す（#151）。
    func backupSourceFileName(for entry: AlarmEntry) -> String? {
        TestRingSoundLogic.backupSourceFileName(
            playlist: entry.playlistID != nil
                ? PlaylistStore.shared.playlist(id: entry.playlistID)
                : nil,
            fallbackFileName: entry.soundFileName,
            isAvailable: soundFileExists
        )
    }

    private func soundFileExists(_ fileName: String) -> Bool {
        guard !fileName.isEmpty else { return false }
        let base = fileName.replacingOccurrences(of: ".caf", with: "")
        if Bundle.main.url(forResource: base, withExtension: "caf") != nil {
            return true
        }
        let url = AudioConverter.shared.soundsDirectory.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// 再生する音の表示名（プレイリストならプレイリスト名）
    private func soundDisplayName(for entry: AlarmEntry) -> String {
        if entry.playlistID != nil {
            return PlaylistStore.shared.playlist(id: entry.playlistID)?.name
                ?? String(localized: "playlist")
        }
        return SoundStore.shared.displayName(for: entry.soundFileName)
    }

    /// 停止後にシャッフル／1曲ランダムの次回分を作り直す（#151）。
    /// 新しいアラームを登録できてから古い方を消す（登録失敗で鳴らなくならないように）。
    @MainActor
    func reschedulePrimaryAfterStop(entry: AlarmEntry, oldAlarmID: UUID) async {
        // 同期と同じ列に並べる。同期の途中で対応表を書き換えると、
        // 同期の最後の保存で上書きされ、新しいアラームが取り残される。
        let previous = syncTask
        let task = Task {
            await previous?.value
            await performReschedulePrimaryAfterStop(entry: entry, oldAlarmID: oldAlarmID)
        }
        syncTask = task
        await task.value
    }

    private func performReschedulePrimaryAfterStop(entry: AlarmEntry, oldAlarmID: UUID) async {
        guard entry.isEnabled,
              !entry.repeatWeekdays.isEmpty,
              AlarmSoundModeResolver.changesOrderOnStop(for: entry) else {
            return
        }
        let now = Date()
        guard !AlarmSyncSafety.shouldDeferReschedule(for: entry, now: now) else {
            // 発火した分の中では登録し直さない。次の同期で新しい順番を作る（#163）
            var pending = AppGroup.pendingShuffleRefreshEntryIDs
            pending.insert(entry.id)
            AppGroup.pendingShuffleRefreshEntryIDs = pending
            logger.info("Deferred shuffle reschedule during firing minute: \(entry.label)")
            return
        }
        let resolution = await PlaylistRenderService.shared.prepareSound(
            for: entry.playlistRenderInput,
            forceNewOrder: true
        )
        let alarmID = Alarm.ID()
        nonisolated(unsafe) let config = makeAlarmConfiguration(
            for: entry,
            soundFileName: resolution.fileName,
            displayName: soundDisplayName(for: entry),
            alarmID: alarmID
        )
        do {
            try await manager.schedule(id: alarmID, configuration: config)
            try? manager.cancel(id: oldAlarmID)
            alarmIDMap[entry.id] = alarmID
            saveIDMap()
            var names = AppGroup.primarySoundNames
            names[entry.id] = resolution.fileName
            AppGroup.primarySoundNames = names
            // 停止後の作り直しも署名を更新し、次の同期でさらに作り直さない（#163）
            var signatures = AppGroup.primaryAlarmSignatures
            signatures[entry.id] = AlarmScheduleSignature(
                entry: entry,
                soundFileName: resolution.fileName,
                displayName: soundDisplayName(for: entry)
            )
            AppGroup.primaryAlarmSignatures = signatures
            var fireDates = AppGroup.primaryScheduledFireDates
            if let nextFireDate = entry.nextFireDate(from: Date()) {
                fireDates[entry.id] = nextFireDate
            } else {
                fireDates.removeValue(forKey: entry.id)
            }
            AppGroup.primaryScheduledFireDates = fireDates
            logger.info("Rescheduled playlist alarm for next occurrence: \(entry.label)")
        } catch {
            logger.error("Failed to reschedule playlist alarm \(entry.label): \(error.localizedDescription)")
        }
    }

    // MARK: - Skip coverage (#197)

    /// 休みでくり返しから外した曜日の回を `.fixed` で補う。
    ///
    /// 本体のくり返しから外した曜日でも、休みの日以外は鳴るようにする。
    /// すべて対応表に保存し、取り残しの掃除で消されないようにする。
    private func syncSkipCoverage(
        entries: [AlarmEntry],
        signatures: [UUID: AlarmScheduleSignature],
        forceRecreateEntryIDs: Set<UUID>,
        trigger: AlarmSyncTrigger
    ) async {
        let existing = AlarmIDMaps.loadSkipCoverage()
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        let now = Date()

        func cancelAll(_ ids: [UUID: String]) {
            for id in ids.keys {
                syncCallCounts?.cancelled += 1
                try? manager.cancel(id: id)
            }
        }

        func schedule(
            desired: [AlarmSkipLogic.Coverage],
            sound: String,
            entry: AlarmEntry,
            kept: inout [UUID: String],
            covered: inout Set<String>
        ) async {
            for coverage in desired where !covered.contains(coverage.dateKey) {
                let alarmID = Alarm.ID()
                nonisolated(unsafe) let config = makeAlarmConfiguration(
                    for: entry,
                    soundFileName: sound,
                    displayName: soundDisplayName(for: entry),
                    alarmID: alarmID,
                    fireDate: coverage.date
                )
                do {
                    syncCallCounts?.scheduled += 1
                    try await manager.schedule(id: alarmID, configuration: config)
                    kept[alarmID] = coverage.dateKey
                    covered.insert(coverage.dateKey)
                } catch {
                    logger.error(
                        "Failed to schedule skip coverage \(coverage.dateKey): \(error.localizedDescription)"
                    )
                }
            }
        }

        // アプリ全体で近い日付から上限まで。超えた分は次の同期に回す（#197 レビュー）。
        var allDesired: [AlarmSkipLogic.CoverageItem] = []
        for entry in entries where entry.isEnabled && signatures[entry.id] != nil {
            for coverage in AlarmSkipLogic.coverageOccurrences(for: entry, after: now) {
                allDesired.append(AlarmSkipLogic.CoverageItem(
                    entryID: entry.id,
                    coverage: coverage
                ))
            }
        }
        let limited = AlarmSkipLogic.limitedCoverage(allDesired)
        if limited.deferred > 0 {
            logger.warning(
                "Deferred \(limited.deferred) skip coverage alarm(s) to the next sync"
            )
        }
        var desiredByEntry: [UUID: [AlarmSkipLogic.Coverage]] = [:]
        for item in limited.selected {
            desiredByEntry[item.entryID, default: []].append(item.coverage)
        }

        var result: [UUID: [UUID: String]] = [:]
        let entryIDs = Set(existing.keys).union(desiredByEntry.keys)
        for entryID in entryIDs {
            let ids = existing[entryID] ?? [:]
            guard let entry = byID[entryID], entry.isEnabled else {
                cancelAll(ids)
                continue
            }
            // バックグラウンド起動などで音の情報が無いときは、既存の補完を消さない。
            guard let sound = signatures[entryID]?.soundFileName else {
                if !ids.isEmpty { result[entryID] = ids }
                continue
            }
            let desired = desiredByEntry[entryID] ?? []
            let desiredKeys = Set(desired.map(\.dateKey))
            var kept: [UUID: String] = [:]
            for (id, key) in ids {
                if !forceRecreateEntryIDs.contains(entryID), desiredKeys.contains(key) {
                    kept[id] = key
                } else {
                    syncCallCounts?.cancelled += 1
                    try? manager.cancel(id: id)
                }
            }
            var covered = Set(kept.values)
            await schedule(
                desired: desired,
                sound: sound,
                entry: entry,
                kept: &kept,
                covered: &covered
            )
            if !kept.isEmpty { result[entryID] = kept }
        }

        AlarmIDMaps.saveSkipCoverage(result)
        let count = result.values.reduce(0) { $0 + $1.count }
        if count > 0 {
            logger.info("Synced \(count) skip coverage alarm(s) (trigger: \(trigger.rawValue))")
        }
    }

    // MARK: - Unmapped alarms (取り残し)

    /// 試し鳴らしなど、登録処理中でまだ記録に載っていない ID（掃除で消さない）
    @ObservationIgnored
    private var inFlightAlarmIDs: Set<Alarm.ID> = []

    /// アプリが把握しているアラーム ID（掃除で消さないもの）
    private var knownAlarmIDs: Set<Alarm.ID> {
        Set(alarmIDMap.values)
            .union(backupAlarmIDMap.values)
            // 停止 Intent が保存した最新の対応表も含める
            .union(AlarmIDMaps.loadPrimary().values)
            .union(AlarmIDMaps.loadBackup().values)
            // 休みで外した曜日を補う .fixed も消さない（#197）
            .union(AlarmIDMaps.loadSkipCoverage().values.flatMap { $0.keys })
            .union(AppGroup.testAlarmRecords.map(\.id))
            .union(inFlightAlarmIDs)
    }

    /// 対応表に無いのに AlarmKit に残っているアラームを取り消す。
    /// アプリに出ず削除もできないまま毎日鳴るのを止める（App Store レビュー・1.8.0）。
    private func cancelUnmappedAlarms(trigger: AlarmSyncTrigger) {
        guard UnmappedAlarmSweep.shouldSweep(
            trigger: trigger,
            now: Date(),
            lastStopIntentAt: AppGroup.lastStopIntentAt
        ) else { return }
        guard let snapshots = try? manager.alarmSnapshots() else { return }
        let orphanIDs = UnmappedAlarmSweep.orphanIDs(
            snapshots: snapshots,
            knownIDs: knownAlarmIDs
        )
        guard !orphanIDs.isEmpty else { return }
        for id in orphanIDs {
            syncCallCounts?.cancelled += 1
            try? manager.cancel(id: id)
        }
        AnalyticsService.shared.capture(.alarmOrphanCancelled(
            trigger: trigger,
            count: orphanIDs.count
        ))
        logger.warning("Cancelled \(orphanIDs.count) unmapped alarm(s) (trigger: \(trigger.rawValue))")
    }

    #if DEBUG
    /// 同期ログ画面の表示用: AlarmKit の登録数・対応表の数・取り残しの数
    func debugAlarmCounts() -> (registered: Int, mapped: Int, unmapped: Int) {
        let snapshots = (try? manager.alarmSnapshots()) ?? []
        let known = knownAlarmIDs
        let unmapped = snapshots.filter { !known.contains($0.id) }.count
        return (snapshots.count, alarmIDMap.count + backupAlarmIDMap.count, unmapped)
    }
    #endif

    /// 最終アラームを登録（停止のみ・スヌーズなし・次の1回だけ）（#110）
    private func scheduleBackupAlarm(for entry: AlarmEntry) async -> Alarm.ID? {
        guard entry.backupMinutes != nil else { return nil }

        let now = Date()
        let nextDate = BackupAlarmLogic.nextBackupDate(
            for: entry,
            after: now,
            skippingCurrentOccurrence: false
        )
        guard let nextDate else { return nil }

        // 停止で取り消した締め切りを、次回同期で復活させない（#110）
        if let canceledAt = AppGroup.backupCanceledAt[entry.id],
           BackupAlarmLogic.isSuppressed(nextFireDate: nextDate, canceledAt: canceledAt) {
            logger.info("Backup suppressed after stop: \(entry.label)")
            return nil
        }

        let alarmID = Alarm.ID()
        let displayName = soundDisplayName(for: entry)
        // プレイリストの寝過ごし防止は、存在する最初の曲の「大きくした版」で鳴らす（#151）。
        // 生成できなければ予備音にフォールバックする。
        let source = backupSourceFileName(for: entry) ?? ""
        if !source.isEmpty {
            _ = await BackupLoudVariantService.ensureVariant(for: source)
        }
        let soundFileName = BackupLoudVariantService.resolvedSoundFileName(
            forSourceFileName: source
        )
        var soundNames = AppGroup.backupSoundNames
        soundNames[entry.id] = soundFileName
        AppGroup.backupSoundNames = soundNames
        let config = BackupAlarmFactory.configuration(
            for: entry,
            fireDate: nextDate,
            alarmID: alarmID,
            displayName: displayName,
            soundFileName: soundFileName
        )

        do {
            syncCallCounts?.scheduled += 1
            try await manager.schedule(id: alarmID, configuration: config)
            // 発火前の同期で作り直さないよう、登録した内容の署名を保存する（#163）
            var signatures = AppGroup.backupAlarmSignatures
            signatures[entry.id] = BackupAlarmScheduleSignature(
                entry: entry,
                fireDate: nextDate,
                soundFileName: soundFileName
            )
            AppGroup.backupAlarmSignatures = signatures
            logger.info("Scheduled one-shot backup alarm at \(nextDate) for \(entry.label)")
            return alarmID
        } catch {
            logger.error("Failed to schedule backup alarm \(entry.label): \(error.localizedDescription)")
            return nil
        }
    }

    /// 無効/削除されたアラームの最終アラームを取り残さない（起動時の整合性）。
    private func cancelOrphanBackupAlarms(entries: [AlarmEntry]) {
        let byID = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        var orphanIDs: [UUID] = []
        for (entryID, _) in backupAlarmIDMap {
            guard let entry = byID[entryID], entry.isEnabled, entry.backupMinutes != nil else {
                orphanIDs.append(entryID)
                continue
            }
        }
        guard !orphanIDs.isEmpty else { return }
        for entryID in orphanIDs {
            if let backupID = backupAlarmIDMap.removeValue(forKey: entryID) {
                try? manager.cancel(id: backupID)
            }
        }
        var soundNames = AppGroup.backupSoundNames
        for entryID in orphanIDs {
            soundNames.removeValue(forKey: entryID)
        }
        AppGroup.backupSoundNames = soundNames
        saveBackupIDMap()
        logger.info("Cancelled \(orphanIDs.count) orphan backup alarm(s)")
    }

    // MARK: - Test Ring (#109)

    /// 選択中のサウンド（または最終アラーム用の音）で 5 秒後に一度だけ鳴らす。
    /// AlarmStore には保存しない。成功したら ID を AppGroup に記録し、
    /// 停止・60 秒経過・次回起動時でキャンセルする。
    /// 失敗は理由を添えて返し、`test_ring_failed` を記録する（#150）。
    @discardableResult
    func scheduleTestRing(
        soundFileName: String,
        kind: TestRingKind,
        hasBackup: Bool = false,
        now: Date = Date(),
        pressedAt: Date? = nil,
        rendered: Bool = false
    ) async -> TestRingResult {
        refreshTestRingPermission()
        guard canScheduleTestRing else {
            let reason: TestRingFailureReason =
                testRingPermission == .denied ? .denied : .notAuthorized
            logger.warning("Test ring skipped: AlarmKit not authorized (\(reason.rawValue))")
            AnalyticsService.shared.capture(.testRingFailed(reason: reason, kind: kind))
            deleteTestRingSoundIfIdle()
            return .failed(reason)
        }

        #if targetEnvironment(simulator)
        // シミュレータで AlarmKit を鳴らすと SpringBoard が落ちるため登録しない。
        // 鳴動確認は実機で行う（#109）。
        logger.warning("Test ring is disabled on the simulator")
        AnalyticsService.shared.capture(.testRingFailed(reason: .simulator, kind: kind))
        deleteTestRingSoundIfIdle()
        return .failed(.simulator)
        #else
        let plan = TestRingLogic.makePlan(now: now, soundFileName: soundFileName, kind: kind)
        let alarmID = UUID()
        let config = makeTestRingConfiguration(for: plan, alarmID: alarmID)

        // 記録に載るまでの間に取り残しの掃除で消されないようにする
        inFlightAlarmIDs.insert(alarmID)
        defer { inFlightAlarmIDs.remove(alarmID) }
        do {
            try await manager.schedule(id: alarmID, configuration: config)
            var records = AppGroup.testAlarmRecords
            records.append(TestAlarmRecord(
                id: alarmID,
                // 待ち時間は音を作る前、押した瞬間から数える（#310）
                scheduledAt: pressedAt ?? now,
                kind: kind,
                rendered: rendered
            ))
            AppGroup.testAlarmRecords = records
            testRingActiveIDs.insert(alarmID)
            AnalyticsService.shared.capture(.testRingScheduled(kind: kind, hasBackup: hasBackup))
            scheduleTestRingCleanup(for: alarmID)
            logger.info("Scheduled test ring in \(TestRingLogic.delay)s (kind=\(kind.rawValue))")
            return .scheduled(id: alarmID)
        } catch {
            logger.error("Failed to schedule test ring: \(error.localizedDescription)")
            AnalyticsService.shared.capture(.testRingFailed(reason: .scheduleError, kind: kind))
            deleteTestRingSoundIfIdle()
            return .failed(.scheduleError)
        }
        #endif
    }

    /// 試しアラーム用の AlarmKit 設定（一回限り・スヌーズなし・停止のみ）。
    private nonisolated func makeTestRingConfiguration(
        for plan: TestRingLogic.Plan,
        alarmID: UUID
    ) -> AlarmManager.AlarmConfiguration<CustomAlarmMetadata> {
        let title = LocalizedStringResource("test_ring_alarm_title")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(
                    text: "stop_alarm",
                    textColor: .red,
                    systemImageName: "stop.fill"
                )
            )
        }
        let attributes = AlarmAttributes<CustomAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert, countdown: nil, paused: nil),
            metadata: CustomAlarmMetadata(),
            tintColor: .orange
        )
        return AlarmManager.AlarmConfiguration(
            countdownDuration: nil,
            schedule: .fixed(plan.fireDate),
            attributes: attributes,
            stopIntent: DismissAlarmIntent(alarmID: alarmID.uuidString),
            sound: plan.soundFileName.isEmpty ? .default : .named(plan.soundFileName)
        )
    }

    /// 試しアラームを1つだけ止めて記録から消す（#310 の 60 秒待ち）。
    func cancelTestRing(id: UUID) {
        try? manager.cancel(id: id)
        AppGroup.testAlarmRecords = AppGroup.testAlarmRecords.filter { $0.id != id }
        testRingActiveIDs.remove(id)
        testRingAlertedIDs.remove(id)
        reportedTestRingAlertIDs.remove(id)
        deleteTestRingSoundIfIdle()
    }

    /// 60 秒経過した試しアラームをキャンセルして記録から消す。
    func cleanupTestAlarms(now: Date = Date()) {
        let records = AppGroup.testAlarmRecords
        guard !records.isEmpty else { return }

        let result = TestRingLogic.cleanup(records: records, now: now)
        for id in result.expiredIDs {
            try? manager.cancel(id: id)
        }
        if !result.expiredIDs.isEmpty {
            AppGroup.testAlarmRecords = result.remaining
            testRingActiveIDs.subtract(result.expiredIDs)
            testRingAlertedIDs.subtract(result.expiredIDs)
            reportedTestRingAlertIDs.subtract(result.expiredIDs)
            logger.info("Cleaned up \(result.expiredIDs.count) test ring alarm(s)")
        }
        if result.remaining.isEmpty {
            deleteTestRingSoundIfIdle()
        }
    }

    /// 起動時に残っている試しアラームをすべてキャンセルする。
    private func cancelAllTestAlarms() {
        let records = AppGroup.testAlarmRecords
        for record in records {
            try? manager.cancel(id: record.id)
        }
        AppGroup.testAlarmRecords = []
        testRingActiveIDs.removeAll()
        testRingAlertedIDs.removeAll()
        reportedTestRingAlertIDs.removeAll()
        // 記録が無くても、前回クラッシュ等で残った試し鳴らし用ファイルを掃除する。
        PlaylistRenderService.shared.deleteTestRingSound()
        if !records.isEmpty {
            logger.info("Cancelled \(records.count) leftover test ring alarm(s)")
        }
    }

    /// 試し鳴らしが残っていないときだけ、試し鳴らし用ファイルを削除する。
    private func deleteTestRingSoundIfIdle() {
        guard AppGroup.testAlarmRecords.isEmpty else { return }
        PlaylistRenderService.shared.deleteTestRingSound()
    }

    /// 鳴らした試しアラームを 60 秒後に掃除する（放置対策）。
    private func scheduleTestRingCleanup(for alarmID: UUID) {
        testRingCleanupTasks[alarmID]?.cancel()
        testRingCleanupTasks[alarmID] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(TestRingLogic.cleanupAfter + 1))
            guard !Task.isCancelled else { return }
            self?.cleanupTestAlarms()
            self?.testRingCleanupTasks[alarmID] = nil
        }
    }

    // MARK: - Alarm State Observation

    /// アラーム状態の監視を開始（重複呼び出し時は前回をキャンセル）
    func startObservingAlarmStates() {
        observationTask?.cancel()
        observationTask = Task {
            for await alarms in AlarmManager.shared.alarmUpdates {
                guard !Task.isCancelled else { break }
                isAlarmRinging = alarms.contains { $0.state == .alerting }
                updateTestRingObservation(alarms: alarms)
                for alarm in alarms {
                    switch alarm.state {
                    case .alerting:
                        logger.info("Alarm alerting: \(alarm.id)")
                        handleAlarmFired(alarm: alarm)
                    case .countdown:
                        // スヌーズ待機中への遷移を検知（App Group 永続化で二重計上防止）
                        guard let entryID = alarmIDMap.first(where: { $0.value == alarm.id })?.key else { continue }
                        var snoozedIDs = AppGroup.snoozedAlarmEntryIDs
                        guard !snoozedIDs.contains(entryID) else { continue }
                        snoozedIDs.insert(entryID)
                        AppGroup.snoozedAlarmEntryIDs = snoozedIDs
                        var counts = AppGroup.snoozeCounts
                        counts[entryID, default: 0] += 1
                        AppGroup.snoozeCounts = counts
                        logger.info("Alarm snoozed: \(alarm.id)")
                        let entry = AlarmStore.shared.alarms.first { $0.id == entryID }
                AnalyticsService.shared.capture(.alarmSnoozed(
                    from: "observer",
                    context: entry.map { AlarmHistoryLogic.context(for: $0) }
                ))
                    default:
                        // スヌーズ解除の検知: .countdown でなくなったアラームをクリーンアップ
                        guard let entryID = alarmIDMap.first(where: { $0.value == alarm.id })?.key else { continue }
                        var snoozedIDs = AppGroup.snoozedAlarmEntryIDs
                        if snoozedIDs.remove(entryID) != nil {
                            AppGroup.snoozedAlarmEntryIDs = snoozedIDs
                        }
                    }
                }
            }
        }
    }

    /// 試しアラームの「登録中」「鳴っている」を更新する（#310）。
    /// 鳴り始めは時間ではなく `alarmUpdates` の `.alerting` で判定する。
    private func updateTestRingObservation(alarms: [Alarm]) {
        let records = AppGroup.testAlarmRecords
        let testIDs = Set(records.map(\.id))
        testRingActiveIDs = testIDs.intersection(Set(alarms.map(\.id)))

        let alertingIDs = Set(
            alarms.filter { $0.state == .alerting }.map(\.id)
        )
        testRingAlertedIDs = testIDs.intersection(alertingIDs)

        for record in records where alertingIDs.contains(record.id) {
            guard reportedTestRingAlertIDs.insert(record.id).inserted else { continue }
            let waited = max(0, Date().timeIntervalSince(record.scheduledAt))
            AnalyticsService.shared.capture(.testRingAlerted(
                kind: record.kind,
                waitBucket: TestRingLogic.waitBucket(seconds: waited),
                rendered: record.rendered ?? false
            ))
            logger.info("Test ring alerted: \(record.id) kind=\(record.kind.rawValue)")
        }
    }

    /// 一回限りアラーム発火後に isEnabled を false にする
    private func handleAlarmFired(alarm alarmKitAlarm: Alarm) {
        let alarmKitID = alarmKitAlarm.id
        // 定着ユーザー判定用に発火実績を記録（同一日は1回、鳴動中は毎tick呼ばれるが日単位で冪等）
        // マッピング欠落時（オーファン）でも呼び出す
        ReviewRequestManager.shared.recordAlarmFired()

        // 最終アラームの発火（#110）。本体の store には触らない
        if let backupEntryID = backupAlarmIDMap.first(where: { $0.value == alarmKitID })?.key {
            if !backupFiredReportedThisSession.contains(alarmKitID) {
                backupFiredReportedThisSession.insert(alarmKitID)
                AnalyticsService.shared.capture(.backupAlarmFired(
                    snoozesBefore: AppGroup.snoozeCounts[backupEntryID]
                ))
                logger.info("Final alarm fired: \(alarmKitID)")
            }
            return
        }

        guard let entryID = alarmIDMap.first(where: { $0.value == alarmKitID })?.key else {
            return
        }

        let store = AlarmStore.shared
        guard let alarm = store.alarms.first(where: { $0.id == entryID }) else {
            return
        }

        // alarm_fired 計測（同じ発火のスヌーズ後の再停止でも1回・#263）
        let occurrence = AlarmFireOccurrence.date(for: alarmKitAlarm.schedule, now: Date())
        let shouldReport: Bool
        if let occurrence {
            shouldReport = AlarmFireTracker.markIfNeeded(
                alarmUID: AlarmUIDStore.uid(for: entryID),
                occurrence: occurrence
            )
        } else {
            shouldReport = !firedReportedThisSession.contains(alarmKitID)
        }
        if shouldReport {
            firedReportedThisSession.insert(alarmKitID)
            AnalyticsService.shared.capture(.alarmFired(
                wasAppForeground: true,
                hour: alarm.hour,
                isRepeating: !alarm.repeatWeekdays.isEmpty,
                detection: "observer",
                soundMode: AlarmSoundModeResolver.soundMode(for: alarm),
                context: AlarmHistoryLogic.context(for: alarm)
            ))
        }

        if alarm.repeatWeekdays.isEmpty && alarm.isEnabled {
            markPendingShuffleRefresh(for: alarm)
            store.toggleEnabled(alarm, recordEvent: false)
            alarmIDMap.removeValue(forKey: entryID)
            saveIDMap()
            logger.info("One-time alarm fired, auto-disabled: \(alarm.label)")
        }
    }

    // MARK: - ID Map Persistence

    private func saveIDMap() {
        do {
            let data = try JSONEncoder().encode(alarmIDMap)
            AppGroup.userDefaults.set(data, forKey: idMapKey)
        } catch {
            logger.error("Failed to save alarm ID map: \(error.localizedDescription)")
        }
    }

    private func loadIDMap() {
        guard let data = AppGroup.userDefaults.data(forKey: idMapKey) else { return }
        do {
            alarmIDMap = try JSONDecoder().decode([UUID: Alarm.ID].self, from: data)
            logger.info("Loaded alarm ID map with \(self.alarmIDMap.count) entries")
        } catch {
            logger.warning("Failed to decode alarm ID map, starting fresh")
            alarmIDMap = [:]
        }
    }

    private func saveBackupIDMap() {
        do {
            let data = try JSONEncoder().encode(backupAlarmIDMap)
            AppGroup.userDefaults.set(data, forKey: backupIDMapKey)
        } catch {
            logger.error("Failed to save backup alarm ID map: \(error.localizedDescription)")
        }
    }

    private func loadBackupIDMap() {
        guard let data = AppGroup.userDefaults.data(forKey: backupIDMapKey) else { return }
        do {
            backupAlarmIDMap = try JSONDecoder().decode([UUID: Alarm.ID].self, from: data)
            logger.info("Loaded backup alarm ID map with \(self.backupAlarmIDMap.count) entries")
        } catch {
            logger.warning("Failed to decode backup alarm ID map, starting fresh")
            backupAlarmIDMap = [:]
        }
    }
}

// MARK: - SyncDiff

/// 差分同期のための計算結果。`computeSyncDiff` が返す。
struct SyncDiff: Sendable {
    /// そのまま残す entryID → Alarm.ID
    var keptMap: [UUID: Alarm.ID]
    /// 削除/無効化されたためキャンセルが必要な entryID
    var cancelEntryIDs: Set<UUID>
    /// 再スケジュール前にキャンセルすべき旧 Alarm（scheduleEntries のうち oldMap に存在したもの）
    var rescheduleAlarmIDs: [UUID: Alarm.ID]
    /// 新規または変更があったためスケジュールが必要な AlarmEntry
    var scheduleEntries: [AlarmEntry]
    /// 署名が未保存だったため、そのまま残して保存する署名（#163）
    var signatureUpdates: [UUID: AlarmScheduleSignature]
    /// 作り直した理由（entryID → reason・#163）
    var rescheduleReasons: [UUID: AlarmSyncRescheduleReason]
    /// 発火した分の中なので次の同期まで延期した entryID（#163）
    var deferredEntryIDs: Set<UUID>
}

/// 差分同期のための alarmIDMap 遷移を計算する純粋関数。
/// 副作用がなく、単体テスト可能。
///
/// `.scheduled` のアラームは署名が同じなら作り直さない（#163）。
/// 署名が未保存（アップデート直後）なら、そのまま残して現在の署名を保存する。
/// 発火した分（今の分・直前の分）の繰り返しアラームは、作り直しが必要でも延期する。
func computeSyncDiff(
    oldMap: [UUID: Alarm.ID],
    entries: [AlarmEntry],
    activeStates: [Alarm.ID: Alarm.State],
    forceRescheduleEntryIDs: Set<UUID> = [],
    signatures: [UUID: AlarmScheduleSignature] = [:],
    desiredSignatures: [UUID: AlarmScheduleSignature] = [:],
    editedEntryIDs: Set<UUID> = [],
    now: Date = Date(),
    calendar: Calendar = .current
) -> SyncDiff {
    let enabledEntryIDs = Set(entries.filter(\.isEnabled).map(\.id))
    var keptMap: [UUID: Alarm.ID] = [:]
    var cancelEntryIDs = Set<UUID>()
    var rescheduleAlarmIDs: [UUID: Alarm.ID] = [:]
    var scheduleEntries: [AlarmEntry] = []
    var signatureUpdates: [UUID: AlarmScheduleSignature] = [:]
    var rescheduleReasons: [UUID: AlarmSyncRescheduleReason] = [:]
    var deferredEntryIDs = Set<UUID>()

    for entryID in oldMap.keys where !enabledEntryIDs.contains(entryID) {
        cancelEntryIDs.insert(entryID)
    }

    func schedule(_ entry: AlarmEntry, reason: AlarmSyncRescheduleReason) {
        if let oldAlarmID = oldMap[entry.id] {
            rescheduleAlarmIDs[entry.id] = oldAlarmID
        }
        scheduleEntries.append(entry)
        rescheduleReasons[entry.id] = reason
    }

    for entry in entries where entry.isEnabled {
        let oldAlarmID = oldMap[entry.id]
        let state = oldAlarmID.flatMap { activeStates[$0] }
        let isProtected = state == .countdown || state == .alerting || state == .paused

        if let alarmID = oldAlarmID, isProtected {
            // 鳴動中・スヌーズ中は今回の音を優先し、次回の同期で反映する。
            keptMap[entry.id] = alarmID
            continue
        }

        let isForced = forceRescheduleEntryIDs.contains(entry.id)
        let reason: AlarmSyncRescheduleReason
        var needsReschedule = false

        if let alarmID = oldAlarmID, !isForced,
           state == .scheduled,
           let desired = desiredSignatures[entry.id] {
            if let saved = signatures[entry.id] {
                if saved == desired {
                    keptMap[entry.id] = alarmID
                    continue
                }
                reason = .changed
                needsReschedule = true
            } else {
                // 署名が未保存（アップデート直後）は全件を作り直さず、
                // そのまま残して現在の署名を保存する。
                keptMap[entry.id] = alarmID
                signatureUpdates[entry.id] = desired
                continue
            }
        } else if isForced {
            reason = .forced
            needsReschedule = true
        } else if oldAlarmID == nil {
            reason = .missing
            needsReschedule = true
        } else if state == .scheduled, desiredSignatures[entry.id] == nil {
            // 署名を作れない異常時は、既存の登録を維持する。
            keptMap[entry.id] = oldAlarmID!
            continue
        } else {
            // AlarmKit に登録があるが状態が読めない（マップが古い）とき。
            reason = .missing
            needsReschedule = true
        }

        guard needsReschedule else { continue }

        // 延期するのは「AlarmKit に .scheduled で残っていて、署名変更/強制で
        // 作り直したい」場合だけ。AlarmKit に無い（.missing）なら、
        // 次回鳴らなくなる方が困るので延期せずすぐ登録する（#163 レビュー）。
        if state == .scheduled,
           reason == .changed || reason == .forced,
           oldAlarmID != nil,
           AlarmSyncSafety.shouldDeferReschedule(
               for: entry,
               editedEntryIDs: editedEntryIDs,
               now: now,
               calendar: calendar
           ) {
            keptMap[entry.id] = oldAlarmID!
            deferredEntryIDs.insert(entry.id)
            continue
        }

        schedule(entry, reason: reason)
    }

    return SyncDiff(
        keptMap: keptMap,
        cancelEntryIDs: cancelEntryIDs,
        rescheduleAlarmIDs: rescheduleAlarmIDs,
        scheduleEntries: scheduleEntries,
        signatureUpdates: signatureUpdates,
        rescheduleReasons: rescheduleReasons,
        deferredEntryIDs: deferredEntryIDs
    )
}
