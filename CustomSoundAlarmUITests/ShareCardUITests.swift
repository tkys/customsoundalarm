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

    func testWheelAndStripDraggingDoNotCloseTheCard() {
        launch()
        let create = app.buttons["shareCard.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), app.debugDescription)

        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 10), app.debugDescription)
        dragDown(wheel, by: 140)
        XCTAssertTrue(create.exists, "the wheel must not close the card: \(app.debugDescription)")

        let strip = app.descendants(matching: .any)["shareCard.strip"]
        XCTAssertTrue(strip.waitForExistence(timeout: 5), app.debugDescription)
        dragDown(strip, by: 140)
        XCTAssertTrue(create.exists, "the waveform must not close the card: \(app.debugDescription)")
    }

    func testHeaderSwipeClosesTheCard() {
        launch()
        let create = app.buttons["shareCard.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), app.debugDescription)

        let header = app.descendants(matching: .any).matching(identifier: "shareCard.header").firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5), app.debugDescription)
        dragDown(header, by: 140)

        XCTAssertTrue(
            create.waitForNonExistence(timeout: 5),
            "the header swipe should close the card: \(app.debugDescription)"
        )
    }

    func testOutsideDarkAreaSwipeClosesTheCardButTapDoesNot() {
        launch()
        let create = app.buttons["shareCard.create"]
        XCTAssertTrue(create.waitForExistence(timeout: 30), app.debugDescription)

        let outside = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.5, dy: 0.16)
        )
        outside.tap()
        XCTAssertTrue(create.exists, "tapping outside must not close the card")

        let end = outside.withOffset(CGVector(dx: 0, dy: 140))
        outside.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(
            create.waitForNonExistence(timeout: 5),
            "the outside swipe should close the card: \(app.debugDescription)"
        )
    }

    private func dragDown(_ element: XCUIElement, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: distance))
        start.press(forDuration: 0.1, thenDragTo: end)
    }

}
