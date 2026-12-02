import XCTest

/// #349: 一覧の長押しメニュー（「複製」の中に、同じ時刻と、ずらして2本）。
@MainActor
final class StackMenuUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch() {
        app.launchArguments = [
            "-uitest-seed-stack-menu",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(waitForRowCount(2), app.debugDescription)
    }

    private func rows() -> XCUIElementQuery {
        app.switches.matching(identifier: "alarm.row")
    }

    private func waitForRowCount(_ count: Int, timeout: TimeInterval = 15) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == %d", count),
            object: rows()
        )
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    private func openMenu(onRow index: Int) {
        let row = rows().element(boundBy: index)
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.press(forDuration: 1.2)
    }

    private func openDuplicateSubmenu() {
        let duplicate = app.buttons["複製"]
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5), app.debugDescription)
        duplicate.tap()
    }

    /// サブメニューの行は、題（時刻）だけがアクセシビリティのラベルになる。
    private func submenuItem(title: String) -> XCUIElement {
        app.buttons[title]
    }

    /// 7:00 の行を長押しすると「複製」があり、開くと「同じ時刻」と
    /// 「5分ずらして2本（7:10・7:15）」が出る。
    func testLongPressShowsTheDuplicateSubmenu() {
        launch()
        openMenu(onRow: 0)
        openDuplicateSubmenu()

        let same = submenuItem(title: "7:00")
        XCTAssertTrue(same.waitForExistence(timeout: 5), app.debugDescription)

        let item = submenuItem(title: "7:10・7:15")
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.buttons["7:06・7:07"].exists, app.debugDescription)
        XCTAssertTrue(app.buttons["7:15・7:25"].exists, app.debugDescription)
    }

    /// 「同じ時刻」は1行だけ増える（取り消しの帯は出ない）。
    func testSameTimeDuplicateAddsOneRow() {
        launch()
        openMenu(onRow: 0)
        openDuplicateSubmenu()

        let same = submenuItem(title: "7:00")
        XCTAssertTrue(same.waitForExistence(timeout: 5), app.debugDescription)
        same.tap()

        XCTAssertTrue(
            waitForRowCount(3),
            "duplicate should add one row: \(app.debugDescription)"
        )
        XCTAssertFalse(app.buttons["alarm.stackUndo"].exists)
    }

    /// 足した行は、タブを切り替えて戻っても、もう光らない（#349 レビュー）。
    func testAddedRowsDoNotGlowAgainAfterTabSwitching() {
        launch()
        openMenu(onRow: 0)
        openDuplicateSubmenu()

        let item = submenuItem(title: "7:10・7:15")
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        item.tap()
        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].waitForExistence(timeout: 10),
            app.debugDescription
        )

        XCTAssertTrue(
            waitForSpotlight(5),
            "added rows should glow once: \(app.debugDescription)"
        )

        // 光り終わるまで待つ
        XCTAssertTrue(
            waitUntilNoSpotlight(5),
            "the glow should end: \(app.debugDescription)"
        )

        // ライブラリ → アラームを2回。戻るたびに、しばらく光らない。
        for round in 1...2 {
            app.tabBars.buttons["music.note.list"].tap()
            XCTAssertTrue(
                app.collectionViews["library.root"].waitForExistence(timeout: 10),
                app.debugDescription
            )
            app.tabBars.buttons["alarm.fill"].tap()
            XCTAssertTrue(waitForRowCount(4), app.debugDescription)
            XCTAssertTrue(
                waitForNoSpotlight(3),
                "round \(round): added rows should not glow again: \(app.debugDescription)"
            )
        }
    }

    private func spotlightRowCount() -> Int {
        rows().matching(
            NSPredicate(format: "label CONTAINS %@", "spotlight")
        ).count
    }

    /// 指定した時間、光っている行が出るのを待つ。
    private func waitForSpotlight(_ duration: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            if spotlightRowCount() > 0 { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    /// 光っている行が消えるまで待つ。
    private func waitUntilNoSpotlight(_ timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if spotlightRowCount() == 0 { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return spotlightRowCount() == 0
    }

    /// 指定した時間、光っている行が1つも出ないことを確かめる。
    private func waitForNoSpotlight(_ duration: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(duration)
        while Date() < deadline {
            if spotlightRowCount() > 0 { return false }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return true
    }

    /// ずらす行を押すと2本増えて取り消しの帯が出る。取り消すと元に戻る。
    func testSubmenuAddsTwoAlarmsAndUndoRemovesThem() {
        launch()
        openMenu(onRow: 0)
        openDuplicateSubmenu()

        let item = submenuItem(title: "7:10・7:15")
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        item.tap()

        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].waitForExistence(timeout: 10),
            "undo should appear after adding: \(app.debugDescription)"
        )
        XCTAssertTrue(waitForRowCount(4), "expected two more alarms: \(app.debugDescription)")

        app.buttons["alarm.stackUndo"].tap()
        XCTAssertTrue(
            waitForRowCount(2),
            "undo should remove the two added alarms: \(app.debugDescription)"
        )
        XCTAssertFalse(app.buttons["alarm.stackUndo"].exists)
    }
}
