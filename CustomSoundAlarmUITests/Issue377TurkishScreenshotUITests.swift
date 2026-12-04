import XCTest

/// #377 のトルコ語スクリーンショット。
///
/// `TEST_RUNNER_ISSUE377_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue377TurkishScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE377_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureAlarmList() throws {
        try launch(["-uitest-seed-alarms", "-uitest-alarm-permission-authorized",
                    "-uitest-skip-alarm-sync"])
        XCTAssertTrue(app.staticTexts["06:24"].waitForExistence(timeout: 15), app.debugDescription)
        settle()
        try save("alarm-list")
    }

    func testCaptureAddAlarm() throws {
        try launch(["-uitest-open-add-alarm", "-uitest-add-time=07:30",
                    "-uitest-save-alarm-disabled"])
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        try save("add-alarm")
    }

    func testCaptureLibrary() throws {
        try launch(["-uitest-open-library", "-uitest-seed-store"])
        XCTAssertTrue(
            app.collectionViews["library.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        try save("library")
    }

    func testCaptureSettings() throws {
        try launch(["-uitest-seed-alarms", "-uitest-alarm-permission-authorized",
                    "-uitest-skip-alarm-sync"])
        let settings = app.buttons["alarmList.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15), app.debugDescription)
        settings.tap()
        XCTAssertTrue(
            app.collectionViews["settings.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        settle()
        try save("settings")
    }

    func testCaptureOnboarding() throws {
        try launch(["-uitest-fresh-onboarding"])
        XCTAssertTrue(
            app.buttons["onboarding.next"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        try save("onboarding")
    }

    private func launch(_ extra: [String]) {
        app.launchArguments = extra + [
            "-uitest-force-light",
            "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"
        ]
        app.launch()
    }

    private func settle() {
        Thread.sleep(forTimeInterval: 1.2)
    }

    private func save(_ name: String) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE377_SHOT_DIR が無い") }
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
