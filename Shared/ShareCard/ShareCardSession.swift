import Foundation
import SwiftUI

/// 共有カード1枚の状態（#393）。
///
/// 拡張では実際に音を書き出し、AlarmKit に主アラームを1本登録し、
/// 受け取り箱に1件積む。プレビュー（UIテスト）では記録を書かず、
/// 同じ見た目と動きだけを確かめる。
@MainActor
@Observable
final class ShareCardSession {
    enum Phase: Equatable {
        case loading
        case ready
        case saving
        case created
        case needsApp
        case failed
    }

    enum CreateResult: Equatable {
        case created(String)
        case needsApp
        case failed
    }

    let sourceURL: URL
    let displayName: String
    let kind: ShareCardMediaKind
    let stagingMetadataURL: URL?
    let stagingMediaURL: URL?
    let isPreview: Bool

    private(set) var phase: Phase = .loading
    private(set) var media: ShareCardMediaInfo?
    private(set) var range: ClosedRange<Double> = 0...ShareCardRangeLogic.defaultWindow
    private(set) var initialRange: ClosedRange<Double> = 0...ShareCardRangeLogic.defaultWindow
    private(set) var rangeMoved = false
    private(set) var detailsOpened = false
    private(set) var thumbnailFileName: String?
    private(set) var errorMessage: String?
    private(set) var completionText: String?
    private(set) var authorization: ShareCardAlarmAuthorization = .unknown

    var detailsOpen = false
    var weekdays: Set<Int> = []
    var snoozeEnabled: Bool
    var label: String
    var backupMinutes: Int?
    var wakeTime: Date
    private let defaultSnoozeMinutes: Int

    let player = ShareCardPlayer()
    let startedAt = Date()
    let soundID = UUID()
    private var didReportShown = false
    private var didPersistSound = false

    typealias ScheduleAction = (AlarmEntry, String, String) async -> ShareCardScheduleOutcome
    private let scheduleAction: ScheduleAction
    private let authorizationOverride: ShareCardAlarmAuthorization?

    init(
        sourceURL: URL,
        displayName: String,
        kind: ShareCardMediaKind,
        stagingMetadataURL: URL? = nil,
        stagingMediaURL: URL? = nil,
        isPreview: Bool = false,
        authorizationOverride: ShareCardAlarmAuthorization? = nil,
        scheduleAction: @escaping ScheduleAction = { entry, soundFileName, displayName in
            await ShareCardAlarmScheduler.schedule(
                entry: entry,
                soundFileName: soundFileName,
                displayName: displayName
            )
        }
    ) {
        self.sourceURL = sourceURL
        self.displayName = displayName
        self.kind = kind
        self.stagingMetadataURL = stagingMetadataURL
        self.stagingMediaURL = stagingMediaURL
        self.isPreview = isPreview
        self.authorizationOverride = authorizationOverride
        self.scheduleAction = scheduleAction

        let recent = ShareCardRecentAlarm.newest(in: AppGroup.savedAlarmEntries)
        let initial = ShareCardTimeLogic.initialHourAndMinute(
            entries: AppGroup.savedAlarmEntries
        )
        let calendar = Calendar.current
        self.wakeTime = calendar.date(
            bySettingHour: initial.hour,
            minute: initial.minute,
            second: 0,
            of: Date()
        ) ?? Date()
        self.label = recent?.label ?? ShareCardRecentAlarm.defaultLabel()
        let recentSnooze = recent?.snoozeMinutes ?? 9
        self.defaultSnoozeMinutes = recentSnooze > 0 ? recentSnooze : 9
        self.snoozeEnabled = recentSnooze > 0
        self.backupMinutes = recent?.backupMinutes
    }

    var formattedName: String {
        SoundNameFormatter.sanitizedFileName(displayName)
    }

    var hour: Int { Calendar.current.component(.hour, from: wakeTime) }
    var minute: Int { Calendar.current.component(.minute, from: wakeTime) }
    var snoozeMinutes: Int { snoozeEnabled ? defaultSnoozeMinutes : 0 }

    var rangeText: String {
        "\(Self.timeText(range.lowerBound))〜\(Self.timeText(range.upperBound))"
    }

    var timeText: String {
        AlarmTimeFormat.display(hour: hour, minute: minute)
    }

