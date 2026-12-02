import XCTest

/// #357 の確認用スクリーンショット（iPhone 17 Pro・ライト）。
///
/// 通常のテスト実行では動かさない。撮るときだけ
/// `TEST_RUNNER_ISSUE357_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
/// 保存先には `audio.m4a`（音声）と `video.mov`（動画）を置いておく。
@MainActor
final class Issue357ScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE357_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
    }

    func testCaptureLight() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE357_SHOT_DIR が無い") }

        // 1. オンボーディング 場面1（上のバーがない）
        launch(["-uitest-fresh-onboarding", "-uitest-force-light"])
        XCTAssertTrue(app.buttons["onboarding.next"].waitForExistence(timeout: 15))
        settle(2)
        save(dir, "onboarding-1")

        // 2. オンボーディング 場面4（上のバーがない）
        app.buttons["onboarding.next"].tap()
        XCTAssertTrue(app.buttons["onboarding.next"].waitForExistence(timeout: 5))
        app.buttons["onboarding.next"].tap()
        XCTAssertTrue(app.buttons["onboarding.continue"].waitForExistence(timeout: 5))
        app.buttons["onboarding.continue"].tap()
        allowPermissionIfAsked()
        XCTAssertTrue(app.buttons["onboarding.source.video"].waitForExistence(timeout: 10))
        settle(2)
        save(dir, "onboarding-4")

        // 3. 音声ファイルの切り取り
        let audio = URL(fileURLWithPath: dir).appendingPathComponent("audio.m4a")
        launch([
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitestCropPath", audio.path,
            "-uitestCropName", "Morning",
            "-uitest-force-light"
        ])
        XCTAssertTrue(
            element("crop.handle.start.overview").waitForExistence(timeout: 30),
            app.debugDescription
        )
        settle(10)
        save(dir, "crop-audio")

        // 4. 動画の切り取り
        let video = URL(fileURLWithPath: dir).appendingPathComponent("video.mov")
        launch([
            "-uitest-open-add-alarm",
            "-uitestVideoCropPath", video.path,
            "-uitest-force-light"
        ])
        XCTAssertTrue(
            element("crop.handle.start.overview").waitForExistence(timeout: 30),
            app.debugDescription
        )
        settle(12)
        save(dir, "crop-video")

        // 5. 取り込みのあと編集画面に戻り、音の行が光っている
        launch([
            "-uitest-open-add-alarm",
            "-uitest-sound-choice-import",
            "-uitest-force-light"
        ])
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))
        element("addAlarm.soundRow").tap()
        let choice = app.collectionViews["alarmSoundChoice.root"]
        XCTAssertTrue(choice.waitForExistence(timeout: 15), app.debugDescription)

        let crop = element("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 25), app.debugDescription)
        let canSave = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"),
            object: crop
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [canSave], timeout: 25),
            .completed,
            "crop should become savable: \(app.debugDescription)"
        )
        crop.tap()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 25), app.debugDescription)

        // 光りは 0.08 秒後から始まり、0.35 秒で立ち上がって 0.4 秒保つ。
        // 戻った直後の数枚を残し、いちばん出ているものを選ぶ。
        save(dir, "import-return-a")
        settle(0.4)
        save(dir, "import-return-b")
        settle(0.4)
        save(dir, "import-return-c")
    }

    /// iPhone SE（第3世代）の音声の切り取り。空きがないので拡大波形は伸びない。
    func testCaptureSEAudio() throws {
        guard let dir = ProcessInfo.processInfo.environment["ISSUE357_SE_SHOT_DIR"] else {
            throw XCTSkip("ISSUE357_SE_SHOT_DIR が無い")
        }
        let audio = URL(fileURLWithPath: dir).appendingPathComponent("audio.m4a")
        launch([
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitestCropPath", audio.path,
            "-uitestCropName", "Morning",
            "-uitest-force-light"
        ])
        XCTAssertTrue(
            element("crop.handle.start.overview").waitForExistence(timeout: 30),
            app.debugDescription
        )
        settle(10)
        save(dir, "crop-audio-se")
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String]) {
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ] + arguments
        app.launch()
        allowPermissionIfAsked()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func allowPermissionIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            for label in ["許可", "Allow", "OK"] where springboard.buttons[label].exists {
                springboard.buttons[label].tap()
                return
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    private func save(_ dir: String, _ name: String) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private func settle(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }
}
