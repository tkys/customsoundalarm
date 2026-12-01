import XCTest

@MainActor
final class PlaylistUnlockUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func findElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// 取り込んだ音が1つある状態から2つ目を取り込み、追加画面を閉じると解放が出る。
    /// 「作る」で使うアラームを選ぶシートが開き、選んだアラームがプレイリストになる。
    func testSecondImportUnlocksPlaylistAndAppliesToAlarm() {
        launchSecondImport()
        importSecondSound()
        closeAddScreen()

        let title = findElement("playlistUnlock.title")
        XCTAssertTrue(
            title.waitForExistence(timeout: 15),
            "unlock sheet should appear after leaving the add screen: \(app.debugDescription)"
        )

        app.buttons["playlistUnlock.create"].tap()

        let applyRoot = findElement("playlistApply.root")
        XCTAssertTrue(
            applyRoot.waitForExistence(timeout: 15),
            "the same sheet should switch to choosing alarms: \(app.debugDescription)"
        )
        XCTAssertFalse(
            title.exists,
            "the card should be replaced inside the same sheet: \(app.debugDescription)"
        )

        let applyButton = app.buttons["playlistApply.apply"]
        XCTAssertTrue(applyButton.waitForExistence(timeout: 5))
        XCTAssertFalse(applyButton.isEnabled, "nothing is selected at first")
        XCTAssertEqual(applyButton.label, "0本のアラームで鳴らす")

        selectFirstApplyAlarm()
        XCTAssertTrue(applyButton.isEnabled)
        XCTAssertEqual(applyButton.label, "1本のアラームで鳴らす")
        applyButton.tap()
        waitForDisappearance(applyRoot)

        let row = app.switches.matching(identifier: "alarm.row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(
            row.label.contains("マイプレイリスト"),
            "the alarm should use the created playlist: \(row.label)"
        )
    }

    /// 鳴った記録が無いうちは、2つ目の取り込みのカードを出さない（#324）。
    func testSecondImportDoesNotShowUnlockBeforeAnAlarmFires() {
        app.launchArguments = [
            "-uitest-seed-one-sound",
            "-uitest-clear-alarm-history",
            "-uitest-playlist-unlock",
            "-uitest-force-light",
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-quiet-crop",
            "-uitest-disable-new-alarm"
        ]
        app.launch()

        importSecondSound()
        closeAddScreen()

        XCTAssertFalse(
            findElement("playlistUnlock.title").waitForExistence(timeout: 5),
            "unlock should wait until an alarm has fired: \(app.debugDescription)"
        )
    }

    /// 待ちは起動をまたいで残り、鳴った記録ができた次の起動で出る（#324）。
    func testSecondImportUnlockWaitsAcrossRelaunches() {
        app.launchArguments = [
            "-uitest-seed-one-sound",
            "-uitest-clear-alarm-history",
            "-uitest-playlist-unlock",
            "-uitest-force-light",
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-quiet-crop",
            "-uitest-disable-new-alarm"
        ]
        app.launch()
        importSecondSound()
        closeAddScreen()
        XCTAssertFalse(
            findElement("playlistUnlock.title").waitForExistence(timeout: 3),
            "unlock should not appear before an alarm fires: \(app.debugDescription)"
        )

        app.terminate()
        app.launchArguments = ["-uitest-playlist-unlock", "-uitest-force-light"]
        app.launch()
        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            app.debugDescription
        )
        XCTAssertFalse(
            findElement("playlistUnlock.title").waitForExistence(timeout: 3),
            "the pending card should still wait after a relaunch: \(app.debugDescription)"
        )

        app.terminate()
        app.launchArguments = [
            "-uitest-playlist-unlock",
            "-uitest-force-light",
            "-uitest-seed-alarm-fired"
        ]
        app.launch()
        XCTAssertTrue(
            findElement("playlistUnlock.title").waitForExistence(timeout: 15),
            "the pending card should appear after an alarm has fired: \(app.debugDescription)"
        )
    }

    private func launchSecondImport() {
        app.launchArguments = [
            "-uitest-seed-one-sound",
            "-uitest-seed-alarm-fired",
            "-uitest-playlist-unlock",
            "-uitest-force-light",
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-quiet-crop",
            "-uitest-disable-new-alarm"
        ]
        app.launch()
    }

    private func importSecondSound() {
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))
        let crop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 20), app.debugDescription)
        crop.tap()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))
        // 切り取りシートの閉じるアニメーション中はタップが吸われる
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func closeAddScreen() {
        app.buttons["addAlarm.save"].tap()
        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            "add screen should close after save: \(app.debugDescription)"
        )
    }

    /// 保存せずに追加画面を閉じる。取り込んだ音だけが残り、アラームは0本のまま。
    private func cancelAddScreenWithoutSaving() {
        app.buttons["addAlarm.cancel"].tap()
        let discard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "破棄", "Discard")
        ).firstMatch
        if discard.waitForExistence(timeout: 5) {
            discard.tap()
        }
        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            "add screen should close without saving: \(app.debugDescription)"
        )
    }

    // MARK: - 既存の人への起動時カード (#280 / #338)

    /// 2つ以上取り込んでいてプレイリストがない既存の人でも、起動時には出ない（#338）。
    func testExistingUserDoesNotGetUnlockAtLaunch() {
        app.launchArguments = existingUserArguments(seeding: ["-uitest-seed-existing-unlock"])
        app.launch()

        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            "alarm list should appear: \(app.debugDescription)"
        )
        XCTAssertFalse(
            findElement("playlistUnlock.title").waitForExistence(timeout: 5),
            "the startup card should be off for existing users: \(app.debugDescription)"
        )
    }

    /// 2つ目の取り込みから「あとで」で閉じたら、アラームの音は変わらない。
    func testSecondImportApplyLaterKeepsAlarmSound() {
        launchSecondImport()
        importSecondSound()
        closeAddScreen()

        let title = findElement("playlistUnlock.title")
        XCTAssertTrue(
            title.waitForExistence(timeout: 15),
            "unlock sheet should appear after leaving the add screen: \(app.debugDescription)"
        )

        let row = app.switches.matching(identifier: "alarm.row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(
            row.label.contains("Quiet"),
            "the saved alarm should still use the imported sound: \(row.label)"
        )
        XCTAssertFalse(row.label.contains("マイプレイリスト"), row.label)

        app.buttons["playlistUnlock.create"].tap()

        let applyRoot = findElement("playlistApply.root")
        XCTAssertTrue(
            applyRoot.waitForExistence(timeout: 15),
            "the same sheet should switch to choosing alarms: \(app.debugDescription)"
        )
        selectFirstApplyAlarm()
        app.buttons["playlistApply.later"].tap()
        waitForDisappearance(applyRoot)

        XCTAssertTrue(row.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(
            row.label.contains("Quiet"),
            "later should not change the alarm sound: \(row.label)"
        )
        XCTAssertFalse(
            row.label.contains("マイプレイリスト"),
            "later should not apply the playlist: \(row.label)"
        )
    }

    /// 2つ目の取り込みのあと、アラームが0本ならシートではなく追加画面を開き、
    /// 作ったプレイリストが選ばれている（#338）。
    func testSecondImportWithNoAlarmsOpensAddScreen() {
        launchSecondImport()
        importSecondSound()
        cancelAddScreenWithoutSaving()

        let title = findElement("playlistUnlock.title")
        XCTAssertTrue(
            title.waitForExistence(timeout: 15),
            "unlock sheet should appear after closing the add screen: \(app.debugDescription)"
        )
        app.buttons["playlistUnlock.create"].tap()

        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            "add screen should open when there are no alarms: \(app.debugDescription)"
        )
        let soundName = findElement("addAlarm.soundName")
        XCTAssertTrue(soundName.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(soundName.label, "マイプレイリスト")
    }

    func testExistingUserUnlockDoesNotShowForOneSound() {
        assertUnlockDoesNotAppear(seeding: "-uitest-seed-existing-unlock-one-sound")
    }

    func testExistingUserUnlockDoesNotShowWhenPlaylistExists() {
        assertUnlockDoesNotAppear(seeding: "-uitest-seed-existing-unlock-playlist")
    }

    func testExistingUserUnlockDoesNotShowWhenAlreadyShown() {
        assertUnlockDoesNotAppear(seeding: "-uitest-seed-existing-unlock-shown")
    }

    /// ライブラリの提案の1行から作ったときも、同じシートが出る。
    func testLibrarySuggestionCreateShowsPlaylistApply() {
        app.launchArguments = [
            "-uitest-playlist-unlock",
            "-uitest-force-light",
            "-uitest-open-library",
            "-uitest-seed-existing-unlock-shown",
            "-uitest-seed-existing-unlock-alarm"
        ]
        app.launch()

        let suggestion = findElement("library.playlistSuggestion")
        XCTAssertTrue(
            suggestion.waitForExistence(timeout: 15),
            "library suggestion should exist: \(app.debugDescription)"
        )
        suggestion.tap()

        XCTAssertTrue(
            findElement("playlistApply.root").waitForExistence(timeout: 15),
            "apply sheet should appear after the suggestion creates a playlist: \(app.debugDescription)"
        )
    }

    private func existingUserArguments(seeding: [String]) -> [String] {
        ["-uitest-playlist-unlock", "-uitest-force-light"] + seeding
    }

    private func selectFirstApplyAlarm() {
        let row = app.buttons.matching(identifier: "playlistApply.alarm").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        row.tap()
    }

    private func assertUnlockDoesNotAppear(seeding: String) {
        app.launchArguments = existingUserArguments(seeding: [seeding])
        app.launch()

        XCTAssertTrue(
            app.buttons["alarmList.add"].waitForExistence(timeout: 15),
            "alarm list should appear: \(app.debugDescription)"
        )
        XCTAssertFalse(
            findElement("playlistUnlock.title").waitForExistence(timeout: 5),
            "unlock should not appear for this state: \(app.debugDescription)"
        )
    }

    private func waitForDisappearance(_ element: XCUIElement, timeout: TimeInterval = 5) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [expectation], timeout: timeout),
            .completed,
            "element should disappear: \(element)"
        )
    }
}
