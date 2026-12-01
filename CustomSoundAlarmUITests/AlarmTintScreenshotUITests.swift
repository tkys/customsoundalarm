import XCTest

/// #358 の確認用: 鳴っている間のバー（色・スヌーズの記号）を撮る。
/// `TEST_RUNNER_ISSUE358_SHOT_DIR` を付けたときだけ動く。
@MainActor
final class AlarmTintScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE358_SHOT_DIR"] }

    func testCaptureAlarmBar() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE358_SHOT_DIR が無い") }

        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-test-ring-allowed",
            "-uitest-allow-simulator-test-ring",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        allowPermissionIfAsked()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )

        let button = app.descendants(matching: .any)["addAlarm.testRing"]
        var swipes = 0
        while !button.isHittable && swipes < 12 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        XCTAssertTrue(button.isHittable, app.debugDescription)
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        print("RING_TAPPED")

        // 1秒後に鳴る。バーが出ている間を細かく撮る。
        for index in 0..<50 {
            Thread.sleep(forTimeInterval: 0.7)
            save(dir, String(format: "bar-%02d", index))
        }

        // ホームに下げた状態（バナー）も撮る
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        save(dir, "bar-home")
    }

    /// スヌーズ付きの通常アラームを2分後に鳴らし、ロック画面のスヌーズ（zzz）を撮る。
    /// 端末は外からロックする（出力の `ALARM_SAVED` を待ってロックする）。
    func testCaptureSnoozeAlarm() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE358_SHOT_DIR が無い") }
        let fire = Calendar.current.date(byAdding: .minute, value: 2, to: Date())!
        let components = Calendar.current.dateComponents([.hour, .minute], from: fire)
        let hhmm = String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)

        app = XCUIApplication()
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-clear-alarms",
            "-uitest-add-time=\(hhmm)",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        allowPermissionIfAsked()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        let saveButton = app.buttons["addAlarm.save"]
        XCTAssertTrue(saveButton.waitForExistence(timeout: 10), app.debugDescription)
        saveButton.tap()
        print("ALARM_SAVED")

        for index in 0..<75 {
            Thread.sleep(forTimeInterval: 2)
            save(dir, String(format: "snooze-%02d", index))
        }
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
}
