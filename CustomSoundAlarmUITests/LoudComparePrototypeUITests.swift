#if DEBUG
import XCTest

/// #295 の試作（爆音の聞き比べ）。DEBUG のみ。
@MainActor
final class LoudComparePrototypeUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE295_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch() {
        app.launchArguments = [
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        app.tabBars.buttons["music.note.list"].tap()
        XCTAssertTrue(
            app.collectionViews["library.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        let row = app.buttons["library.loudCompare"]
        openRow(row)
        XCTAssertTrue(
            app.navigationBars["爆音の聞き比べ"].waitForExistence(timeout: 10),
            app.debugDescription
        )
    }

    private func openRow(_ row: XCUIElement) {
        var swipes = 0
        while (!row.exists || !row.isHittable) && swipes < 12 {
            app.collectionViews["library.root"].swipeUp()
            swipes += 1
        }
        if row.exists {
            row.tap()
        }
    }

    private func waitForTracks(timeout: TimeInterval = 180) -> Bool {
        let standard = app.buttons["loudCompare.track.standard"]
        return standard.waitForExistence(timeout: timeout)
    }

    func testBuildsFiveAndSwitchesWithoutStopping() {
        launch()
        XCTAssertTrue(waitForTracks(), app.debugDescription)
        for kind in ["current", "currentBackup", "standard", "loud", "superLoud"] {
            XCTAssertTrue(
                app.buttons["loudCompare.track.\(kind)"].exists,
                "missing track \(kind): \(app.debugDescription)"
            )
        }

        app.buttons["loudCompare.play"].tap()
        XCTAssertTrue(
            app.staticTexts["再生中"].waitForExistence(timeout: 10),
            app.debugDescription
        )

        // 再生中に切り替えても止まらない
        app.buttons["loudCompare.track.loud"].tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertTrue(app.staticTexts["再生中"].exists, app.debugDescription)

        app.buttons["loudCompare.track.superLoud"].tap()
        Thread.sleep(forTimeInterval: 0.5)
        XCTAssertTrue(app.staticTexts["再生中"].exists, app.debugDescription)
    }

    func testCapturePrototype() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE295_SHOT_DIR が無い") }
        launch()
        XCTAssertTrue(waitForTracks(), app.debugDescription)
        app.buttons["loudCompare.track.loud"].tap()
        app.buttons["loudCompare.play"].tap()
        XCTAssertTrue(
            app.staticTexts["再生中"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        Thread.sleep(forTimeInterval: 1.5)
        // メーターまで見える位置へ
        app.swipeUp()
        Thread.sleep(forTimeInterval: 1.0)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir)
                .appendingPathComponent("loud-compare.png")
        )
    }
}
#endif