    var dayText: String? {
        guard let fire = ShareCardTimeLogic.nextFireDate(
            hour: hour,
            minute: minute,
            repeatWeekdays: Array(weekdays)
        ) else { return nil }
        return ShareCardTimeLogic.dateAndRemainingText(
            fireDate: fire,
            repeatSummary: weekdays.isEmpty ? nil : repeatSummary
        )
    }

    var repeatSummary: String {
        weekdays.isEmpty
            ? ""
            : AlarmRepeatSummary.text(for: Array(weekdays).sorted())
    }

    var completion: String {
        ShareCardTimeLogic.completionText(
            hour: hour,
            minute: minute,
            repeatWeekdays: Array(weekdays)
        )
    }

    var canCreate: Bool {
        phase == .ready && media != nil
    }

    func load() async {
        guard phase == .loading else { return }
        authorization = authorizationOverride ?? ShareCardAlarmScheduler.authorization()
        do {
            let info = try await ShareCardMediaLoader.load(url: sourceURL, kind: kind)
            media = info
            let initial = ShareCardRangeLogic.initialWindow(
                samples: info.samples,
                duration: info.duration,
                endCardStart: info.endCardStart
            )
            range = initial
            initialRange = initial
            thumbnailFileName = await ShareCardMediaLoader.makeThumbnail(
                info: info,
                kind: kind,
                range: initial
            )
            phase = .ready
            if !isPreview, !didReportShown {
                didReportShown = true
                ShareCardAnalytics.enqueue(ShareCardAnalytics.shownEvent(
                    media: kind.rawValue,
                    durationBucket: ShareCardTimeLogic.mediaDurationBucket(info.duration),
                    authorization: authorization
                ))
            }
        } catch {
            phase = .failed
            errorMessage = String(localized: "share_card_load_failed")
        }
    }

    func retryLoad() async {
        phase = .loading
        await load()
    }

    func setRange(_ newRange: ClosedRange<Double>) {
        range = newRange
        if abs(newRange.lowerBound - initialRange.lowerBound) > 0.05
            || abs(newRange.upperBound - initialRange.upperBound) > 0.05 {
            rangeMoved = true
        }
    }

    func setDetailsOpen(_ open: Bool) {
        detailsOpen = open
        if open { detailsOpened = true }
    }

    func togglePlay() {
        guard let media else { return }
        player.toggle(url: media.audioURL, range: range)
    }

    func create() async -> CreateResult {
        guard phase == .ready || phase == .failed else { return .failed }
        phase = .saving
        errorMessage = nil

        if isPreview {
            try? await Task.sleep(for: .milliseconds(350))
            completionText = completion
            phase = .created
            return .created(completion)
        }

        do {
            let (sound, draft) = try await prepareSoundAndDraft()
            let text = completion

            let entryID = UUID()
            let entry = draft.entry(entryID: entryID, soundFileName: sound.fileName)
            // 拡張の authorizationState は本体とずれることがある（#410）。
            // 状態で止めず、登録を1回試す。失敗したら本体へ渡す。
            let outcome = await scheduleAction(
                entry,
                sound.fileName,
                sound.name
            )
            guard let alarmID = outcome.alarmID else {
                return writePendingAndReturn(
                    sound: sound,
                    draft: draft,
                    text: text,
                    scheduleError: outcome.errorCode
                )
            }

            let item = ShareCardInboxItem(
                id: UUID(),
                createdAt: Date(),
                entryID: entryID,
                alarmKitID: alarmID,
                sound: sound,
                alarm: draft
            )
            AppGroup.appendShareCardInbox(item)
            ShareCardAnalytics.enqueue(ShareCardAnalytics.alarmCreatedEvent(
                secondsFromOpen: elapsedSeconds,
                rangeMoved: rangeMoved,
                rangeLengthBucket: ShareCardRangeLogic.lengthBucket(
                    ShareCardRangeLogic.rangeLength(range)
                ),
                detailsOpened: detailsOpened,
                repeatKind: ShareCardTimeLogic.repeatKind(
                    weekdays: Array(weekdays)
                )
            ))
            completionText = text
            phase = .created
            cleanUpStaging()
            return .created(text)
        } catch {
            phase = .failed
            errorMessage = String(localized: "share_card_save_failed")
            return .failed
        }
    }

