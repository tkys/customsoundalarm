import XCTest
import UIKit

/// #393 の共有カードのスクリーンショット。
/// `TEST_RUNNER_ISSUE393_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue393ShareCardScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE393_SHOT_DIR"] }
    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureAll() throws {
        for dark in [false, true] {
            try capture(dark: dark)
        }
    }

    private func capture(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE393_SHOT_DIR が無い") }
        launch(dark: dark)

        XCTAssertTrue(
            app.buttons["shareCard.create"].waitForExistence(timeout: 35),
            app.debugDescription
        )
        Thread.sleep(forTimeInterval: 2.0)
        save(dir, "card-\(suffix)-\(dark ? "dark" : "light")")

        let details = app.buttons["shareCard.details"]
        XCTAssertTrue(details.waitForExistence(timeout: 10), app.debugDescription)
        details.tap()
        Thread.sleep(forTimeInterval: 0.7)
        save(dir, "details-\(suffix)-\(dark ? "dark" : "light")")

        // 詳しく設定を閉じてから、完了の途中を撮る
        details.tap()
        Thread.sleep(forTimeInterval: 0.5)
        let create = app.buttons["shareCard.create"]
        create.tap()
        let created = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "created"),
            object: create
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [created], timeout: 10),
            .completed,
            app.debugDescription
        )
        Thread.sleep(forTimeInterval: 0.12)
        save(dir, "completion-\(suffix)-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private var suffix: String { isPad ? "ipad" : "iphone" }

    private func launch(dark: Bool) {
        let video = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/card-preview.mp4")
        app.launchArguments = [
            "-uitest-open-share-card",
            "-uitestShareCardMediaPath", video.path,
            dark ? "-uitest-force-dark" : "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
