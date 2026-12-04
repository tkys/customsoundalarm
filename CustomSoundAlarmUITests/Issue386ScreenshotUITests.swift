import XCTest

/// #386 の確認用スクリーンショット。
///
/// `TEST_RUNNER_ISSUE386_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue386ScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE386_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    /// 動画の切り取り画面で × が出ているところ（日本語）。
    func testCaptureVideoCrop() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE386_SHOT_DIR が無い") }
        let video = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/test-video.mp4")
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitestVideoCropPath", video.path,
            "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()

        let name = app.textFields["videoCrop.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 30), app.debugDescription)
        name.tap()
        XCTAssertTrue(
            name.buttons.firstMatch.waitForExistence(timeout: 5),
            name.debugDescription
        )
        settle()
        save(dir, "video-crop-clear")
    }

    /// アラームの名前（右寄せ）で × が出ているところ（日本語）。
    func testCaptureAlarmName() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE386_SHOT_DIR が無い") }
        launchAlarmName(language: "ja", locale: "ja_JP")
        let label = app.textFields["addAlarm.labelRow"]
        XCTAssertTrue(label.waitForExistence(timeout: 10), app.debugDescription)
        label.tap()
        let clear = label.buttons.firstMatch
        XCTAssertTrue(clear.waitForExistence(timeout: 5), label.debugDescription)
        clear.tap()
        label.typeText("朝のジョギング")
        XCTAssertTrue(
            label.buttons.firstMatch.waitForExistence(timeout: 5),
            label.debugDescription
        )
        settle()
        save(dir, "alarm-name-clear")
    }

    /// アラビア語（右から左）で × が左に出るところ。
    func testCaptureArabicVideoCrop() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE386_SHOT_DIR が無い") }
        let video = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/test-video.mp4")
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitestVideoCropPath", video.path,
            "-uitest-force-light",
            "-AppleLanguages", "(ar)", "-AppleLocale", "ar"
        ]
        app.launch()

        let name = app.textFields["videoCrop.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 30), app.debugDescription)
        name.tap()
        XCTAssertTrue(
            name.buttons.firstMatch.waitForExistence(timeout: 5),
            name.debugDescription
        )
        settle()
        save(dir, "video-crop-clear-ar")
    }

    private func launchAlarmName(language: String, locale: String) {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-add-time=07:30",
            "-uitest-save-alarm-disabled",
            "-uitest-force-light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        let more = app.descendants(matching: .any)
            .matching(identifier: "addAlarm.moreRow")
            .firstMatch
        for _ in 0..<6 where !more.exists {
            app.collectionViews["addAlarm.root"].swipeUp()
        }
        XCTAssertTrue(more.waitForExistence(timeout: 5), app.debugDescription)
        more.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.more.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )
    }

    private func settle() {
        Thread.sleep(forTimeInterval: 2.0)
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
