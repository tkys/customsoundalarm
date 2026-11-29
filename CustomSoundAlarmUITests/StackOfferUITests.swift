import XCTest

@MainActor
final class StackOfferUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(seeding: String?, offsetMinutes: Int) {
        var arguments = [
            "-uitest-add-time-offset=\(offsetMinutes)",
            "-uitest-open-add-alarm",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        if let seeding {
            arguments.append(seeding)
        }
        app.launchArguments = arguments
        app.launch()
    }

    private func saveNewAlarm() {
        XCTAssertTrue(
            app.buttons["addAlarm.save"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        app.buttons["addAlarm.save"].tap()
        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            "alarm list should be back: \(app.debugDescription)"
        )
    }

    private func rowQuery() -> XCUIElementQuery {
        app.switches.matching(identifier: "alarm.row")
    }

    private func waitForRowCount(_ count: Int, timeout: TimeInterval = 10) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == %d", count),
            object: rowQuery()
        )
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    /// 2本目の保存で提案が出て、押すと2本並び、取り消すと戻る。
    func testSecondAlarmShowsOfferAddsTwoAndUndo() {
        launch(seeding: "-uitest-seed-stack-offer", offsetMinutes: 120)
        saveNewAlarm()

        let offer = app.buttons["alarm.stackOffer"]
        XCTAssertTrue(
            offer.waitForExistence(timeout: 15),
            "stack offer should appear: \(app.debugDescription)"
        )
        XCTAssertTrue(waitForRowCount(2), "expected existing + saved: \(app.debugDescription)")

        // 提案の行の下端へ寄せる動きが終わってから押す（#198 レビュー）
        Thread.sleep(forTimeInterval: 0.5)
        offer.tap()
        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].waitForExistence(timeout: 10),
            "undo should appear after adding: \(app.debugDescription)"
        )
        XCTAssertTrue(waitForRowCount(4), "expected two more alarms: \(app.debugDescription)")

        app.buttons["alarm.stackUndo"].tap()
        XCTAssertTrue(waitForRowCount(2), "undo should remove the two added alarms: \(app.debugDescription)")
        XCTAssertFalse(app.buttons["alarm.stackUndo"].exists)
        XCTAssertFalse(app.buttons["alarm.stackOffer"].exists)
    }

    /// 一覧のいちばん下の行を保存して「あと2本」を押すと、
    /// 足した2本と「取り消す」が画面内に見える（#336）。
    func testStackOfferAtListBottomShowsAddedRowsAndUndo() {
        launch(seeding: "-uitest-seed-stack-offer-long", offsetMinutes: 120)
        saveNewAlarm()

        let offer = app.buttons["alarm.stackOffer"]
        XCTAssertTrue(
            offer.waitForExistence(timeout: 15),
            "stack offer should appear: \(app.debugDescription)"
        )
        // 保存した行（いちばん下）へのスクロールと光りが終わるまで待つ
        Thread.sleep(forTimeInterval: 1.0)
        let savedRowLabel = "アラーム"
        let savedRows = rowQuery().matching(
            NSPredicate(format: "label CONTAINS %@", savedRowLabel)
        )
        XCTAssertEqual(
            savedRows.count, 1,
            "the saved row should be the only alarm row before adding: \(app.debugDescription)"
        )
        XCTAssertTrue(
            offer.isHittable,
            "the offer in the bottom row should be hittable: \(app.debugDescription)"
        )

        offer.tap()
        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].waitForExistence(timeout: 10),
            "undo should appear after adding: \(app.debugDescription)"
        )
        // スクロール → すき間 → 光り が終わるまで待つ
        Thread.sleep(forTimeInterval: 2.5)

        // 保存した行 + 足した2本。足した行は保存した行と同じラベルを引き継ぐ
        XCTAssertEqual(
            savedRows.count, 3,
            "the saved row and the two added rows should be visible: \(app.debugDescription)"
        )
        let visibleRows = savedRows.allElementsBoundByIndex
        for row in visibleRows {
            XCTAssertTrue(
                row.isHittable,
                "the saved and added rows should be on screen: \(row.debugDescription)"
            )
        }
        // 「取り消す」は保存した行にあり、見え続けている
        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].isHittable,
            "undo should stay on screen: \(app.debugDescription)"
        )

        let window = app.windows.firstMatch
        XCTAssertTrue(
            visibleRows.suffix(2).allSatisfy { $0.frame.maxY <= window.frame.maxY + 0.5 },
            "the last added row should be inside the screen: \(app.debugDescription)"
        )
    }

    /// 1本目の保存では提案を出さない。
    func testFirstAlarmDoesNotShowOffer() {
        launch(seeding: nil, offsetMinutes: 120)
        saveNewAlarm()

        XCTAssertFalse(
            app.buttons["alarm.stackOffer"].waitForExistence(timeout: 5),
            "first alarm should not show the offer: \(app.debugDescription)"
        )
    }

    /// 15分以内に鳴るアラームでは提案を出さない。
    func testAlarmWithinFifteenMinutesDoesNotShowOffer() {
        launch(seeding: "-uitest-seed-stack-offer-soon", offsetMinutes: 10)
        saveNewAlarm()

        XCTAssertFalse(
            app.buttons["alarm.stackOffer"].waitForExistence(timeout: 5),
            "an alarm within fifteen minutes should not show the offer: \(app.debugDescription)"
        )
    }
}
