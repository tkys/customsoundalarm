import XCTest

/// #387 の音の1行スクリーンショット。
/// `TEST_RUNNER_ISSUE387_SHOT_DIR=<保存先> xcodebuild test ...` で有効にする。
@MainActor
final class Issue387SoundRowScreenshotUITests: XCTestCase {

    private struct Combo {
        let name: String
        let dark: Bool
        let accessibilitySize: Bool
    }

    private var app: XCUIApplication!
    private var shotDir: String? { ProcessInfo.processInfo.environment["ISSUE387_SHOT_DIR"] }

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
    }

    func testCaptureAll() throws {
        guard let dir = shotDir else { throw XCTSkip("ISSUE387_SHOT_DIR が無い") }
        let combos = [
            Combo(name: "light-default", dark: false, accessibilitySize: false),
            Combo(name: "dark-default", dark: true, accessibilitySize: false),
            Combo(name: "light-ax5", dark: false, accessibilitySize: true),
            Combo(name: "dark-ax5", dark: true, accessibilitySize: true)
        ]
        for combo in combos {
            capture(combo, dir: dir)
        }
    }

    private func capture(_ combo: Combo, dir: String) {
        app.launchArguments = [
            "-uitest-seed-many-sounds",
            "-uitest-open-library",
            combo.dark ? "-uitest-force-dark" : "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        if combo.accessibilitySize {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }
        app.launch()

        let library = app.collectionViews["library.root"]
        XCTAssertTrue(library.waitForExistence(timeout: 30), app.debugDescription)
        settle()
        save(dir, "library-\(combo.name)")
        if combo.accessibilitySize {
            // 最大の文字サイズでは、上の取り込み行を越えて音の行を写す
            library.swipeUp()
            library.swipeUp()
            settle()
            save(dir, "library-sounds-\(combo.name)")
        }

        let playlist = app.buttons["library.playlist.モーニング"]
        var swipes = 0
        while (!playlist.exists || !playlist.isHittable) && swipes < 40 {
            library.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(playlist.waitForExistence(timeout: 10), app.debugDescription)
        playlist.tap()
        XCTAssertTrue(
            app.textFields["playlist.name"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        save(dir, "playlist-\(combo.name)")

        let add = app.buttons["playlist.addTrack"]
        var addSwipes = 0
        while (!add.exists || !add.isHittable) && addSwipes < 20 {
            app.swipeUp()
            addSwipes += 1
        }
        XCTAssertTrue(add.waitForExistence(timeout: 10), app.debugDescription)
        add.tap()
        XCTAssertTrue(
            app.buttons["playlist.track.ManySound20.caf"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        settle()
        save(dir, "addtrack-\(combo.name)")

        app.terminate()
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
