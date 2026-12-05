import XCTest

/// #399 のスクリーンショット。
/// `TEST_RUNNER_ISSUE399_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue399WaveformScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE399_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureLoadingAndLoaded() throws {
        for dark in [false, true] {
            try capture(dark: dark)
        }
    }

    private func capture(dark: Bool) throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE399_SHOT_DIR が無い") }

        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-slow-waveform",
            dark ? "-uitest-force-dark" : "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()

        let cropButton = app.buttons["audioCrop.cropAndSave"]
        XCTAssertTrue(
            cropButton.waitForExistence(timeout: 25),
            "the crop should open: \(app.debugDescription)"
        )

        // 読み込み中の棒（0.3秒後に出る）
        Thread.sleep(forTimeInterval: 0.9)
        XCTAssertTrue(
            app.descendants(matching: .any)["waveform.loading"].exists,
            "the waveform placeholder should be visible: \(app.debugDescription)"
        )
        save(dir, "loading-\(dark ? "dark" : "light")")

        // 本物の波形に切り替わったあと
        Thread.sleep(forTimeInterval: 10.0)
        XCTAssertFalse(
            app.descendants(matching: .any)["waveform.loading"].exists,
            "the waveform placeholder should be gone: \(app.debugDescription)"
        )
        save(dir, "loaded-\(dark ? "dark" : "light")")

        app.terminate()
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(
            to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        )
    }
}
