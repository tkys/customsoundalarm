import XCTest

final class AlarmListUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uitest-seed-alarms"]
    }

    func testAlarmListSortedByTime() {
        app.launch()
        // List should show times in ascending order 6:24, 18:00, 23:44
        let time1 = app.staticTexts["6:24"]
        let time2 = app.staticTexts["18:00"]
        let time3 = app.staticTexts["23:44"]
        XCTAssertTrue(time1.waitForExistence(timeout: 5), "6:24 should be visible")
        XCTAssertTrue(time2.waitForExistence(timeout: 2))
        XCTAssertTrue(time3.waitForExistence(timeout: 2))

        // Verify vertical order by Y coordinate
        let y1 = time1.frame.origin.y
        let y2 = time2.frame.origin.y
        let y3 = time3.frame.origin.y
        XCTAssertTrue(y1 < y2, "6:24 should be above 18:00 (y1=\(y1) y2=\(y2))")
        XCTAssertTrue(y2 < y3, "18:00 should be above 23:44 (y2=\(y2) y3=\(y3))")
    }

    /// 時刻は端末の言語と12／24時間制に従う（#283）。
    func testTimesFollowDeviceHourCycle() {
        app.launchArguments = [
            "-uitest-seed-alarms",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(app.staticTexts["6:24"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.staticTexts["18:00"].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts["06:24"].exists, "ja should drop the leading zero")
        XCTAssertFalse(app.staticTexts["AM"].exists, "ja should be 24-hour")

        app.terminate()

        app.launchArguments = [
            "-uitest-seed-alarms",
            "-AppleLanguages", "(en-US)",
            "-AppleLocale", "en_US"
        ]
        app.launch()
        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        XCTAssertTrue(
            app.staticTexts["6:24"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        XCTAssertTrue(app.staticTexts["AM"].exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts["6:00"].exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts["PM"].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts["18:00"].exists, "en-US should be 12-hour")

        app.terminate()

        app.launchArguments = [
            "-uitest-seed-alarms",
            "-AppleLanguages", "(en-GB)",
            "-AppleLocale", "en_GB"
        ]
        app.launch()
        XCTAssertTrue(app.staticTexts["06:24"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.staticTexts["18:00"].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts["6:24"].exists, "en-GB should keep the leading zero")
    }

    func testAccessibilitySizeKeepsLabelsAndSoundNames() {
        app.launchArguments = [
            "-uitest-seed-design-audit",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        XCTAssertTrue(app.buttons["alarmList.add"].waitForExistence(timeout: 15))

        for text in ["朝", "ジョギング", "読書", "やわらかベル", "モーニング", "お気に入り"] {
            let element = app.staticTexts[text].firstMatch
            // 休みの欄（#197）が上に増えたぶん、AX サイズでは下の行が画面外に出る
            var swipes = 0
            while !element.exists && swipes < 6 {
                app.swipeUp()
                swipes += 1
            }
            XCTAssertTrue(
                element.waitForExistence(timeout: 5),
                "AX5: missing \(text): \(app.debugDescription)"
            )
        }
    }

    func testSwipeDeleteRemovesTappedRow() {
        app.launch()
        let time1 = app.staticTexts["6:24"]
        XCTAssertTrue(time1.waitForExistence(timeout: 5))

        // Find the cell containing 6:24 and swipe to delete
        // List rows are cells; find the cell that contains the time
        let cell = app.cells.containing(.staticText, identifier: "6:24").firstMatch
        // Fallback: find via table
        let targetCell: XCUIElement
        if cell.waitForExistence(timeout: 2) {
            targetCell = cell
        } else {
            // Alternative: find the button containing the time
            targetCell = app.buttons.containing(.staticText, identifier: "6:24").firstMatch
        }
        XCTAssertTrue(targetCell.waitForExistence(timeout: 2), "Cell for 6:24 should exist")
        targetCell.swipeLeft()

        let deleteButton = app.buttons["Delete"].firstMatch
        // Japanese locale fallback
        let deleteJa = app.buttons["削除"].firstMatch
        if deleteButton.waitForExistence(timeout: 2) {
            deleteButton.tap()
        } else if deleteJa.waitForExistence(timeout: 2) {
            deleteJa.tap()
        } else {
            XCTFail("Delete button should appear after swipe")
        }

        // 6:24 should disappear, 18:00 and 23:44 remain
        XCTAssertFalse(time1.waitForExistence(timeout: 2), "6:24 should be deleted")
        XCTAssertTrue(app.staticTexts["18:00"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["23:44"].waitForExistence(timeout: 2))
    }

    // MARK: - トグルの当たり判定（#349 レビュー）

    /// トグルの枠の左 8pt・上 8pt・下 8pt の外側（行の中）を押しても、
    /// 編集画面に行かずトグルだけが切り替わる。
    func testWiderToggleAreaTogglesWithoutOpeningEditor() {
        app.launchArguments = [
            "-uitest-seed-alarms",
            "-uitest-skip-alarm-sync",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        let toggle = app.switches.matching(identifier: "alarm.toggle").firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 15), app.debugDescription)
        let row = app.switches.matching(identifier: "alarm.row").firstMatch
        XCTAssertTrue(row.exists, app.debugDescription)

        func assertToggles(at point: CGPoint, _ name: String) {
            let before = toggle.value as? String ?? ""
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: point.x, dy: point.y))
                .tap()
            let changed = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value != %@", before),
                object: toggle
            )
            XCTAssertEqual(
                XCTWaiter.wait(for: [changed], timeout: 5),
                .completed,
                "\(name): tapping just outside the switch should toggle it: \(app.debugDescription)"
            )
            XCTAssertFalse(
                app.collectionViews["addAlarm.root"].exists,
                "\(name): must not open the editor: \(app.debugDescription)"
            )
        }

        // スイッチの左 8pt（行の中央の高さ）
        assertToggles(
            at: CGPoint(x: toggle.frame.minX - 8, y: toggle.frame.midY),
            "left"
        )
        // 枠の上・下の外側（行の中）
        assertToggles(
            at: CGPoint(x: toggle.frame.minX - 8, y: toggle.frame.minY - 8),
            "above"
        )
        assertToggles(
            at: CGPoint(x: toggle.frame.minX - 8, y: toggle.frame.maxY + 8),
            "below"
        )

        // 行の左側（時刻）は今までどおり編集に行く。
        let time = app.staticTexts["6:24"]
        XCTAssertTrue(time.waitForExistence(timeout: 5), app.debugDescription)
        time.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            "tapping the time should open the editor: \(app.debugDescription)"
        )
    }
}
