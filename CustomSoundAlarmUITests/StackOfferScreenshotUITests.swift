import XCTest

/// #198: 連続アラームの提案と、押したあとの一覧を ja/en・標準/AX5・ライト/ダークで残す。
/// 実行: TEST_RUNNER_STACK_OFFER_SCREENSHOTS=1 を付けて、このテストだけを回す。
@MainActor
final class StackOfferScreenshotUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["STACK_OFFER_SCREENSHOTS"] == "1",
            "Stack offer screenshots run only with TEST_RUNNER_STACK_OFFER_SCREENSHOTS=1"
        )
        continueAfterFailure = false
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCaptureStackOfferScreens() {
        let configurations: [(language: String, locale: String, appearance: String, size: String)] = [
            ("ja", "ja_JP", "light", "standard"),
            ("ja", "ja_JP", "dark", "standard"),
            ("ja", "ja_JP", "light", "ax5"),
            ("ja", "ja_JP", "dark", "ax5"),
            ("en", "en_US", "light", "standard"),
            ("en", "en_US", "dark", "standard"),
            ("en", "en_US", "light", "ax5"),
            ("en", "en_US", "dark", "ax5")
        ]

        for configuration in configurations {
            app?.terminate()
            app = XCUIApplication()
            var arguments = [
                "-uitest-seed-stack-offer",
                "-uitest-add-time-offset=120",
                "-uitest-open-add-alarm",
                "-uitest-skip-alarm-sync",
                "-AppleLanguages", "(\(configuration.language))",
                "-AppleLocale", configuration.locale
            ]
            arguments.append(
                configuration.appearance == "dark" ? "-uitest-force-dark" : "-uitest-force-light"
            )
            if configuration.size == "ax5" {
                arguments += [
                    "-UIPreferredContentSizeCategoryName",
                    "UICTContentSizeCategoryAccessibilityXXXL"
                ]
            }
            app.launchArguments = arguments
            app.launch()

            XCTAssertTrue(
                app.buttons["addAlarm.save"].waitForExistence(timeout: 15),
                app.debugDescription
            )
            app.buttons["addAlarm.save"].tap()
            XCTAssertTrue(
                app.buttons["alarm.stackOffer"].waitForExistence(timeout: 15),
                "offer should appear: \(app.debugDescription)"
            )
            // 提案の行の下端へ寄せる動きが終わってから撮る（#198 レビュー）
            Thread.sleep(forTimeInterval: 0.6)
            snap("\(configuration.language)-\(configuration.appearance)-\(configuration.size)-offer")

            app.buttons["alarm.stackOffer"].tap()
            XCTAssertTrue(
                app.buttons["alarm.stackUndo"].waitForExistence(timeout: 10),
                "undo should appear: \(app.debugDescription)"
            )
            snap("\(configuration.language)-\(configuration.appearance)-\(configuration.size)-added")
        }
    }
}
