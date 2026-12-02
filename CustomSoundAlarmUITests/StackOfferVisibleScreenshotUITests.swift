import XCTest

/// #198: 保存した行がいちばん下のとき、提案のボタンまで見えているかのスクリーンショット。
/// `TEST_RUNNER_STACK_OFFER_VISIBLE_SHOT_DIR` を付けたときだけ動く。
@MainActor
final class StackOfferVisibleScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!

    func testCaptureOfferAtListBottom() throws {
        guard let dir = ProcessInfo.processInfo.environment[
            "STACK_OFFER_VISIBLE_SHOT_DIR"
        ] else {
            throw XCTSkip("STACK_OFFER_VISIBLE_SHOT_DIR が無い")
        }

        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-seed-stack-offer-long",
            "-uitest-add-time-offset=120",
            "-uitest-open-add-alarm",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()

        XCTAssertTrue(
            app.buttons["addAlarm.save"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        app.buttons["addAlarm.save"].tap()
        let offer = app.buttons["alarm.stackOffer"]
        XCTAssertTrue(
            offer.waitForExistence(timeout: 15),
            "offer should appear: \(app.debugDescription)"
        )
        // スクロール・光り・ボタンが出るまで待つ
        Thread.sleep(forTimeInterval: 1.4)
        XCTAssertTrue(offer.isHittable, app.debugDescription)

        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("offer-visible.png")
        )
    }
}
