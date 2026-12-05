import XCTest

/// 共有カードの操作（#393）。Share Extension の代わりに DEBUG のプレビューを使う。
@MainActor
final class ShareCardUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func testCardOpensAndDetailsWork() {
        launch()
        XCTAssertTrue(app.buttons["shareCard.create"].waitForExistence(timeout: 30), app.debugDescription)

        let details = app.buttons["shareCard.details"]
        XCTAssertTrue(details.waitForExistence(timeout: 10), app.debugDescription)
        details.tap()

        let monday = app.buttons["shareCard.weekday.2"]
        XCTAssertTrue(monday.waitForExistence(timeout: 5), app.debugDescription)
        monday.tap()
        XCTAssertTrue(
            app.staticTexts["shareCard.repeatSummary"].waitForExistence(timeout: 5),
            app.debugDescription
        )
        XCTAssertTrue(app.switches["shareCard.snooze"].exists, app.debugDescription)
        XCTAssertTrue(app.buttons["shareCard.openApp"].exists, app.debugDescription)

        let play = app.buttons["shareCard.play"]
        XCTAssertTrue(play.exists, app.debugDescription)
        play.tap()
        let pause = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", "一時停止"),
            object: play
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [pause], timeout: 5),
            .completed,
            app.debugDescription
        )
        play.tap()
    }

    func testCreateShowsCompletionText() {
        launch()
        let create = app.buttons["shareCard.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), app.debugDescription)
        create.tap()

        let created = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "created"),
            object: create
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [created], timeout: 10),
            .completed,
            app.debugDescription
        )
    }

    private func launch() {
        let video = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/card-preview.mp4")
        app.launchArguments = [
            "-uitest-open-share-card",
            "-uitestShareCardMediaPath", video.path,
            "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
    }
}
