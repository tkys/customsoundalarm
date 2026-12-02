import Testing
import Foundation
@testable import CustomSoundAlarm

struct StackMenuLogicTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 9 * 60 * 60)!
        return calendar
    }

    /// 2026-11-28（土）の各時刻。繰り返しは曜日番号（1=日）で比べる。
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

    private func menu(
        for pressed: AlarmEntry,
        _ alarms: [AlarmEntry],
        now: Date,
        registeredAlarmCount: Int = 0
    ) -> StackMenu? {
        StackMenuLogic.menu(
            for: pressed,
            alarms: alarms,
            now: now,
            calendar: calendar,
            registeredAlarmCount: registeredAlarmCount
        )
    }

    private func times(_ option: StackMenuOption) -> [String] {
        option.addedTimes.map { "\($0.hour):\($0.minute)" }
    }

    // MARK: - 並びの検出

    @Test
    func chainUsesTheLastAlarmAsTheAnchor() throws {
        let first = alarm(7, 0, repeatWeekdays: [2])
        let middle = alarm(7, 5, repeatWeekdays: [2])
        let last = alarm(7, 10, repeatWeekdays: [2])
        let result = menu(
            for: middle,
            [first, middle, last],
            now: date(6, 0)
        )
        #expect(result?.anchorID == last.id)
        #expect(result?.isChained == true)
        // 並びの間隔は最後の2本の差（5分）
        let top = try #require(result?.options.first)
        #expect(top.intervalMinutes == 5)
        #expect(times(top) == ["7:15", "7:20"])
    }

    @Test
    func differentWeekdaysAreNotAChain() {
        let pressed = alarm(7, 5, repeatWeekdays: [2])
        let other = alarm(7, 30, repeatWeekdays: [3])
        let result = menu(for: pressed, [pressed, other], now: date(6, 0))
        #expect(result?.anchorID == pressed.id)
        #expect(result?.isChained == false)
        #expect(result?.options.map(\.intervalMinutes) == [1, 5, 10])
    }

    @Test
    func disabledAlarmsAreNotAChain() {
        let pressed = alarm(7, 5)
        let off = alarm(7, 10, isEnabled: false)
        let result = menu(for: pressed, [pressed, off], now: date(6, 0))
        #expect(result?.isChained == false)
    }

    @Test
    func sameTimeIsNotAChain() {
        let pressed = alarm(7, 5)
        let same = alarm(7, 5)
        let later = alarm(7, 10)
        let result = menu(for: pressed, [pressed, same, later], now: date(6, 0))
        // 差0分の行は数えず、5分だけが並び
        #expect(result?.isChained == true)
        #expect(result?.options.first?.intervalMinutes == 5)
    }

    @Test
    func sixteenMinutesIsNotAChain() {
        let pressed = alarm(7, 0)
        let other = alarm(7, 16)
        let result = menu(for: pressed, [pressed, other], now: date(6, 0))
        #expect(result?.isChained == false)
    }

    // MARK: - 項目の順番

    @Test
    func intervalsWithoutAChainAreOneFiveTen() {
        let pressed = alarm(7, 0)
        let result = menu(for: pressed, [pressed], now: date(6, 0))
        #expect(result?.options.map(\.intervalMinutes) == [1, 5, 10])
    }

    @Test
    func intervalsWithAFiveMinuteChainStartAtFive() {
        let first = alarm(7, 0)
        let second = alarm(7, 5)
        let result = menu(for: first, [first, second], now: date(6, 0))
        #expect(result?.options.map(\.intervalMinutes) == [5, 1, 10])
    }

    @Test
    func intervalsWithASevenMinuteChainStartAtSeven() throws {
        let first = alarm(7, 0)
        let second = alarm(7, 7)
        let result = menu(for: first, [first, second], now: date(6, 0))
        #expect(result?.options.map(\.intervalMinutes) == [7, 1, 5])
        let top = try #require(result?.options.first)
        #expect(times(top) == ["7:14", "7:21"])
    }

    // MARK: - 出さない条件

    @Test
    func crossingMidnightHidesThatInterval() throws {
        let pressed = alarm(23, 50)
        let result = menu(for: pressed, [pressed], now: date(23, 0))
        // 5分（0:00）と10分（0:10）は日付をまたぐ。1分だけ残る。
        #expect(result?.options.map(\.intervalMinutes) == [1])
        let top = try #require(result?.options.first)
        #expect(times(top) == ["23:51", "23:52"])
    }

    @Test
    func occupiedTimeHidesThatInterval() {
        let pressed = alarm(7, 0)
        // 曜日が違う行は並びにならないが、時刻はふさぐ
        let oneBlocked = menu(
            for: pressed,
            [pressed, alarm(7, 1, repeatWeekdays: [3])],
            now: date(6, 0)
        )
        #expect(oneBlocked?.options.map(\.intervalMinutes) == [5, 10])

        let fiveBlocked = menu(
            for: pressed,
            [pressed, alarm(7, 5, repeatWeekdays: [3])],
            now: date(6, 0)
        )
        #expect(fiveBlocked?.options.map(\.intervalMinutes) == [1, 10])
    }

    @Test
    func tooManyRegisteredAlarmsHidesTheSection() {
        let pressed = alarm(7, 0)
        let result = menu(
            for: pressed,
            [pressed],
            now: date(6, 0),
            registeredAlarmCount: StackOfferLogic.maximumScheduledAlarms - 1
        )
        #expect(result == nil)
    }

    @Test
    func disabledPressedRowHidesTheSection() {
        let pressed = alarm(7, 0, isEnabled: false)
        let result = menu(for: pressed, [pressed], now: date(6, 0))
        #expect(result == nil)
    }

    @Test
    func allIntervalsBlockedHidesTheSection() {
        let pressed = alarm(7, 0)
        // 1・5・10分のどれも、2本のうち1本がふさがる
        let alarms = [
            pressed,
            alarm(7, 1, repeatWeekdays: [3]),
            alarm(7, 5, repeatWeekdays: [3]),
            alarm(7, 10, repeatWeekdays: [3])
        ]
        let result = menu(for: pressed, alarms, now: date(6, 0))
        #expect(result == nil)
    }

    // MARK: - 複製のサブメニュー

    @Test
    func usesDuplicateSubmenu_onlyWhenThereAreShiftedOptions() {
        #expect(!StackMenuLogic.usesDuplicateSubmenu(nil))

        let empty = StackMenu(anchorID: UUID(), options: [], isChained: false)
        #expect(!StackMenuLogic.usesDuplicateSubmenu(empty))

        let pressed = alarm(7, 0)
        let result = menu(for: pressed, [pressed], now: date(6, 0))
        #expect(StackMenuLogic.usesDuplicateSubmenu(result))
    }

    // MARK: - 足すアラームの中身

    @Test
    func entriesCopyTheAnchorAndDropBackup() {
        let playlistID = UUID()
        let anchor = alarm(
            7, 5,
            label: "Morning",
            repeatWeekdays: [2, 3],
            soundFileName: "Morning.caf",
            snoozeMinutes: 4,
            backupMinutes: 15,
            playlistID: playlistID,
            fadeIn: .fifteen,
            skipsHolidays: true,
            holidayRingOverrides: ["2026-01-01"],
            skipDates: ["2026-12-24"],
            skipDisabledDate: "2026-12-25"
        )
        let option = StackMenuOption(
            intervalMinutes: 5,
            addedTimes: [
                StackOfferTime(hour: 7, minute: 10),
                StackOfferTime(hour: 7, minute: 15)
            ]
        )
        let entries = StackMenuLogic.entries(for: anchor, option: option)
        #expect(entries.count == 2)
        #expect(entries.map { "\($0.hour):\($0.minute)" } == ["7:10", "7:15"])
        for entry in entries {
            #expect(entry.isEnabled)
            #expect(entry.label == "Morning")
            #expect(entry.repeatWeekdays == [2, 3])
            #expect(entry.soundFileName == "Morning.caf")
            #expect(entry.snoozeMinutes == 4)
            #expect(entry.backupMinutes == nil)
            #expect(entry.playlistID == playlistID)
            #expect(entry.fadeIn == .fifteen)
            #expect(entry.skipsHolidays)
            #expect(entry.holidayRingOverrides == ["2026-01-01"])
            #expect(entry.skipDates == ["2026-12-24"])
            #expect(entry.skipDisabledDate == "2026-12-25")
        }
    }

    // MARK: - 全体の休み

    @Test
    func globalSkipAddsOnlyWhenTheAnchorIsIncluded() {
        let anchor = UUID()
        let added = [UUID(), UUID()]
        let current: [UUID] = [anchor, UUID()]

        let updated = StackMenuLogic.globalSkipEntryIDsAfterAdding(
            current: current,
            anchorID: anchor,
            addedIDs: added
        )
        #expect(updated == current + added)

        let untouched = StackMenuLogic.globalSkipEntryIDsAfterAdding(
            current: current,
            anchorID: UUID(),
            addedIDs: added
        )
        #expect(untouched == current)
    }

    @Test
    func globalSkipRemovesTheAddedIDsOnUndo() {
        let keep = UUID()
        let added = [UUID(), UUID()]
        let updated = StackMenuLogic.globalSkipEntryIDsAfterRemoving(
            current: [keep] + added,
            addedIDs: added
        )
        #expect(updated == [keep])
    }
}
