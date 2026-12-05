import XCTest

/// #392 のスクリーンショット。
/// `TEST_RUNNER_ISSUE392_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue392ShortImportScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE392_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureAfterImport() throws {
        try captureAfterImport(dark: false)
        try captureAfterImport(dark: true)
    }

    func testCapturePhotoPicker() throws {
        try capturePhotoPicker(dark: false)
        try capturePhotoPicker(dark: true)
    }

    private func captureAfterImport(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE392_SHOT_DIR が無い") }
        launch(
            dark: dark,
            extra: [
                "-uitest-seed-suggestion",
                "-uitest-seed-alarms",
                "-uitest-open-library",
                "-uitest-library-import-landing"
            ]
        )
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 25),
            app.debugDescription
        )
        XCTAssertTrue(
            app.descendants(matching: .any)["addAlarm.soundName"]
                .waitForExistence(timeout: 10),
            app.debugDescription
        )
        settle()
        save(dir, "after-import-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private func capturePhotoPicker(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE392_SHOT_DIR が無い") }
        launch(dark: dark, extra: ["-uitest-open-add-alarm"])
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 25),
            app.debugDescription
        )

        let soundRow = app.descendants(matching: .any)["addAlarm.soundRow"]
        var swipes = 0
        while (!soundRow.exists || !soundRow.isHittable) && swipes < 16 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        XCTAssertTrue(soundRow.waitForExistence(timeout: 10), app.debugDescription)
        soundRow.tap()
        XCTAssertTrue(
            app.collectionViews["alarmSoundChoice.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        let addVideo = app.buttons["soundPicker.addVideo"]
        XCTAssertTrue(addVideo.waitForExistence(timeout: 10), app.debugDescription)
        addVideo.tap()
        XCTAssertTrue(
            app.buttons["Cancel"].waitForExistence(timeout: 15),
            "the photo picker should open directly: \(app.debugDescription)"
        )
        settle()
        save(dir, "photo-picker-\(dark ? "dark" : "light")")
        app.terminate()
    }

    private func launch(dark: Bool, extra: [String]) {
        app.launchArguments = extra + [
            dark ? "-uitest-force-dark" : "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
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
