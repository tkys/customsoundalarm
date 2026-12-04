import XCTest

@MainActor
final class PermissionBannerUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// 拒否済みでオンのアラームがあるとき、一覧の一番上に1行出る。
    func testDeniedShowsBannerAtTop() {
        app.launchArguments = [
            "-uitest-seed-enabled-alarms",
            "-uitest-alarm-permission-denied",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()

        let banner = app.staticTexts["alarmList.permissionBanner"]
        XCTAssertTrue(
            banner.waitForExistence(timeout: 15),
            "permission banner should appear: \(app.debugDescription)"
        )
        XCTAssertTrue(
            app.buttons["alarmList.permissionAllow"].exists,
            "allow button should appear: \(app.debugDescription)"
        )

        let alarmTime = app.staticTexts["6:24"]
        XCTAssertTrue(
            alarmTime.waitForExistence(timeout: 10),
            app.debugDescription
        )
        XCTAssertLessThan(
            banner.frame.origin.y,
            alarmTime.frame.origin.y,
            "banner should be above the alarm row"
        )
    }

    /// 許可済みなら出さない。
    func testAuthorizedHidesBanner() {
        app.launchArguments = [
            "-uitest-seed-enabled-alarms",
            "-uitest-alarm-permission-authorized",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["6:24"].waitForExistence(timeout: 15))
        XCTAssertFalse(
            app.staticTexts["alarmList.permissionBanner"].waitForExistence(timeout: 3),
            "banner should be hidden when authorized: \(app.debugDescription)"
        )
    }

    /// denied のときは、設定アプリの前にシートを1枚はさむ（#239）。
    func testDeniedShowsSettingsSheetBeforeOpeningSettings() {
        app.launchArguments = [
            "-uitest-seed-enabled-alarms",
            "-uitest-alarm-permission-denied"
        ]
        app.launch()

        let allow = app.buttons["alarmList.permissionAllow"]
        XCTAssertTrue(allow.waitForExistence(timeout: 15), app.debugDescription)
        allow.tap()

        XCTAssertTrue(
            app.staticTexts["permissionSettings.hint"].waitForExistence(timeout: 10),
            "settings sheet should appear: \(app.debugDescription)"
        )
        XCTAssertTrue(app.buttons["permissionSettings.open"].exists)
    }

    /// 保存直後に、まだ出していない denied なら設定のシートを自動で出す（#383）。
    /// 2回目の保存では出さない。
    func testDeniedAfterSaveShowsSettingsSheetOnlyOnce() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-clear-alarms",
            "-uitest-add-time=07:30",
            "-uitest-save-alarm-disabled",
            "-uitest-alarm-permission-denied",
            "-uitest-reset-permission-after-save",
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
            "settings sheet should appear after saving: \(app.debugDescription)"
        )
        XCTAssertTrue(app.buttons["permissionSettings.open"].exists)

        // シートを閉じる（設定は開かない）
        swipeDownFromSheet()
        XCTAssertTrue(
            app.staticTexts["permissionSettings.hint"].waitForNonExistence(timeout: 5),
            app.debugDescription
        )

        // もう一度保存しても、2回目は出さない
        let add = app.buttons["alarmList.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5), app.debugDescription)
        add.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        app.buttons["addAlarm.save"].tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForNonExistence(timeout: 10),
            app.debugDescription
        )
        XCTAssertFalse(
            app.staticTexts["permissionSettings.hint"].waitForExistence(timeout: 5),
            "the sheet should not appear twice: \(app.debugDescription)"
        )
    }

    private func swipeDownFromSheet() {
        // シートの上端から下へ払う（中身の上だとスクロールになる）
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98))
        start.press(
            forDuration: 0.5,
            thenDragTo: end,
            withVelocity: .slow,
            thenHoldForDuration: 0.3
        )
    }
}
