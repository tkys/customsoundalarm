import Testing
import Foundation
import AlarmKit
@testable import CustomSoundAlarm

/// 共有カードの受け取り箱を本体へ取り込む（#393）。
@MainActor
@Suite(.serialized)
struct ShareCardInboxIngestorTests {

    @Test
    func ingestAddsTheSoundAndAlarmAndKeepsTheRegisteredAlarmID() throws {
        let soundID = UUID()
        let entryID = UUID()
        let alarmKitID = UUID()
        let fileName = "__share_card_\(UUID().uuidString).caf"
        let source = try #require(
            Bundle.main.url(forResource: "PresetMarimba", withExtension: "caf")
        )
        let destination = AppGroup.soundsDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: destination)
        defer {
            if let sound = SoundStore.shared.sounds.first(where: { $0.id == soundID }) {
                SoundStore.shared.remove(sound)
            }
            if let alarm = AlarmStore.shared.alarms.first(where: { $0.id == entryID }) {
                AlarmStore.shared.remove(alarm)
            }
            try? FileManager.default.removeItem(at: destination)
            var map = AlarmIDMaps.loadPrimary()
            map.removeValue(forKey: entryID)
            AlarmIDMaps.savePrimary(map)
            var names = AppGroup.primarySoundNames
            names.removeValue(forKey: entryID)
            AppGroup.primarySoundNames = names
            var signatures = AppGroup.primaryAlarmSignatures
            signatures.removeValue(forKey: entryID)
            AppGroup.primaryAlarmSignatures = signatures
            var fireDates = AppGroup.primaryScheduledFireDates
            fireDates.removeValue(forKey: entryID)
            AppGroup.primaryScheduledFireDates = fireDates
            var reschedule = AppGroup.pendingShareCardRescheduleEntryIDs
            reschedule.remove(entryID)
            AppGroup.pendingShareCardRescheduleEntryIDs = reschedule
            AppGroup.shareCardInbox = []
            _ = AlarmEventBuffer.dequeueAll()
        }

        AppGroup.shareCardInbox = []
        let sound = ShareCardPayload.sound(
            id: soundID,
            name: "Share card test",
            fileName: fileName,
            thumbnailFileName: nil,
            durationSeconds: 10,
            lufsAtImport: -14,
            gainDbAtImport: 2,
            importKind: "audio"
        )
        let draft = ShareCardAlarmDraft(
            hour: 7,
            minute: 30,
            repeatWeekdays: [2, 4],
            snoozeMinutes: 9,
            label: "Morning",
            backupMinutes: 15
        )
        AppGroup.appendShareCardInbox(ShareCardInboxItem(
            id: UUID(),
            createdAt: Date(timeIntervalSinceNow: -120),
            entryID: entryID,
            alarmKitID: alarmKitID,
            sound: sound,
            alarm: draft
        ))

        #expect(ShareCardInboxIngestor.ingest() == 1)
        #expect(AppGroup.shareCardInbox.isEmpty)

        let savedSound = try #require(SoundStore.shared.sounds.first { $0.id == soundID })
        #expect(savedSound.fileName == fileName)
        let savedAlarm = try #require(AlarmStore.shared.alarms.first { $0.id == entryID })
        #expect(savedAlarm.timeString == "07:30")
        #expect(savedAlarm.repeatWeekdays == [2, 4])
        #expect(savedAlarm.snoozeMinutes == 9)
        #expect(savedAlarm.backupMinutes == 15)
        #expect(savedAlarm.label == "Morning")
        #expect(AlarmIDMaps.loadPrimary()[entryID] == alarmKitID)
        #expect(AppGroup.primarySoundNames[entryID] == fileName)
        #expect(AppGroup.primaryAlarmSignatures[entryID] != nil)
        #expect(AppGroup.primaryScheduledFireDates[entryID] != nil)
        // ID が見つからない繰り返しは、次の同期で停止 Intent つきに作り直す。
        #expect(AppGroup.pendingShareCardRescheduleEntryIDs.contains(entryID))

        // 二度目は何もしない（ID も作り直さない）。
        #expect(ShareCardInboxIngestor.ingest() == 0)
        #expect(AlarmIDMaps.loadPrimary()[entryID] == alarmKitID)
    }

    @Test
    func alarmCreatedIsReportedOncePerInboxItem() throws {
        let soundID = UUID()
        let entryID = UUID()
        let fileName = "__share_card_once_\(UUID().uuidString).caf"
        let source = try #require(
            Bundle.main.url(forResource: "PresetMarimba", withExtension: "caf")
        )
        let destination = AppGroup.soundsDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: destination)
        defer {
            if let sound = SoundStore.shared.sounds.first(where: { $0.id == soundID }) {
                SoundStore.shared.remove(sound)
            }
            if let alarm = AlarmStore.shared.alarms.first(where: { $0.id == entryID }) {
                AlarmStore.shared.remove(alarm)
            }
            try? FileManager.default.removeItem(at: destination)
            var map = AlarmIDMaps.loadPrimary()
            map.removeValue(forKey: entryID)
            AlarmIDMaps.savePrimary(map)
            var names = AppGroup.primarySoundNames
            names.removeValue(forKey: entryID)
            AppGroup.primarySoundNames = names
            var signatures = AppGroup.primaryAlarmSignatures
            signatures.removeValue(forKey: entryID)
            AppGroup.primaryAlarmSignatures = signatures
            var fireDates = AppGroup.primaryScheduledFireDates
            fireDates.removeValue(forKey: entryID)
            AppGroup.primaryScheduledFireDates = fireDates
            var pending = AppGroup.pendingShareCardRescheduleEntryIDs
            pending.remove(entryID)
            AppGroup.pendingShareCardRescheduleEntryIDs = pending
            AppGroup.shareCardInbox = []
        }

        AppGroup.shareCardInbox = []
        AppGroup.appendShareCardInbox(ShareCardInboxItem(
            id: UUID(),
            createdAt: Date(),
            entryID: entryID,
            alarmKitID: UUID(),
            sound: ShareCardPayload.sound(
                id: soundID,
                name: "Report once",
                fileName: fileName,
                thumbnailFileName: nil,
                durationSeconds: 12,
                lufsAtImport: nil,
                gainDbAtImport: nil,
                importKind: "audio"
            ),
            alarm: ShareCardAlarmDraft(
                hour: 7,
                minute: 0,
                repeatWeekdays: [2, 4],
                snoozeMinutes: 9,
                label: "Once",
                backupMinutes: nil
            )
        ))

        var events: [AnalyticsEvent] = []
        let capture: (AnalyticsEvent, Date?) -> Void = { event, _ in
            events.append(event)
        }
        #expect(ShareCardInboxIngestor.ingest(capture: capture) == 1)
        #expect(ShareCardInboxIngestor.ingest(capture: capture) == 0)

        let created = events.filter {
            $0.name == "alarm_created"
                && ($0.properties["source"] as? String) == "share_card"
        }
        #expect(created.count == 1)
    }

    @Test
    func anAlreadyFiredOneTimeAlarmIsAddedOff() throws {
        let soundID = UUID()
        let entryID = UUID()
        let fileName = "__share_card_fired_\(UUID().uuidString).caf"
        let source = try #require(
            Bundle.main.url(forResource: "PresetMarimba", withExtension: "caf")
        )
        let destination = AppGroup.soundsDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: destination)
        defer {
            if let sound = SoundStore.shared.sounds.first(where: { $0.id == soundID }) {
                SoundStore.shared.remove(sound)
            }
            if let alarm = AlarmStore.shared.alarms.first(where: { $0.id == entryID }) {
                AlarmStore.shared.remove(alarm)
            }
            try? FileManager.default.removeItem(at: destination)
            var map = AlarmIDMaps.loadPrimary()
            map.removeValue(forKey: entryID)
            AlarmIDMaps.savePrimary(map)
            var fireDates = AppGroup.primaryScheduledFireDates
            fireDates.removeValue(forKey: entryID)
            AppGroup.primaryScheduledFireDates = fireDates
            var pending = AppGroup.pendingShareCardRescheduleEntryIDs
            pending.remove(entryID)
            AppGroup.pendingShareCardRescheduleEntryIDs = pending
            AppGroup.shareCardInbox = []
            _ = AlarmEventBuffer.dequeueAll()
        }

        AppGroup.shareCardInbox = []
        AppGroup.appendShareCardInbox(ShareCardInboxItem(
            id: UUID(),
            createdAt: Date(timeIntervalSinceNow: -3600),
            entryID: entryID,
            alarmKitID: UUID(),
            sound: ShareCardPayload.sound(
                id: soundID,
                name: "Fired card",
                fileName: fileName,
                thumbnailFileName: nil,
                durationSeconds: 12,
                lufsAtImport: nil,
                gainDbAtImport: nil,
                importKind: "audio"
            ),
            alarm: ShareCardAlarmDraft(
                hour: 7,
                minute: 0,
                repeatWeekdays: [],
                snoozeMinutes: 9,
                label: "Fired",
                backupMinutes: 15
            )
        ))

        #expect(ShareCardInboxIngestor.ingest() == 1)
        let saved = try #require(AlarmStore.shared.alarms.first { $0.id == entryID })
        #expect(saved.isEnabled == false)
        #expect(AlarmIDMaps.loadPrimary()[entryID] == nil)
        #expect(!AppGroup.pendingShareCardRescheduleEntryIDs.contains(entryID))
        #expect(AppGroup.primaryScheduledFireDates[entryID] != nil)
    }

    @Test
    func ingestDecisionCoversTheStateAndOneTimeCases() {
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [],
                state: .scheduled,
                didReadState: true
            ) == .addAfterCancelingOld
        )
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [2, 4],
                state: .scheduled,
                didReadState: true
            ) == .addAfterCancelingOld
        )
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [],
                state: nil,
                didReadState: true
            ) == .addDisabled
        )
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [2, 4],
                state: nil,
                didReadState: true
            ) == .addAndReschedule
        )
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [],
                state: .alerting,
                didReadState: true
            ) == .addActive
        )
        #expect(
            ShareCardInboxIngestor.decision(
                repeatWeekdays: [],
                state: nil,
                didReadState: false
            ) == .addActive
        )
    }

    @Test
    func pendingPermissionFallsThroughToTheAddScreen() throws {
        let soundID = UUID()
        let fileName = "__share_card_pending_\(UUID().uuidString).caf"
        let source = try #require(
            Bundle.main.url(forResource: "PresetBell", withExtension: "caf")
        )
        let destination = AppGroup.soundsDirectory.appendingPathComponent(fileName)
        try FileManager.default.copyItem(at: source, to: destination)
        defer {
            if let sound = SoundStore.shared.sounds.first(where: { $0.id == soundID }) {
                SoundStore.shared.remove(sound)
            }
            try? FileManager.default.removeItem(at: destination)
            AppGroup.pendingShareAlarm = nil
            ShareImportLanding.shared.addAlarmSound = nil
            ShareImportLanding.shared.shareCardDraft = nil
        }

        AppGroup.pendingShareAlarm = PendingShareAlarm(
            id: UUID(),
            createdAt: Date(),
            sound: ShareCardPayload.sound(
                id: soundID,
                name: "Pending card",
                fileName: fileName,
                thumbnailFileName: nil,
                durationSeconds: 12,
                lufsAtImport: nil,
                gainDbAtImport: nil,
                importKind: "audio"
            ),
            alarm: ShareCardAlarmDraft(
                hour: 6,
                minute: 45,
                repeatWeekdays: [2],
                snoozeMinutes: 0,
                label: "Pending",
                backupMinutes: nil
            )
        )

        #expect(ShareCardPendingIngestor.presentIfNeeded())
        #expect(AppGroup.pendingShareAlarm == nil)
        #expect(SoundStore.shared.sounds.contains { $0.id == soundID })
        #expect(ShareImportLanding.shared.addAlarmSound?.id == soundID)
        #expect(ShareImportLanding.shared.shareCardDraft?.hour == 6)
        #expect(ShareImportLanding.shared.shareCardDraft?.minute == 45)
        #expect(ShareImportLanding.shared.shareCardDraft?.repeatWeekdays == [2])
    }
}
