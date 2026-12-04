import XCTest

/// #383 の確認用スクリーンショット。
///
/// 通常のテスト実行では動かさない。撮るときだけ
/// `ISSUE383_SHOT_DIR=<保存先> ISSUE383_SHOT_PREFIX=<名前> xcodebuild test ...` で有効にする。
@MainActor
final class Issue383ScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE383_SHOT_DIR"] }
    private var prefix: String {
        ProcessInfo.processInfo.environment["ISSUE383_SHOT_PREFIX"] ?? "iphone390"
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureLight() throws {
        try capture(light: true)
    }

    func testCaptureDark() throws {
        try capture(light: false)
    }

    private func capture(light: Bool) throws {
        guard let dir = shotDir else {
            throw XCTSkip("ISSUE383_SHOT_DIR が無い")
        }
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-seed-alarms",
            "-uitest-add-time=07:30",
            "-uitest-save-alarm-disabled",
            "-uitest-alarm-permission-denied",
            "-uitest-reset-permission-after-save",
            light ? "-uitest-force-light" : "-uitest-force-dark",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()

        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        app.buttons["addAlarm.save"].tap()
        XCTAssertTrue(
            app.staticTexts["permissionSettings.hint"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        Thread.sleep(forTimeInterval: 1.2)

        let name = "\(prefix)-\(light ? "light" : "dark")-after-save"
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
