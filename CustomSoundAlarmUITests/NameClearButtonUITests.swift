import XCTest

/// 入力欄の iOS 標準の × ボタン（#386）。
@MainActor
final class NameClearButtonUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// 動画の切り取り: × で空にすると保存できず、名前を入れ直すと保存できる。
    func testVideoCropNameClearButton() {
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
        XCTAssertTrue(
            name.waitForExistence(timeout: 30),
            "video crop name field should appear: \(app.debugDescription)"
        )
        let save = app.buttons["videoCrop.cropAndSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(save.isEnabled, app.debugDescription)

        name.tap()
        let clear = name.buttons.firstMatch
        XCTAssertTrue(
            clear.waitForExistence(timeout: 5),
            "clear button should appear while editing: \(name.debugDescription)"
        )
        clear.tap()

        XCTAssertEqual(
            name.value as? String,
            "サウンド名",
            "the field should be empty (placeholder only): \(name.debugDescription)"
        )
        XCTAssertFalse(save.isEnabled, "save should be disabled without a name")

        // 空白だけでも保存できない
        name.typeText("   ")
        XCTAssertFalse(
            save.isEnabled,
            "save should stay disabled for spaces only: \(name.debugDescription)"
        )

        name.typeText("朝の音")
        XCTAssertTrue(save.isEnabled, app.debugDescription)

        // 名前を入れ直せば保存できる（切り取り画面が閉じる）
        save.tap()
        XCTAssertTrue(
            name.waitForNonExistence(timeout: 30),
            "saving with a name should close the crop screen: \(app.debugDescription)"
        )
    }

    /// ライブラリの「名前を変更」のアラートにも、同じ × が付く。
    func testRenameAlertHasClearButton() {
        app.launchArguments = [
            "-uitest-open-library",
            "-uitest-seed-one-sound",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["library.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )

        let row = app.buttons["library.sound.UnlockFirst.caf"]
        for _ in 0..<8 where !row.exists {
            app.collectionViews["library.root"].swipeUp()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 5), app.debugDescription)
        row.press(forDuration: 1.0)

        let rename = app.buttons["名前を変更"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5), app.debugDescription)
        rename.tap()

        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.tap()
        XCTAssertTrue(
            field.buttons.firstMatch.waitForExistence(timeout: 5),
            "the alert field should get the clear button: \(field.debugDescription)"
        )
    }
}
