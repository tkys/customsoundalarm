import XCTest

/// 休みの画面（#197 画面作り直し / #332 ボタン化）。
///
/// 一覧右上の目覚まし時計＋禁止マーク → 24時間・7日間 → 上部の帯 → 再開、
/// 行の右スワイプ → 次の1回を休む → 行の案内 → 取り消し。
final class AlarmSkipUITests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    private func launchSkipSeed() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uitest-seed-skip",
            "-uitest-expose-paused-row",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        return app
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func apply24HourSkip(_ app: XCUIApplication) {
        let bell = app.buttons["alarmList.skipAll"]
        XCTAssertTrue(
            bell.waitForExistence(timeout: 15),
            "bell should appear: \(app.debugDescription)"
        )
        bell.tap()

        let preset = app.buttons["skipAll.preset.24h"]
        XCTAssertTrue(
            preset.waitForExistence(timeout: 10),
            "skip-all sheet should open: \(app.debugDescription)"
        )
        preset.tap()

        XCTAssertTrue(
            app.staticTexts["skipAll.notice"].waitForExistence(timeout: 10),
            "the band should appear: \(app.debugDescription)"
        )
    }

    func testGlobalSkipShowsPausedRowsIncludingOneTimeAndResumeRestores() {
        let app = launchSkipSeed()

        // 読書だけオフにして、休みの対象外の行を作る。
        let readingToggle = app.switches
            .matching(identifier: "alarm.toggle")
            .matching(NSPredicate(format: "label CONTAINS %@", "読書"))
            .firstMatch
        XCTAssertTrue(
            readingToggle.waitForExistence(timeout: 15),
            "reading toggle should appear: \(app.debugDescription)"
        )
        if readingToggle.value as? String == "1" {
            readingToggle.tap()
        }
        XCTAssertEqual(readingToggle.value as? String, "0")

        // 休みの間に鳴る1回きり（病院）はオンのまま。
        let oneTimeToggle = app.switches
            .matching(identifier: "alarm.toggle")
            .matching(NSPredicate(format: "label CONTAINS %@", "病院"))
            .firstMatch
        XCTAssertTrue(
            oneTimeToggle.waitForExistence(timeout: 10),
            "one-time toggle should appear: \(app.debugDescription)"
        )
        XCTAssertEqual(oneTimeToggle.value as? String, "1")

        let rows = app.switches.matching(identifier: "alarm.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        let heightBefore = rows.firstMatch.frame.height

        apply24HourSkip(app)

        let notice = app.staticTexts["skipAll.notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(
            app.staticTexts["skipAll.noticeUntil"].label.contains("鳴りません"),
            "the band should say what the big end time means"
        )
        XCTAssertFalse(notice.label.contains("本"), "the alarm count is removed (#332)")
        XCTAssertFalse(
            app.staticTexts["skip.row.globalSummary"].firstMatch.exists,
            "the old gray row line should be removed"
        )

        // 対象の行（朝・ストレッチ・病院）に層が出る。読書は対象外。
        let overlays = app.descendants(matching: .any)
            .matching(identifier: "paused.row.overlay")
        XCTAssertEqual(
            overlays.count, 3,
            "paused layers should appear on included rows: \(app.debugDescription)"
        )
        let pausedRows = rows.matching(
            NSPredicate(format: "label BEGINSWITH %@", "鳴りません")
        )
        XCTAssertEqual(pausedRows.count, 3)
        XCTAssertFalse(
            rows.matching(NSPredicate(format: "label CONTAINS %@", "読書")).firstMatch
                .label.contains("鳴りません"),
            "an alarm outside the rest should not look paused"
        )

        // 層をかぶせても行の高さは変わらない。
        XCTAssertEqual(rows.firstMatch.frame.height, heightBefore, accuracy: 1)

        // 1回きりのトグルは、休みに入れても変わらない（#305）。
        XCTAssertEqual(oneTimeToggle.value as? String, "1")
        attach("skip-all-one-time-paused")

        app.buttons["skipAll.resume"].tap()
        // 再開は行が戻りきってから最後に帯を閉じる（#296 実機確認）。
        XCTAssertTrue(
            notice.waitForNonExistence(timeout: 5),
            "the band should close after the rows come back"
        )
        XCTAssertEqual(overlays.count, 0, "paused layers should disappear after resume")
        XCTAssertEqual(
            rows.matching(NSPredicate(format: "label BEGINSWITH %@", "鳴りません")).count,
            0
        )
        XCTAssertEqual(readingToggle.value as? String, "0")
        XCTAssertEqual(oneTimeToggle.value as? String, "1")
        attach("skip-all-one-time-resumed")
    }

    func testSheetShowsSilencedTimesAndBothLengths() {
        let app = launchSkipSeed()

        let bell = app.buttons["alarmList.skipAll"]
        XCTAssertTrue(bell.waitForExistence(timeout: 15))
        bell.tap()

        let primary = app.buttons["skipAll.preset.24h"]
        let sevenDays = app.buttons["skipAll.preset.7d"]
        XCTAssertTrue(
            primary.waitForExistence(timeout: 10),
            "skip-all sheet should open: \(app.debugDescription)"
        )
        let times = app.staticTexts.matching(identifier: "skipAll.silencedTime")
        XCTAssertEqual(
            times.count, 3,
            "the two alarms at the same time should be one line: \(app.debugDescription)"
        )
        let labels = times.allElementsBoundByIndex.map { $0.label }
        XCTAssertEqual(
            Set(labels).count, labels.count,
            "the same time should not be repeated: \(labels)"
        )
        XCTAssertTrue(primary.label.contains("24時間 鳴らさない"), primary.label)
        XCTAssertTrue(sevenDays.label.contains("7日間 鳴らさない"), sevenDays.label)
        XCTAssertFalse(
            app.buttons["skipAll.preset.3d"].exists,
            "3 days is removed (#332)"
        )
        XCTAssertTrue(app.buttons["skipAll.custom"].exists)
        attach("skip-all-sheet-24h-7d")

        app.buttons["キャンセル"].tap()
        XCTAssertTrue(primary.waitForNonExistence(timeout: 5))
    }

    func testSevenDaySkipShowsBandAndResume() {
        let app = launchSkipSeed()

        let bell = app.buttons["alarmList.skipAll"]
        XCTAssertTrue(bell.waitForExistence(timeout: 15))
        bell.tap()

        let sevenDays = app.buttons["skipAll.preset.7d"]
        XCTAssertTrue(sevenDays.waitForExistence(timeout: 10))
        if !sevenDays.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        sevenDays.tap()

        let notice = app.staticTexts["skipAll.notice"]
        XCTAssertTrue(
            notice.waitForExistence(timeout: 10),
            "seven-day rest should show the band: \(app.debugDescription)"
        )
        XCTAssertTrue(app.staticTexts["skipAll.noticeUntil"].exists)
        attach("skip-all-seven-days")

        app.buttons["skipAll.resume"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 5))
        XCTAssertEqual(
            app.descendants(matching: .any)
                .matching(identifier: "paused.row.overlay").count,
            0,
            "paused layers should disappear after resume"
        )
    }

    func testPausedLayerTapOpensSheetAndDoesNotToggle() {
        let app = launchSkipSeed()
        apply24HourSkip(app)

        let toggle = app.switches
            .matching(identifier: "alarm.toggle")
            .firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "1")
        let overlay = app.descendants(matching: .any)
            .matching(identifier: "paused.row.overlay").firstMatch
        XCTAssertTrue(
            overlay.waitForExistence(timeout: 5),
            "paused layer should appear: \(app.debugDescription)"
        )

        // 層の下にあるスイッチの位置を押しても、層が受けてスイッチは動かない。
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(
            app.buttons["skipAll.preset.24h"].waitForExistence(timeout: 5),
            "tapping the layer should open the skip sheet: \(app.debugDescription)"
        )
        XCTAssertEqual(toggle.value as? String, "1")
        let sheetResume = app.buttons["skipAll.sheetResume"]
        XCTAssertTrue(sheetResume.exists, "the sheet should offer resume")
        sheetResume.tap()
        XCTAssertTrue(
            app.staticTexts["skipAll.notice"].waitForNonExistence(timeout: 5),
            "resuming from the sheet should clear the rest"
        )
        XCTAssertEqual(toggle.value as? String, "1")
    }

    func testLeadingSwipeSkipsNextAndShowsRowSummary() {
        let app = launchSkipSeed()

        // 許可バナーがあると先頭の cell はバナーになるので、アラーム行を直接選ぶ。
        let row = app.switches["alarm.row"].firstMatch
        XCTAssertTrue(
            row.waitForExistence(timeout: 15),
            "alarm row should appear: \(app.debugDescription)"
        )
        row.swipeRight()

        let skip = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "skip.row.skip.")
        ).firstMatch
        XCTAssertTrue(
            skip.waitForExistence(timeout: 10),
            "skip swipe action should appear: \(app.debugDescription)"
        )
        XCTAssertFalse(
            skip.label.contains("次") || skip.label.contains("明日"),
            "swipe action should use a date, not 次/明日: \(skip.label)"
        )
        skip.tap()

        let skippedToast = app.staticTexts.matching(
            NSPredicate(
                format: "identifier == %@ AND label CONTAINS %@",
                "skip.row.toast",
                "鳴らしません"
            )
        ).firstMatch
        XCTAssertTrue(
            skippedToast.waitForExistence(timeout: 5),
            "skipping one alarm should show the short notice: \(app.debugDescription)"
        )

        let summary = app.staticTexts["skip.row.summary"].firstMatch
        XCTAssertTrue(
            summary.waitForExistence(timeout: 10),
            "row should show the skipped date and the next date: \(app.debugDescription)"
        )

        row.swipeRight()
        let undo = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "skip.row.undo.")
        ).firstMatch
        XCTAssertTrue(
            undo.waitForExistence(timeout: 10),
            "undo swipe action should appear: \(app.debugDescription)"
        )
        undo.tap()
        let undoneToast = app.staticTexts.matching(
            NSPredicate(
                format: "identifier == %@ AND label CONTAINS %@",
                "skip.row.toast",
                "鳴らします"
            )
        ).firstMatch
        XCTAssertTrue(
            undoneToast.waitForExistence(timeout: 5),
            "undoing one alarm should show the short notice: \(app.debugDescription)"
        )
        XCTAssertFalse(
            summary.waitForExistence(timeout: 5),
            "row summary should disappear after undo"
        )
    }

    func testCustomDatesApplyAndShowNotice() {
        let app = launchSkipSeed()

        let bell = app.buttons["alarmList.skipAll"]
        XCTAssertTrue(bell.waitForExistence(timeout: 15))
        bell.tap()

        let custom = app.buttons["skipAll.custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: 10))
        if !custom.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        custom.tap()

        XCTAssertTrue(
            app.otherElements["skipCalendar.root"].waitForExistence(timeout: 10)
                || app.descendants(matching: .any)["skipCalendar.root"]
                    .waitForExistence(timeout: 5),
            "calendar should open: \(app.debugDescription)"
        )
        let apply = app.buttons["skipCalendar.apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 10))
        XCTAssertTrue(apply.isEnabled, "initial start/end should be valid")
        apply.tap()

        XCTAssertTrue(
            app.staticTexts["skipAll.notice"].waitForExistence(timeout: 10),
            "custom rest should show the notice: \(app.debugDescription)"
        )
        app.buttons["skipAll.resume"].tap()
        XCTAssertTrue(
            app.staticTexts["skipAll.notice"].waitForNonExistence(timeout: 5),
            "custom rest should be undone so later tests start clean"
        )
    }

    func testHolidayToggleInRepeatScreenSavesAndShowsInList() {
        let app = launchJapaneseSeed()
        openFirstAlarmRepeatScreen(app)

        let holiday = app.switches["addAlarm.holidaySkip"]
        XCTAssertTrue(
            holiday.waitForExistence(timeout: 10),
            "holiday toggle should be in the repeat screen: \(app.debugDescription)"
        )
        // List の行はラベル側をタップしても切り替わらないことがあるため、
        // 右端のスイッチを押す。
        holiday.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()

        // 同じ曜日のアラームがあるときの提案は、このアラームだけにする。
        let onlyThis = app.buttons["このアラームだけ"]
        XCTAssertTrue(
            onlyThis.waitForExistence(timeout: 10),
            "holiday offer should appear: \(app.debugDescription)"
        )
        onlyThis.tap()
        XCTAssertEqual(holiday.value as? String, "1")

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))
        app.buttons["addAlarm.save"].tap()

        XCTAssertTrue(
            app.staticTexts["holiday.summary"].firstMatch.waitForExistence(timeout: 15),
            "saved holiday setting should show on the alarm row: \(app.debugDescription)"
        )
    }

    func testDateSkipFromRepeatScreenShowsRowNotice() {
        let app = launchJapaneseSeed()
        openFirstAlarmRepeatScreen(app)

        let skipDates = app.buttons["addAlarm.skipDates"]
        XCTAssertTrue(
            skipDates.waitForExistence(timeout: 10),
            "date-skip row should be in the repeat screen: \(app.debugDescription)"
        )
        skipDates.tap()

        let today = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "今日")
        ).firstMatch
        XCTAssertTrue(
            today.waitForExistence(timeout: 10),
            "calendar should open: \(app.debugDescription)"
        )
        today.tap()
        app.buttons["skipDates.close"].tap()

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))
        app.buttons["addAlarm.save"].tap()

        XCTAssertTrue(
            app.staticTexts["skip.row.summary"].firstMatch.waitForExistence(timeout: 15),
            "saved date skip should show on the alarm row: \(app.debugDescription)"
        )
    }

    private func launchJapaneseSeed() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uitest-seed-skip",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(app.buttons["alarmList.skipAll"].waitForExistence(timeout: 20))
        return app
    }

    private func openFirstAlarmRepeatScreen(_ app: XCUIApplication) {
        // 許可バナーがあると先頭の cell はバナーになるので、アラーム行を直接選ぶ。
        let firstRow = app.switches["alarm.row"].firstMatch
        XCTAssertTrue(firstRow.waitForExistence(timeout: 10))
        // スイッチ本体ではなく行の左側を押して編集画面を開く
        firstRow.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 20),
            "edit screen should open: \(app.debugDescription)"
        )
        let repeatRow = app.buttons["addAlarm.repeatRow"]
        XCTAssertTrue(repeatRow.waitForExistence(timeout: 10))
        var swipes = 0
        while !repeatRow.isHittable && swipes < 8 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        repeatRow.tap()
        XCTAssertTrue(
            app.buttons["repeat.day.1"].waitForExistence(timeout: 10),
            "repeat screen should open: \(app.debugDescription)"
        )
    }

    func testRepeatResultListTogglesHolidayAndRemovesPickedDate() {
        let app = launchJapaneseSeed()
        openFirstAlarmRepeatScreen(app)

        // 先に日付を選ぶ（結果リストに「選んだ日」を出す）。
        let skipDates = app.buttons["addAlarm.skipDates"]
        XCTAssertTrue(skipDates.waitForExistence(timeout: 10))
        skipDates.tap()
        let today = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "今日")
        ).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        today.tap()
        app.buttons["skipDates.close"].tap()

        // 祝日をオンにする。
        let holiday = app.switches["addAlarm.holidaySkip"]
        scrollTo(holiday, app: app)
        holiday.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let onlyThis = app.buttons["このアラームだけ"]
        if onlyThis.waitForExistence(timeout: 10) {
            onlyThis.tap()
        }

        // 選んだ日の行を左スワイプで外す。
        let picked = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "skipResult.picked.")
        ).firstMatch
        scrollTo(picked, app: app)
        XCTAssertTrue(picked.waitForExistence(timeout: 10))
        picked.swipeLeft()
        let remove = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "skipResult.remove.")
        ).firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        XCTAssertFalse(
            picked.waitForExistence(timeout: 5),
            "picked date should be removed from the result list"
        )

        // 祝日行の右端をタップして「鳴る」に変える。
        let status = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "skipResult.toggle.")
        ).firstMatch
        scrollTo(status, app: app)
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertEqual(status.label, "鳴らない")
        status.tap()
        XCTAssertEqual(status.label, "鳴る")
    }

    private func scrollTo(_ element: XCUIElement, app: XCUIApplication) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < 14 {
            app.swipeUp()
            swipes += 1
        }
    }
}
