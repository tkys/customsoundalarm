import XCTest

/// #391 のスクリーンショット。
/// `TEST_RUNNER_ISSUE391_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue391ThumbnailScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE391_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureAll() throws {
        for dark in [false, true] {
            try captureMenu(dark: dark)
            try captureSheet(dark: dark)
            try captureAfter(dark: dark)
        }
    }

    private func captureMenu(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE391_SHOT_DIR が無い") }
        launch(dark: dark, extra: [])
        let row = try libraryRow()
        row.press(forDuration: 1.4)
        XCTAssertTrue(
            app.buttons["画像を変更"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        settle()
        save(dir, "menu-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private func captureSheet(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE391_SHOT_DIR が無い") }
        launch(dark: dark, extra: ["-uitest-open-image-change"])
        XCTAssertTrue(
            app.navigationBars["画像を変更"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        save(dir, "sheet-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private func captureAfter(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE391_SHOT_DIR が無い") }
        launch(dark: dark, extra: [])
        _ = try libraryRow()
        app.buttons["library.sound.ThumbnailSeed.caf"].press(forDuration: 1.4)
        let change = app.buttons["画像を変更"]
        XCTAssertTrue(change.waitForExistence(timeout: 10), app.debugDescription)
        change.tap()
        let candidate = app.buttons["changeImage.candidate.1"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 10), app.debugDescription)
        candidate.tap()
        XCTAssertTrue(
            app.navigationBars["画像を変更"].waitForNonExistence(timeout: 10),
            app.debugDescription
        )
        settle()
        save(dir, "after-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private func libraryRow() throws -> XCUIElement {
        let library = app.collectionViews["library.root"]
        XCTAssertTrue(library.waitForExistence(timeout: 20), app.debugDescription)
        let row = app.buttons["library.sound.ThumbnailSeed.caf"]
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        var swipes = 0
        while !row.isHittable && swipes < 10 {
            library.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(row.isHittable, app.debugDescription)
        return row
    }

    private func launch(dark: Bool, extra: [String]) {
        app.launchArguments = [
            "-uitest-seed-thumbnail-candidates",
            "-uitest-open-library",
            dark ? "-uitest-force-dark" : "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ] + extra
        app.launch()
    }

    private func settle() {
        Thread.sleep(forTimeInterval: 1.2)
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