    /// アプリの追加画面へ渡す。アラームは登録しない（#393 追加決定）。
    func handOffToApp() async -> Bool {
        guard phase == .ready || phase == .failed else { return false }
        phase = .saving
        errorMessage = nil
        if isPreview {
            phase = .needsApp
            return true
        }
        do {
            let (sound, draft) = try await prepareSoundAndDraft()
            ShareCardAnalytics.enqueue(ShareCardAnalytics.dismissedEvent(
                secondsFromOpen: elapsedSeconds,
                via: "open_app"
            ))
            AppGroup.pendingShareAlarm = PendingShareAlarm(
                id: UUID(),
                createdAt: Date(),
                sound: sound,
                alarm: draft
            )
            completionText = completion
            phase = .needsApp
            cleanUpStaging()
            return true
        } catch {
            phase = .failed
            errorMessage = String(localized: "share_card_save_failed")
            return false
        }
    }

    /// 選んだ範囲を CAF にして、音とアラームの設定を作る。
    private func prepareSoundAndDraft() async throws -> (ShareCardSound, ShareCardAlarmDraft) {
        guard let media else { throw ShareCardPrepareError.noMedia }
        let result = try await AudioConverter.shared.convertToCAF(
            from: media.audioURL,
            outputName: UUID().uuidString,
            startTime: range.lowerBound,
            endTime: range.upperBound,
            destinationDirectory: AppGroup.soundsDirectory
        )
        let fileName = result.fileName
        let thumbnail: String?
        if !rangeMoved, let thumbnailFileName {
            thumbnail = thumbnailFileName
        } else {
            thumbnail = await ShareCardMediaLoader.makeThumbnail(
                info: media,
                kind: kind,
                range: range
            )
            if let old = thumbnailFileName, old != thumbnail {
                SoundThumbnailStore.shared.delete(fileName: old)
            }
            thumbnailFileName = thumbnail
        }

        let sound = ShareCardPayload.sound(
            id: soundID,
            name: formattedName,
            fileName: fileName,
            thumbnailFileName: thumbnail,
            durationSeconds: ShareCardRangeLogic.rangeLength(range),
            lufsAtImport: result.lufsBefore,
            gainDbAtImport: result.gainDb,
            importKind: kind.rawValue
        )
        didPersistSound = true
        let draft = ShareCardAlarmDraft(
            hour: hour,
            minute: minute,
            repeatWeekdays: Array(weekdays).sorted(),
            snoozeMinutes: snoozeMinutes,
            label: label,
            backupMinutes: backupMinutes
        )
        return (sound, draft)
    }

    func dismiss(via: String) {
        if !isPreview {
            ShareCardAnalytics.enqueue(ShareCardAnalytics.dismissedEvent(
                secondsFromOpen: elapsedSeconds,
                via: via
            ))
        }
        player.stop()
        // 「あとで」・下スワイプでは音の記録を作らないので、見出し用の画像も残さない。
        // 許可が無くて本体へ渡した音は残す。
        if !didPersistSound, let thumbnailFileName {
            SoundThumbnailStore.shared.delete(fileName: thumbnailFileName)
            self.thumbnailFileName = nil
        }
    }

    func cleanUp() {
        player.stop()
        if let temporary = media?.temporaryAudioURL {
            try? FileManager.default.removeItem(at: temporary)
        }
    }

    var elapsedSeconds: Int {
        max(0, Int(Date().timeIntervalSince(startedAt)))
    }

    private func writePendingAndReturn(
        sound: ShareCardSound,
        draft: ShareCardAlarmDraft,
        text: String,
        scheduleError: String?
    ) -> CreateResult {
        if !isPreview {
            ShareCardAnalytics.enqueue(ShareCardAnalytics.dismissedEvent(
                secondsFromOpen: elapsedSeconds,
                via: "permission",
                scheduleError: scheduleError
            ))
        }
        AppGroup.pendingShareAlarm = PendingShareAlarm(
            id: UUID(),
            createdAt: Date(),
            sound: sound,
            alarm: draft
        )
        completionText = text
        phase = .needsApp
        cleanUpStaging()
        return .needsApp
    }

    private func cleanUpStaging() {
        if let stagingMetadataURL {
            try? FileManager.default.removeItem(at: stagingMetadataURL)
        }
        if let stagingMediaURL {
            try? FileManager.default.removeItem(at: stagingMediaURL)
        }
    }

    private static func timeText(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private enum ShareCardPrepareError: Error {
    case noMedia
}
