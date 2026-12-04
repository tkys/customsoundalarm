import XCTest

/// 音の1行（#387）。プレイリストで行を押すと鳴り、曲を足す画面では ▶︎ だけが鳴る。
@MainActor
final class SoundRowUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    /// プレイリストの曲の行を押すと鳴り、もう一度押すと止まる。
    func testPlaylistTrackRowPlaysAndStops() {
        openPlaylistEditor()

        let row = app.descendants(matching: .any)
            .matching(identifier: "playlist.trackRow.ManySound1.caf")
            .firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        let play = app.buttons["playlist.trackPlay.ManySound1.caf"]
        XCTAssertTrue(play.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(play.label, "試聴")

        row.tap()
        XCTAssertTrue(
            waitForLabel(play, "停止", timeout: 5),
            "tapping the row should start playback: \(app.debugDescription)"
        )

        row.tap()
        XCTAssertTrue(
            waitForLabel(play, "試聴", timeout: 5),
            "tapping the row again should stop playback: \(app.debugDescription)"
        )
    }

    /// 曲を足す画面の ▶︎ は鳴らすだけで、選んだことにはしない。
    func testAddTrackPreviewDoesNotSelect() {
        openPlaylistEditor()
        let add = app.buttons["playlist.addTrack"]
        XCTAssertTrue(add.waitForExistence(timeout: 10), app.debugDescription)
        add.tap()

        let play = app.buttons["playlist.preview.ManySound20.caf"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), app.debugDescription)
        play.tap()

        XCTAssertTrue(
            waitForLabel(play, "停止", timeout: 5),
            "the preview button should play without selecting: \(app.debugDescription)"
        )
        XCTAssertFalse(
            app.images["playlist.trackSelected.ManySound20.caf"].exists,
            "pressing preview must not select the track: \(app.debugDescription)"
        )
        play.tap()
        XCTAssertTrue(waitForLabel(play, "試聴", timeout: 5), app.debugDescription)
    }

    // MARK: - Helpers

    private func openPlaylistEditor() {
        app.launchArguments = [
            "-uitest-seed-many-sounds",
            "-uitest-open-library",
            "-uitest-force-light",
            "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        app.launch()
        let library = app.collectionViews["library.root"]
        XCTAssertTrue(library.waitForExistence(timeout: 25), app.debugDescription)

        let playlist = app.buttons["library.playlist.モーニング"]
        var swipes = 0
        while (!playlist.exists || !playlist.isHittable) && swipes < 30 {
            library.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(playlist.waitForExistence(timeout: 5), app.debugDescription)
        playlist.tap()
        XCTAssertTrue(
            app.textFields["playlist.name"].waitForExistence(timeout: 10),
            app.debugDescription
        )
    }

    private func waitForLabel(
        _ element: XCUIElement,
        _ label: String,
        timeout: TimeInterval
    ) -> Bool {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }
}
