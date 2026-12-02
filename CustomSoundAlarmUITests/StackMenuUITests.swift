import XCTest

/// #349: 一覧の長押しメニューの「あと2本」。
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

    private func stackMenuItem() -> XCUIElement {
        app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "5分おき")
        ).firstMatch
    }

    /// 7:00 の行を長押しすると追加のセクションが出て、
    /// いちばん上に「5分おき 7:10・7:15」がある。
    func testLongPressShowsTheStackMenuSection() {
        launch()
        openMenu(onRow: 0)

        let item = stackMenuItem()
        XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(item.label.contains("7:10"), item.label)
        XCTAssertTrue(item.label.contains("7:15"), item.label)
        XCTAssertTrue(
            app.staticTexts["念のため、このあとに追加"].waitForExistence(timeout: 3),
            app.debugDescription
        )
    }

    /// メニューの1つを押すと2本増えて取り消しの帯が出る。取り消すと元に戻る。
    func testMenuAddsTwoAlarmsAndUndoRemovesThem() {
        launch()
        openMenu(onRow: 0)

        let item = stackMenuItem()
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
