import Testing
import Foundation
@testable import CustomSoundAlarm

/// 共有カードの帯・時刻・受け取り箱の純ロジック（#393）。
struct ShareCardLogicTests {

    // MARK: - 帯

    @Test
    func theInitialWindowIsTheLoudestThirtySeconds() {
        var samples = [Float](repeating: 0.1, count: 120)
        for index in 75...85 { samples[index] = 1 }
        let range = ShareCardRangeLogic.initialWindow(
            samples: samples,
            duration: 120
        )
        #expect(range.lowerBound < 80)
        #expect(range.upperBound > 80)
        #expect(ShareCardRangeLogic.rangeLength(range) == 30)
    }

    @Test
    func aShortSoundUsesTheWholeRange() {
        let range = ShareCardRangeLogic.initialWindow(
            samples: [0.2, 0.8, 0.4],
            duration: 12
        )
        #expect(range == 0...12)
    }

    @Test
    func theEndCardIsExcludedFromTheInitialWindow() {
        let range = ShareCardRangeLogic.initialWindow(
            samples: Array(repeating: 0.5, count: 60),
            duration: 60,
            endCardStart: 40
        )
        #expect(range.upperBound <= 39.951)
        #expect(ShareCardRangeLogic.rangeLength(range) <= 30)
    }

    @Test
    func movingAndResizingStayInsideThePlayableRange() {
        let moved = ShareCardRangeLogic.moving(
            10...20,
            by: 100,
            playableEnd: 60
        )
        #expect(moved == 50...60)

        let shorter = ShareCardRangeLogic.resizing(
            10...20,
            edge: .start,
            to: 19,
            playableEnd: 60
        )
        #expect(shorter == 15...20)

        let longer = ShareCardRangeLogic.resizing(
            10...20,
            edge: .end,
            to: 100,
            playableEnd: 100
        )
        #expect(longer == 10...40)
    }

    @Test
    func theLengthBucketIsStable() {
        #expect(ShareCardRangeLogic.lengthBucket(5) == "5_10s")
        #expect(ShareCardRangeLogic.lengthBucket(10) == "10_20s")
        #expect(ShareCardRangeLogic.lengthBucket(20) == "20_30s")
    }

    // MARK: - 時刻

    @Test
    func theInitialTimeIsTheFirstSuggestion() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(
            year: 2027, month: 1, day: 15, hour: 0, minute: 0
        ))!
        let entries = [
            AlarmEntry(hour: 7, minute: 0, isEnabled: true),
            AlarmEntry(hour: 8, minute: 0, isEnabled: true)
        ]
        let initial = ShareCardTimeLogic.initialHourAndMinute(
            entries: entries,
            after: now,
            calendar: calendar
        )
        #expect(initial.hour == 8)
        #expect(initial.minute == 5)
    }

    @Test
    func aSuggestionWithinOneHourFallsBackToSeven() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(
            year: 2027, month: 1, day: 15, hour: 18, minute: 58
        ))!
        let entries = [
            AlarmEntry(hour: 19, minute: 0, isEnabled: true)
        ]
        let initial = ShareCardTimeLogic.initialHourAndMinute(
            entries: entries,
            after: now,
            calendar: calendar
        )
        #expect(initial.hour == 7)
        #expect(initial.minute == 0)
    }

    @Test
    func withoutAlarmsTheInitialTimeIsSeven() {
        let initial = ShareCardTimeLogic.initialHourAndMinute(entries: [])
        #expect(initial.hour == 7)
        #expect(initial.minute == 0)
    }

    @Test
    func repeatKindCoversTheFourShapes() {
        #expect(ShareCardTimeLogic.repeatKind(weekdays: []) == "one_time")
        #expect(ShareCardTimeLogic.repeatKind(weekdays: Array(1...7)) == "every_day")
        #expect(ShareCardTimeLogic.repeatKind(weekdays: [2, 3, 4, 5, 6]) == "weekdays")
        #expect(ShareCardTimeLogic.repeatKind(weekdays: [1, 7]) == "weekends")
        #expect(ShareCardTimeLogic.repeatKind(weekdays: [2, 4]) == "custom")
    }

    @Test
    func mediaDurationBucketsAreStable() {
        #expect(ShareCardTimeLogic.mediaDurationBucket(12) == "under_30s")
        #expect(ShareCardTimeLogic.mediaDurationBucket(30) == "30_60s")
        #expect(ShareCardTimeLogic.mediaDurationBucket(60) == "1_3min")
        #expect(ShareCardTimeLogic.mediaDurationBucket(180) == "over_3min")
    }

    // MARK: - 受け取り箱

    @Test
    func delayBucketsAreStable() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(ShareCardInboxLogic.delayBucket(from: now.addingTimeInterval(-30), now: now) == "under_1min")
        #expect(ShareCardInboxLogic.delayBucket(from: now.addingTimeInterval(-120), now: now) == "1_5min")
        #expect(ShareCardInboxLogic.delayBucket(from: now.addingTimeInterval(-600), now: now) == "5_30min")
        #expect(ShareCardInboxLogic.delayBucket(from: now.addingTimeInterval(-3600), now: now) == "30min_1day")
        #expect(ShareCardInboxLogic.delayBucket(from: now.addingTimeInterval(-90000), now: now) == "over_1day")
    }

    @Test
    func inboxIDsAreVisibleToTheSweep() {
        let id = UUID()
        let item = ShareCardInboxItem(
            id: UUID(),
            createdAt: Date(),
            entryID: UUID(),
            alarmKitID: id,
            sound: ShareCardPayload.sound(
                name: "Test",
                fileName: "Test.caf",
                thumbnailFileName: nil,
                durationSeconds: 10,
                lufsAtImport: nil,
                gainDbAtImport: nil,
                importKind: "audio"
            ),
            alarm: ShareCardAlarmDraft(
                hour: 7,
                minute: 0,
                repeatWeekdays: [],
                snoozeMinutes: 9,
                label: "Test",
                backupMinutes: nil
            )
        )
        #expect(ShareCardInboxLogic.alarmKitIDs(in: [item]) == [id])
    }

    @Test
    func theDateLineShowsTheDateAndRemainingTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(
            year: 2027, month: 1, day: 15, hour: 20, minute: 0
        ))!
        let fire = calendar.date(from: DateComponents(
            year: 2027, month: 1, day: 16, hour: 7, minute: 0
        ))!
        let text = ShareCardTimeLogic.dateAndRemainingText(
            fireDate: fire,
            now: now,
            locale: Locale(identifier: "ja_JP"),
            calendar: calendar
        )
        #expect(text.contains("1月16日"))
        #expect(text.contains("あと"))
        #expect(text.contains("時間"))
    }
}
