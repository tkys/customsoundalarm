import XCTest

/// 音の画像をあとから変える（#391）。
@MainActor
final class SoundThumbnailChoiceUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func testChangeImageFromTheLongPressMenu() {
        launch([])

        let library = app.collectionViews["library.root"]
        XCTAssertTrue(library.waitForExistence(timeout: 20), app.debugDescription)
        let row = app.buttons["library.sound.ThumbnailSeed.caf"]
        XCTAssertTrue(row.waitForExistence(timeout: 20), app.debugDescription)
        var swipes = 0
        while !row.isHittable && swipes < 10 {
            library.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(row.isHittable, app.debugDescription)

        row.press(forDuration: 1.4)
        let change = app.buttons["画像を変更"]
        XCTAssertTrue(change.waitForExistence(timeout: 10), app.debugDescription)
        let before = app.buttons["library.sound.ThumbnailSeed.caf"].value as? String ?? ""
        XCTAssertFalse(before.isEmpty, "seed should have a thumbnail: \(app.debugDescription)")
        change.tap()

        let candidate = app.buttons["changeImage.candidate.1"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 10), app.debugDescription)
        candidate.tap()

        let changed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value != %@ AND value != ''", before),
            object: row
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [changed], timeout: 10),
            .completed,
            "the row image should change: \(app.debugDescription)"
        )
    }

    /// シート単体（スクショ用の入口）。
    func testOpenSheetDirectly() {
        launch(["-uitest-open-image-change"])
        XCTAssertTrue(
            app.navigationBars["画像を変更"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        XCTAssertTrue(app.buttons["changeImage.candidate.1"].exists, app.debugDescription)
    }

    private func launch(_ extra: [String]) {
        app.launchArguments = [
            "-uitest-seed-thumbnail-candidates",
            "-uitest-open-library",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ] + extra
        app.launch()
    }
}
