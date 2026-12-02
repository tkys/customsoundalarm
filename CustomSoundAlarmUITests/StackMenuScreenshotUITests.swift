import XCTest

/// #349 の確認用スクリーンショット。`TEST_RUNNER_ISSUE349_SHOT_DIR` のときだけ動く。
@MainActor
final class StackMenuScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE349_SHOT_DIR"] }

    func testCaptureMenuAddAndDuplicate() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE349_SHOT_DIR が無い") }

        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-seed-stack-menu",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()

        let rows = app.switches.matching(identifier: "alarm.row")
        XCTAssertTrue(rows.element(boundBy: 0).waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertEqual(rows.count, 2, app.debugDescription)

        // 1. 7:00 の行の長押しメニュー
        rows.element(boundBy: 0).press(forDuration: 1.4)
        let item = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "5分おき")
        ).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        save(dir, "stack-menu")

        // 2. 押したあと（足した行が光り、取り消しの帯が出ている）
        item.tap()
        // すき間 → 光りの間を細かく撮る（待つと光りが終わる）
        for index in 1...3 {
            Thread.sleep(forTimeInterval: 0.05)
            save(dir, String(format: "stack-added-%02d", index))
        }
        XCTAssertTrue(
            app.buttons["alarm.stackUndo"].exists,
            app.debugDescription
        )
        for index in 4...14 {
            Thread.sleep(forTimeInterval: 0.05)
            save(dir, String(format: "stack-added-%02d", index))
        }

        // 3. 複製した行が光っている所
        let currentRows = app.switches.matching(identifier: "alarm.row")
        XCTAssertTrue(currentRows.count >= 3, app.debugDescription)
        currentRows.element(boundBy: 0).press(forDuration: 1.4)
        let duplicate = app.buttons["複製"]
        XCTAssertTrue(duplicate.waitForExistence(timeout: 8), app.debugDescription)
        duplicate.tap()
        for index in 1...14 {
            Thread.sleep(forTimeInterval: 0.05)
            save(dir, String(format: "stack-duplicated-%02d", index))
        }
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
