import Testing
import Foundation
@testable import CustomSoundAlarm

struct StackOfferLogicTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 60 * 60)!
        return calendar
    }

    private func date(_ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: 28,
            hour: hour,
            minute: minute
        ))!
    }

    private func alarm(
        _ hour: Int,
        _ minute: Int,
        id: UUID = UUID(),
        isEnabled: Bool = true,
        label: String = "Alarm",
        repeatWeekdays: [Int] = [],
        soundFileName: String = "sound.caf",
        snoozeMinutes: Int = 9,
        backupMinutes: Int? = nil,
        playlistID: UUID? = nil,
        fadeIn: PlaylistFadeIn = .off,
        skipsHolidays: Bool = false,
        holidayRingOverrides: [String] = [],
        skipDates: [String] = [],
        skipDisabledDate: String? = nil
    ) -> AlarmEntry {
        AlarmEntry(
            id: id,
            hour: hour,
            minute: minute,
            isEnabled: isEnabled,
            label: label,
            repeatWeekdays: repeatWeekdays,
            soundFileName: soundFileName,
            snoozeMinutes: snoozeMinutes,
            backupMinutes: backupMinutes,
            playlistID: playlistID,
            fadeIn: fadeIn,
            skipDates: skipDates,
            skipsHolidays: skipsHolidays,
            holidayRingOverrides: holidayRingOverrides,
            skipDisabledDate: skipDisabledDate
        )
    }

    @Test
    func doesNotOfferForEdit() {
        let saved = alarm(6, 5)
        let existing = alarm(6, 0)
        let offer = StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: false,
            registeredAlarmCount: 0
        )
        #expect(offer == nil)
    }

    @Test
    func doesNotOfferWithinFifteenMinutes() {
        let saved = alarm(5, 30)
        let existing = alarm(5, 25)
        let offer = StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(5, 20),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        )
        #expect(offer == nil)
    }

    @Test
    func offersExactlyFifteenMinutesAway() {
        let saved = alarm(6, 0)
        let existing = alarm(5, 55)
        let offer = StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(5, 45),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        )
        #expect(offer?.intervalMinutes == 5)
    }

    @Test
    func offersForFiveMinuteGapOnTheNewAlarmSide() throws {
        let saved = alarm(6, 5)
        let existing = alarm(6, 0)
        let offer = try #require(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ))

        #expect(offer.intervalMinutes == 5)
        #expect(offer.count == 2)
        #expect(offer.direction == .later)
        #expect(offer.addedTimes == [
            StackOfferTime(hour: 6, minute: 10),
            StackOfferTime(hour: 6, minute: 15)
        ])
    }

    @Test
    func offersForOneAndFifteenMinuteGaps() {
        let savedOne = alarm(6, 5)
        let existingOne = alarm(6, 4)
        #expect(StackOfferLogic.offer(
            for: savedOne,
            alarms: [existingOne, savedOne],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        )?.intervalMinutes == 1)

        let savedFifteen = alarm(6, 5)
        let existingFifteen = alarm(5, 50)
        #expect(StackOfferLogic.offer(
            for: savedFifteen,
            alarms: [existingFifteen, savedFifteen],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        )?.intervalMinutes == 15)
    }

    @Test
    func doesNotOfferForZeroOrSixteenMinutes() {
        let zeroSaved = alarm(6, 5)
        let zeroExisting = alarm(6, 5)
        #expect(StackOfferLogic.offer(
            for: zeroSaved,
            alarms: [zeroExisting, zeroSaved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ) == nil)

        let sixteenSaved = alarm(6, 5)
        let sixteenExisting = alarm(5, 49)
        #expect(StackOfferLogic.offer(
            for: sixteenSaved,
            alarms: [sixteenExisting, sixteenSaved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ) == nil)
    }

    @Test
    func whenExistingIsLater_addsOnTheEarlierSide() throws {
        let saved = alarm(6, 5)
        let existing = alarm(6, 10)
        let offer = try #require(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ))

        #expect(offer.direction == .earlier)
        #expect(offer.addedTimes == [
            StackOfferTime(hour: 6, minute: 0),
            StackOfferTime(hour: 5, minute: 55)
        ])
    }

    @Test
    func doesNotOfferWhenAddingCrossesMidnight() {
        let saved = alarm(23, 55)
        let existing = alarm(23, 50)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(20, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ) == nil)
    }

    @Test
    func doesNotOfferWhenAnAddedTimeIsAlreadyEnabled() {
        let saved = alarm(6, 5)
        let existing = alarm(6, 0)
        let duplicate = alarm(6, 10)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, duplicate, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ) == nil)
    }

    @Test
    func choosesTheNearestCandidate() throws {
        let saved = alarm(6, 5)
        let far = alarm(6, 0)
        let near = alarm(6, 2)
        let offer = try #require(StackOfferLogic.offer(
            for: saved,
            alarms: [far, near, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ))
        #expect(offer.intervalMinutes == 3)
        #expect(offer.matchedAlarmID == near.id)
    }

    @Test
    func doesNotOfferWhenAlarmKitIsNearTheLimit() {
        let saved = alarm(6, 5)
        let existing = alarm(6, 0)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 61
        ) != nil)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 62
        ) == nil)
    }

    @Test
    func backupAlarmUsesTwoRegistrationSlots() {
        let saved = alarm(6, 5, backupMinutes: 15)
        let existing = alarm(6, 0)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 60
        ) != nil)
        #expect(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 61
        ) == nil)
    }

    @Test
    func entriesCopyTheSavedSettingsIncludingSkipsButDropBackup() throws {
        let playlistID = UUID()
        let saved = alarm(
            6,
            5,
            label: "Morning",
            repeatWeekdays: [2, 4],
            soundFileName: "custom.caf",
            snoozeMinutes: 5,
            backupMinutes: 15,
            playlistID: playlistID,
            fadeIn: .fifteen,
            skipsHolidays: true,
            holidayRingOverrides: ["2026-12-25"],
            skipDates: ["2026-12-01"],
            skipDisabledDate: "2026-12-02"
        )
        let existing = alarm(6, 0)
        let offer = StackOffer(
            savedAlarmID: saved.id,
            matchedAlarmID: existing.id,
            intervalMinutes: 5,
            count: 2,
            direction: .later,
            batchID: UUID(),
            addedTimes: [
                StackOfferTime(hour: 6, minute: 10),
                StackOfferTime(hour: 6, minute: 15)
            ]
        )
        let entries = StackOfferLogic.entries(for: saved, offer: offer)

        #expect(entries.count == 2)
        #expect(Set(entries.map(\.id)).count == 2)
        #expect(entries.allSatisfy { $0.id != saved.id })
        #expect(entries.allSatisfy { $0.label == "Morning" })
        #expect(entries.allSatisfy { $0.repeatWeekdays == [2, 4] })
        #expect(entries.allSatisfy { $0.soundFileName == "custom.caf" })
        #expect(entries.allSatisfy { $0.snoozeMinutes == 5 })
        #expect(entries.allSatisfy { $0.playlistID == playlistID })
        #expect(entries.allSatisfy { $0.fadeIn == .fifteen })
        #expect(entries.allSatisfy { $0.isEnabled })
        #expect(entries.allSatisfy { $0.backupMinutes == nil })
        #expect(entries.allSatisfy { $0.skipDates == ["2026-12-01"] })
        #expect(entries.allSatisfy { $0.skipsHolidays })
        #expect(entries.allSatisfy { $0.holidayRingOverrides == ["2026-12-25"] })
        #expect(entries.allSatisfy { $0.skipDisabledDate == "2026-12-02" })
        #expect(entries[0].hour == 6 && entries[0].minute == 10)
        #expect(entries[1].hour == 6 && entries[1].minute == 15)
    }

    @Test
    func undoRemovesOnlyTheAddedAlarms() throws {
        let saved = alarm(6, 5)
        let existing = alarm(6, 0)
        let offer = try #require(StackOfferLogic.offer(
            for: saved,
            alarms: [existing, saved],
            now: date(4, 0),
            calendar: calendar,
            isNew: true,
            registeredAlarmCount: 0
        ))
        let added = StackOfferLogic.entries(for: saved, offer: offer)
        let all = [existing, saved] + added
        let removed = StackOfferLogic.entriesToRemove(
            from: all,
            ids: Set(added.map(\.id))
        )

        #expect(Set(removed.map(\.id)) == Set(added.map(\.id)))
        #expect(removed.count == 2)
        #expect(!removed.contains { $0.id == saved.id })
        #expect(!removed.contains { $0.id == existing.id })
    }

    // MARK: - 足した行のスクロール先（#336）

    @Test
    func scrollTargetKeepsTheOffsetWhenTheRangeIsVisible() {
        // 見えている範囲: 100...700。範囲 200...500 は余白 24 を含めて収まっている
        let target = StackOfferScrollLogic.target(
            rangeTop: 200,
            rangeBottom: 500,
            anchorTop: 200,
            currentOffset: 100,
            boundsHeight: 600,
            adjustedTop: 0,
            adjustedBottom: 0,
            contentHeight: 1200,
            inset: 24
        )

        #expect(target.isVisible)
        #expect(target.offset == 100)
    }

    @Test
    func scrollTargetMovesJustEnoughToShowTheLastRow() {
        // 範囲 400...700 は収まるが、下端が 700 ではみ出している。
        // 最後の行の下端を 600 - 24 に合わせる 124 だけ動かす
        let target = StackOfferScrollLogic.target(
            rangeTop: 400,
            rangeBottom: 700,
            anchorTop: 400,
            currentOffset: 0,
            boundsHeight: 600,
            adjustedTop: 0,
            adjustedBottom: 0,
            contentHeight: 1200,
            inset: 24
        )

        #expect(!target.isVisible)
        #expect(target.offset == 124)
    }

    @Test
    func scrollTargetPinsTheSavedRowAtTheTopWhenItDoesNotFit() {
        // 範囲 400...1100（700pt）は 600 - 48 に収まらない。
        // 保存した行の上端を 24 に置く
        let target = StackOfferScrollLogic.target(
            rangeTop: 400,
            rangeBottom: 1100,
            anchorTop: 400,
            currentOffset: 0,
            boundsHeight: 600,
            adjustedTop: 0,
            adjustedBottom: 0,
            contentHeight: 1400,
            inset: 24
        )

        #expect(!target.isVisible)
        #expect(target.offset == 376)
    }

    @Test
    func scrollTargetIsClampedToTheContentEnd() {
        let target = StackOfferScrollLogic.target(
            rangeTop: 400,
            rangeBottom: 1000,
            anchorTop: 400,
            currentOffset: 0,
            boundsHeight: 600,
            adjustedTop: 0,
            adjustedBottom: 0,
            contentHeight: 900,
            inset: 24
        )

        #expect(target.offset == 300)
    }

    @Test
    func scrollTargetPinsTheSavedRowWhenAddedRowsAreAboveIt() {
        // 足した行が前の時刻なので、保存した行は範囲の下端（900...1100）。
        // 収まらないときは、範囲の上端ではなく保存した行の上端を画面の上に置く
        let target = StackOfferScrollLogic.target(
            rangeTop: 400,
            rangeBottom: 1100,
            anchorTop: 900,
            currentOffset: 0,
            boundsHeight: 600,
            adjustedTop: 0,
            adjustedBottom: 0,
            contentHeight: 1600,
            inset: 24
        )

        #expect(!target.isVisible)
        #expect(target.offset == 876)
    }
}
