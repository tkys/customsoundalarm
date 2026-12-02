import XCTest

/// 連続アラームの文言（#349 / #198）の確認用スクリーンショット。
/// `TEST_RUNNER_STACK_COPY_SHOT_DIR` を付けたときだけ動く。
@MainActor
final class StackCopyScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? {
        ProcessInfo.processInfo.environment["STACK_COPY_SHOT_DIR"]
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// 長押しメニュー（ja）
    func testCaptureMenu() throws {
        guard let dir = shotDir else { throw XCTSkip("STACK_COPY_SHOT_DIR が無い") }
        launch(
            language: "ja",
            locale: "ja_JP",
            extra: ["-uitest-seed-stack-menu", "-uitest-skip-alarm-sync"]
        )
        let row = app.switches.matching(identifier: "alarm.row").element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 15), app.debugDescription)
        row.press(forDuration: 1.4)
        let item = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "5分おき")
        ).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8), app.debugDescription)
        Thread.sleep(forTimeInterval: 0.8)
        save(dir, "menu-ja")
    }

    /// 保存直後の「あと2本」（ja / en / de / fr）
    func testCaptureOfferButton() throws {
        guard let dir = shotDir else { throw XCTSkip("STACK_COPY_SHOT_DIR が無い") }
        for (language, locale) in [
            ("ja", "ja_JP"),
            ("en", "en_US"),
            ("de", "de_DE"),
            ("fr", "fr_FR")
        ] {
            launch(
                language: language,
                locale: locale,
                extra: [
                    "-uitest-seed-stack-offer",
                    "-uitest-add-time-offset=120",
                    "-uitest-open-add-alarm"
                ]
            )
            XCTAssertTrue(
                app.buttons["addAlarm.save"].waitForExistence(timeout: 15),
                app.debugDescription
            )
            app.buttons["addAlarm.save"].tap()
            XCTAssertTrue(
                app.buttons["alarm.stackOffer"].waitForExistence(timeout: 15),
                "offer should appear: \(app.debugDescription)"
            )
            Thread.sleep(forTimeInterval: 0.8)
            save(dir, "offer-\(language)")
        }
    }

    private func launch(language: String, locale: String, extra: [String]) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-force-light",
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale
        ] + extra
        app.launch()
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
