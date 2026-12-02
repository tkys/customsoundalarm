import XCTest

/// 「複製」のサブメニューの確認用スクリーンショット。
/// `TEST_RUNNER_DUPLICATE_SUBMENU_SHOT_DIR` を付けたときだけ動く。
@MainActor
final class StackMenuScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? {
        ProcessInfo.processInfo.environment["DUPLICATE_SUBMENU_SHOT_DIR"]
    }

    func testCaptureDuplicateSubmenu() throws {
        guard let dir = shotDir else {
            throw XCTSkip("DUPLICATE_SUBMENU_SHOT_DIR が無い")
        }

        // 1. 長押しした一番上の段（ja）
        launch(language: "ja", locale: "ja_JP")
        openMenu()
        Thread.sleep(forTimeInterval: 0.8)
        save(dir, "menu-ja")

        // 2. 「複製」のサブメニュー（ja）
        openDuplicate()
        Thread.sleep(forTimeInterval: 0.8)
        save(dir, "submenu-ja")

        // 3. 同じもの（en）
        launch(language: "en", locale: "en_US")
        openMenu()
        openDuplicate()
        Thread.sleep(forTimeInterval: 0.8)
        save(dir, "submenu-en")
    }

    private func launch(language: String, locale: String) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-seed-stack-menu",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale
        ]
        app.launch()
        let rows = app.switches.matching(identifier: "alarm.row")
        XCTAssertTrue(rows.element(boundBy: 0).waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertEqual(rows.count, 2, app.debugDescription)
    }

    private func openMenu() {
        let row = app.switches.matching(identifier: "alarm.row").element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.press(forDuration: 1.4)
        XCTAssertTrue(
            app.buttons["複製"].waitForExistence(timeout: 8)
                || app.buttons["Duplicate"].waitForExistence(timeout: 8),
            app.debugDescription
        )
    }

    private func openDuplicate() {
        let duplicate = app.buttons["複製"].exists
            ? app.buttons["複製"]
            : app.buttons["Duplicate"]
        XCTAssertTrue(duplicate.waitForExistence(timeout: 5), app.debugDescription)
        duplicate.tap()
        Thread.sleep(forTimeInterval: 0.5)
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
