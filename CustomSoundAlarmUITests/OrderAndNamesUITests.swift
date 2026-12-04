import XCTest

/// ライブラリの並び（新しい順）と、同じ名前の番号（#372）。
@MainActor
final class OrderAndNamesUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// 同じ名前の音を2つ取り込む。
    /// 2つ目は「Morning 2」になり、ライブラリの一番上に出る。
    func testNewestImportedSoundIsFirstAndDuplicateGetsNumber() {
        launchForImport(resetSounds: true)
        importMorning()
        app.terminate()

        launchForImport(resetSounds: false)
        importMorning()
        app.terminate()

        app.launchArguments = [
            "-uitest-open-library",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        let library = app.collectionViews["library.root"]
        XCTAssertTrue(library.waitForExistence(timeout: 15), app.debugDescription)

        let newest = app.buttons["Morning 2"]
        let older = app.buttons["Morning"]
        for _ in 0..<10 where !newest.exists || !older.exists {
            library.swipeUp()
        }
        XCTAssertTrue(
            newest.waitForExistence(timeout: 5),
            "the second import should be named Morning 2: \(app.debugDescription)"
        )
        XCTAssertTrue(older.exists, app.debugDescription)
        XCTAssertLessThan(
            newest.frame.minY,
            older.frame.minY,
            "the newest import should be above the older one"
        )
    }

    // MARK: - Helpers

    private func launchForImport(resetSounds: Bool) {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-sound-choice-import",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        if resetSounds {
            app.launchArguments.append("-uitest-reset-sounds")
        }
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )
    }

    private func importMorning() {
        let soundRow = app.descendants(matching: .any)
            .matching(identifier: "addAlarm.soundRow")
            .firstMatch
        for _ in 0..<16 where !soundRow.exists || !soundRow.isHittable {
            app.collectionViews["addAlarm.root"].swipeUp()
        }
        XCTAssertTrue(soundRow.waitForExistence(timeout: 5), app.debugDescription)
        soundRow.tap()

        let choice = app.collectionViews["alarmSoundChoice.root"]
        XCTAssertTrue(choice.waitForExistence(timeout: 15), app.debugDescription)

        let save = app.buttons["audioCrop.cropAndSave"]
        XCTAssertTrue(save.waitForExistence(timeout: 30), app.debugDescription)
        let savable = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"),
            object: save
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [savable], timeout: 30),
            .completed,
            "crop should become savable: \(app.debugDescription)"
        )
        save.tap()

        XCTAssertTrue(
            choice.waitForNonExistence(timeout: 20),
            "sound choice should close after the import: \(app.debugDescription)"
        )
    }
}
