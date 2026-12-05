import XCTest

@MainActor
final class AddAlarmRedesignUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func findElement(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func launchAdd() {
        app.launchArguments = ["-uitest-open-add-alarm"]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            "add screen should appear: \(app.debugDescription)"
        )
    }

    private func openSoundChoice() -> XCUIElement {
        let soundRow = findElement("addAlarm.soundRow")
        var swipes = 0
        while (!soundRow.exists || !soundRow.isHittable) && swipes < 16 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        XCTAssertTrue(
            soundRow.waitForExistence(timeout: 5),
            "sound row should exist: \(app.debugDescription)"
        )
        soundRow.tap()

        let choice = app.collectionViews["alarmSoundChoice.root"]
        XCTAssertTrue(
            choice.waitForExistence(timeout: 15),
            "sound choice should open: \(app.debugDescription)"
        )
        return choice
    }

    /// 追加画面 → サウンド → 動画から音声を追加 で、取り込み画面が開いたまま残ること。
    /// 1.8.1 では取り込みのシートが各セクションに複製され、開いた直後に
    /// アラームの追加画面ごと閉じて一覧に戻っていた（実機で再現）。
    func testAddVideoFromSoundChoiceKeepsImportOpen() {
        launchAdd()
        _ = openSoundChoice()

        let addVideo = app.buttons["soundPicker.addVideo"]
        XCTAssertTrue(addVideo.waitForExistence(timeout: 10))
        addVideo.tap()

        let importRoot = findElement("videoImport.root")
        XCTAssertTrue(
            importRoot.waitForExistence(timeout: 10),
            "video import should open: \(app.debugDescription)"
        )
        // 開いた直後に閉じないこと（不具合は1秒以内に起きていた）
        Thread.sleep(forTimeInterval: 3.0)
        XCTAssertTrue(importRoot.exists, "video import should stay open: \(app.debugDescription)")
    }

    /// #357: 音を選ぶ画面で取り込みを保存したら、シートが閉じきってから
    /// 音を選ぶ画面も閉じ、編集画面へ戻る。キャンセルでは戻らない。
    func testImportedSoundReturnsToEditor() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-sound-choice-import"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let choice = openSoundChoice()
        let crop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 20), app.debugDescription)
        let canSave = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"),
            object: crop
        )
        XCTAssertEqual(
            XCTWaiter.wait(for: [canSave], timeout: 20),
            .completed,
            "crop should become savable: \(app.debugDescription)"
        )
        crop.tap()

        // 音を選ぶ画面が閉じ、編集画面に戻る（保存したので戻る）
        XCTAssertTrue(
            choice.waitForNonExistence(timeout: 20),
            "sound choice should close after the import: \(app.debugDescription)"
        )
        XCTAssertTrue(
            findElement("addAlarm.soundRow").waitForExistence(timeout: 10),
            "editor should be back: \(app.debugDescription)"
        )
    }

    /// #196: 音を選ぶ画面で行をタップすると、選ばれて再生中になる。
    /// 同じ行をもう一度タップすると止まり、選択は残る。
    func testSoundRowTapSelectsAndPreviews() {
        launchAdd()
        let choice = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        scrollTo(standard, in: choice)
        standard.tap()

        let row = app.buttons["library.preset.PresetMarimba.caf"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "standard row should appear")
        let preview = app.buttons["soundPicker.preview.PresetMarimba.caf"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "play button should exist")
        // 前回保存した音が初期選択になる（#6）。既定の音に戻してから確かめる
        let defaultRow = app.buttons["library.preset.default"]
        XCTAssertTrue(defaultRow.waitForExistence(timeout: 5), "default row should appear")
        defaultRow.tap()
        XCTAssertFalse(row.isSelected, "not selected before tap")
        XCTAssertTrue(waitForPreviewLabel(preview, playing: false), "preview should be idle")

        row.tap()
        XCTAssertTrue(row.isSelected, "tapping a row should select it: \(app.debugDescription)")
        XCTAssertTrue(waitForPreviewLabel(preview, playing: true), "preview should start")

        // 同じ行の再タップで止める（選択はそのまま）
        row.tap()
        XCTAssertTrue(row.isSelected, "selection should stay after stop")
        XCTAssertTrue(waitForPreviewLabel(preview, playing: false), "preview should stop")
    }

    /// #196 レビュー: プレイリストを選んだあと、音の行をタップすると音に切り替わる。
    func testTappingSoundRowSwitchesFromPlaylistToSound() {
        app.launchArguments = ["-uitest-open-add-alarm", "-uitest-seed-design-audit"]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let soundRow = findElement("addAlarm.soundRow")
        _ = openSoundChoice()

        let playlist = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "alarmSoundChoice.playlist.")
        ).firstMatch
        XCTAssertTrue(
            playlist.waitForExistence(timeout: 10),
            "playlist should exist: \(app.debugDescription)"
        )
        // 並び順に頼らず、押した行の識別子から名前を取る（#405）
        let playlistName = playlist.identifier
            .replacingOccurrences(of: "alarmSoundChoice.playlist.", with: "")
        XCTAssertFalse(playlistName.isEmpty, app.debugDescription)
        playlist.tap()

        XCTAssertTrue(soundRow.waitForExistence(timeout: 10), "should return to add screen")
        XCTAssertTrue(
            soundRow.label.contains(playlistName),
            "playlist should be selected: \(soundRow.label)"
        )

        let choice = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        scrollTo(standard, in: choice)
        standard.tap()
        let sound = app.buttons["library.preset.PresetMarimba.caf"]
        XCTAssertTrue(sound.waitForExistence(timeout: 10))
        // 行の読み上げには長さも入るので、名前の部分だけを見る（#405）
        let soundName = sound.label
            .split(whereSeparator: { $0 == "、" || $0 == "," })
            .first.map(String.init) ?? sound.label
        sound.tap()
        closeStandardSoundsSheet()

        // 選んでも閉じない（#196）。戻って追加画面の表示を確認する
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(soundRow.waitForExistence(timeout: 10))
        XCTAssertTrue(
            soundRow.label.contains(soundName),
            "sound should replace the playlist: \(soundRow.label)"
        )
        XCTAssertFalse(
            soundRow.label.contains(playlistName),
            "playlist name should be gone: \(soundRow.label)"
        )
    }

    private func scrollTo(_ element: XCUIElement, in container: XCUIElement) {
        var swipes = 0
        while (!element.exists || !element.isHittable) && swipes < 10 {
            container.swipeUp()
            swipes += 1
        }
    }

    private func closeStandardSoundsSheet() {
        for label in ["Close", "閉じる"] {
            if app.buttons[label].waitForExistence(timeout: 2) {
                app.buttons[label].tap()
                return
            }
        }
    }

    /// 追加画面から「その他」を開く。
    private func openMoreScreen() {
        let more = findElement("addAlarm.moreRow")
        scrollTo(more, in: app.collectionViews["addAlarm.root"])
        XCTAssertTrue(more.waitForExistence(timeout: 5), app.debugDescription)
        more.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.more.root"].waitForExistence(timeout: 10),
            "more screen should open: \(app.debugDescription)"
        )
    }

    /// 「その他」から追加画面へ戻る。
    private func closeMoreScreen() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            "editor should come back: \(app.debugDescription)"
        )
    }

    /// 音を選んで追加画面へ戻る（標準の音のシート）。
    private func selectSound(_ identifier: String) {
        _ = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        XCTAssertTrue(standard.waitForExistence(timeout: 10), app.debugDescription)
        standard.tap()

        let row = app.buttons[identifier]
        XCTAssertTrue(
            row.waitForExistence(timeout: 10),
            "\(identifier) should exist: \(app.debugDescription)"
        )
        row.tap()
        closeStandardSoundsSheet()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            "editor should come back: \(app.debugDescription)"
        )
    }

    /// 再生中は再生ボタンのラベルが「停止 / Stop」に変わる（#196）。
    private func waitForPreviewLabel(_ element: XCUIElement, playing: Bool) -> Bool {
        let labels = playing ? ["停止", "Stop"] : ["試聴", "Preview"]
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label IN %@", labels),
            object: element
        )
        return XCTWaiter.wait(for: [expectation], timeout: 5) == .completed
    }

    /// #392: 「動画から音声を追加」は、写真かファイルかを聞かずに写真の一覧を直接出す。
    func testVideoImportOpensPhotoPickerDirectly() {
        launchAdd()
        _ = openSoundChoice()

        let addVideo = app.buttons["soundPicker.addVideo"]
        XCTAssertTrue(addVideo.waitForExistence(timeout: 10))
        addVideo.tap()

        XCTAssertTrue(
            app.buttons["Cancel"].waitForExistence(timeout: 10),
            "photo picker should open directly: \(app.debugDescription)"
        )
        XCTAssertFalse(
            app.buttons["videoImport.source.photo"].isHittable,
            "the source rows should not be in front of the photo picker"
        )
    }

    /// #200 レビュー / #392: 写真の一覧を閉じたあとは、画面内の2行からもう一度開ける。
    func testPhotoPickerCanReopenFromSourceRows() {
        launchAdd()
        _ = openSoundChoice()
        let addVideo = app.buttons["soundPicker.addVideo"]
        XCTAssertTrue(addVideo.waitForExistence(timeout: 10))
        addVideo.tap()

        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(
            cancel.waitForExistence(timeout: 10),
            "photo picker should open: \(app.debugDescription)"
        )
        cancel.tap()

        let photo = app.buttons["videoImport.source.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10), app.debugDescription)
        photo.tap()
        XCTAssertTrue(
            cancel.waitForExistence(timeout: 10),
            "photo picker should open again: \(app.debugDescription)"
        )
        cancel.tap()
    }

    func testSoundChoicePlaylistSuggestionCreatesAndSelects() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-seed-suggestion"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let soundRow = findElement("addAlarm.soundRow")
        let choice = openSoundChoice()
        XCTAssertFalse(app.staticTexts["playlist.empty.explanation"].exists)
        XCTAssertFalse(app.buttons["alarmSoundChoice.addPlaylist"].exists)

        let suggestion = app.buttons["alarmSoundChoice.playlistSuggestion"]
        scrollTo(suggestion, in: choice)
        XCTAssertTrue(
            suggestion.waitForExistence(timeout: 10),
            "suggestion should appear: \(app.debugDescription)"
        )
        suggestion.tap()

        XCTAssertTrue(soundRow.waitForExistence(timeout: 10), "should return to add screen")
        XCTAssertTrue(
            soundRow.label.contains("My Playlist") || soundRow.label.contains("マイプレイリスト"),
            "created playlist should be selected: \(soundRow.label)"
        )

        _ = openSoundChoice()
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "alarmSoundChoice.playlist.")
            ).firstMatch.waitForExistence(timeout: 10),
            "created playlist row should replace the suggestion"
        )
        XCTAssertFalse(app.buttons["alarmSoundChoice.playlistSuggestion"].exists)
    }

    func testSoundChoicePlaylistsShowRowsAndAddButton() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-seed-design-audit"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        _ = openSoundChoice()
        XCTAssertFalse(app.staticTexts["playlist.empty.explanation"].exists)
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "alarmSoundChoice.playlist.")
            ).firstMatch.waitForExistence(timeout: 10)
        )
        XCTAssertTrue(app.buttons["alarmSoundChoice.addPlaylist"].exists)
        XCTAssertTrue(app.buttons["library.standardSounds"].exists)
    }

    func testSoundChoicePlaylistSuggestionAtAccessibilitySize() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-seed-suggestion",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let choice = openSoundChoice()
        let suggestion = app.buttons["alarmSoundChoice.playlistSuggestion"]
        scrollTo(suggestion, in: choice)
        XCTAssertTrue(suggestion.waitForExistence(timeout: 10))
        XCTAssertFalse(
            suggestion.label.hasSuffix("…"),
            "AX5 suggestion should not be truncated: \(suggestion.label)"
        )
    }

    func testStandardSoundsRowOpensAndSelects() {
        launchAdd()
        _ = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        XCTAssertTrue(
            standard.waitForExistence(timeout: 10),
            "standard row should appear: \(app.debugDescription)"
        )
        standard.tap()

        let row = app.buttons["library.preset.PresetMarimba.caf"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "standard list should open")
        row.tap()
        XCTAssertTrue(row.isSelected, "tapping a standard sound should select it")
        closeStandardSoundsSheet()

        XCTAssertTrue(standard.waitForExistence(timeout: 10))
        XCTAssertTrue(
            standard.label.contains("Marimba") || standard.label.contains("マリンバ"),
            "selected standard name should appear on the row: \(standard.label)"
        )
    }

    func testOversleepDetailsAppearOnlyWhenOn() {
        launchAdd()

        app.swipeUp()
        let toggle = findElement("addAlarm.backupToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "backup toggle should exist")
        XCTAssertFalse(findElement("addAlarm.backupMinutes").exists, "off: minutes must be hidden")
        XCTAssertFalse(findElement("addAlarm.backupTestRing").exists, "off: trial must be hidden")
        XCTAssertFalse(
            findElement("addAlarm.backupDescription").exists,
            "off: the time line must be hidden"
        )

        toggle.tap()

        // #290: トグル直下は「鳴る時刻の1文 + 試す」の1行（長い説明はⓘへ）
        let description = findElement("addAlarm.backupDescription")
        XCTAssertTrue(description.waitForExistence(timeout: 3))
        XCTAssertTrue(findElement("addAlarm.backupMinutes").waitForExistence(timeout: 3))

        let backupTestRing = findElement("addAlarm.backupTestRing")
        var swipes = 0
        while (!backupTestRing.exists || !backupTestRing.isHittable) && swipes < 6 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        XCTAssertTrue(backupTestRing.waitForExistence(timeout: 3))
        XCTAssertLessThan(
            abs(description.frame.midY - backupTestRing.frame.midY),
            24,
            "『試す』は説明の1文と同じ行の右に置く"
        )
    }

    /// #211 レビュー: 寝過ごし防止がスヌーズより先に鳴るときは、画面に警告を出す。
    func testOversleepWarningShowsWhenBackupBeforeSnooze() {
        app.launchArguments = [
            "-uitest-seed-backup-warning",
            "-uitest-open-edit-alarm",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )

        let warning = findElement("addAlarm.backupBeforeSnooze")
        var swipes = 0
        while (!warning.exists || !warning.isHittable) && swipes < 12 {
            app.collectionViews["addAlarm.root"].swipeUp()
            swipes += 1
        }
        XCTAssertTrue(warning.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(warning.label, "This rings before your snooze ends.")
        // 5分後の実時刻（7:00 → 7:05）が出ている＝旧データの5分も表示できている
        XCTAssertTrue(
            findElement("addAlarm.backupDescription").label.contains("7:05"),
            findElement("addAlarm.backupDescription").label
        )
    }

    func testOnlyOneTestRingButton() {
        launchAdd()
        let testRing = findElement("addAlarm.testRing")
        scrollTo(testRing, in: app.collectionViews["addAlarm.root"])
        XCTAssertTrue(
            testRing.waitForExistence(timeout: 10),
            "ring now row should appear: \(app.debugDescription)"
        )
        XCTAssertEqual(
            app.buttons.matching(identifier: "addAlarm.testRing").count,
            1,
            "今すぐ鳴らすは1つだけ"
        )
    }

    /// 音をまだ選んでいない新規作成画面に、音量を上げたお知らせを出さない（#224 / #211）。
    func testFreshAddScreenHasNoVolumeNotice() {
        launchAdd()
        XCTAssertFalse(
            findElement("addAlarm.volumeNotice").exists,
            "nothing is selected yet, so the volume notice must stay hidden"
        )
    }

    func testEditScreenHasNoEnabledToggle() {
        app.launchArguments = ["-uitest-open-edit-alarm"]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))

        // 旧画面の切り替えの文言（ja/en とも完全一致）
        XCTAssertFalse(app.staticTexts["アラームをオン"].exists)
        XCTAssertFalse(app.staticTexts["Alarm Enabled"].exists)
        // フォーム内でラベルを持つ切り替えは寝過ごし防止だけ
        // （SwiftUI は同じ切り替えをラベル無しの要素でも出すので、ラベル無しは数えない）
        let form = app.collectionViews["addAlarm.root"]
        for _ in 0..<4 {
            let labeled = form.switches.allElementsBoundByIndex.filter {
                !$0.label.isEmpty && $0.identifier != "addAlarm.backupToggle"
            }
            XCTAssertTrue(labeled.isEmpty, "edit screen has another switch: \(labeled.map(\.label))")
            form.swipeUp()
        }
    }

    func testAccessibilitySizeKeepsAllRows() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-seed-design-audit",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        // #211: ラベル・やさしく鳴り始める・スヌーズは「その他」の中へ移った
        let mainIdentifiers = [
            "addAlarm.soundRow",
            "addAlarm.repeatRow",
            "addAlarm.backupToggle",
            "addAlarm.testRing",
            "addAlarm.moreRow"
        ]

        // 上から下まで少しずつスクロールし、見つかった識別子を記録する。
        // 1回のスクロールを画面の半分に抑え、LazyVStack のセルを
        // 通り過ぎて消してしまわないようにする（#174 PR-2 レビュー）。
        func collect(_ identifiers: [String]) -> Set<String> {
            let start = app.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)
            )
            let end = app.coordinate(
                withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)
            )

            var found = Set<String>()
            for _ in 0..<20 {
                for identifier in identifiers where findElement(identifier).exists {
                    found.insert(identifier)
                }
                if found.count == identifiers.count { break }

                start.press(
                    forDuration: 0.1,
                    thenDragTo: end,
                    withVelocity: .slow,
                    thenHoldForDuration: 0.1
                )
                Thread.sleep(forTimeInterval: 0.3)
            }
            for identifier in identifiers where findElement(identifier).exists {
                found.insert(identifier)
            }
            return found
        }

        let mainFound = collect(mainIdentifiers)
        for identifier in mainIdentifiers {
            XCTAssertTrue(mainFound.contains(identifier), "AX5: missing \(identifier)")
        }

        // 「その他」の中にも3行すべてがある
        let moreRow = findElement("addAlarm.moreRow")
        XCTAssertTrue(moreRow.waitForExistence(timeout: 5))
        moreRow.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.more.root"].waitForExistence(timeout: 10),
            "more screen should open: \(app.debugDescription)"
        )

        let moreIdentifiers = [
            "addAlarm.snoozeRow",
            "addAlarm.labelRow",
            "addAlarm.fadeIn"
        ]
        let moreFound = collect(moreIdentifiers)
        for identifier in moreIdentifiers {
            XCTAssertTrue(moreFound.contains(identifier), "AX5 more: missing \(identifier)")
        }
    }

    func testSectionOrder() {
        launchAdd()

        let identifiers = [
            "addAlarm.soundRow",
            "addAlarm.repeatRow",
            "addAlarm.backupToggle",
            "addAlarm.testRing",
            "addAlarm.moreRow"
        ]

        // 上から順にスクロールして見つかった順番を確認する。
        // すべてを同時に画面へ出す必要はない（Lazy のセルが消えるため）。
        var found: [String] = []
        for _ in 0..<20 {
            for identifier in identifiers
            where !found.contains(identifier) && findElement(identifier).exists {
                found.append(identifier)
            }
            if found == identifiers { break }
            app.collectionViews["addAlarm.root"].swipeUp()
            Thread.sleep(forTimeInterval: 0.2)
        }

        XCTAssertEqual(
            found,
            identifiers,
            "rows should be in the order used by the editor: \(app.debugDescription)"
        )
    }

    /// #206: 時刻の候補を押すと、その時刻で保存される。
    func testTimeSuggestionSetsSavedTime() {
        app.launchArguments = [
            "-uitest-seed-enabled-alarms",
            "-uitest-open-add-alarm",
            "-uitest-disable-new-alarm"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15),
            app.debugDescription
        )

        let suggestion = findElement("addAlarm.timeSuggestion.6_35")
        XCTAssertTrue(
            suggestion.waitForExistence(timeout: 10),
            "time suggestion should appear: \(app.debugDescription)"
        )
        XCTAssertTrue(
            findElement("addAlarm.timeSuggestion.6_40").exists,
            "both suggestions should appear: \(app.debugDescription)"
        )

        suggestion.tap()
        app.buttons["addAlarm.save"].tap()

        XCTAssertTrue(
            app.staticTexts["6:35"].waitForExistence(timeout: 15),
            "saved alarm should use the suggested time: \(app.debugDescription)"
        )
    }

    /// #211: 「その他」の行は、初期値ならスヌーズだけを要約し、
    /// VoiceOver は「その他、スヌーズ 9分・ラベルなし」と読む。
    func testMoreRowAccessibilityLabel() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))

        let more = findElement("addAlarm.moreRow")
        scrollTo(more, in: app.collectionViews["addAlarm.root"])
        XCTAssertTrue(more.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(more.label, "その他、スヌーズ 9分・ラベルなし")
    }

    /// #211: 「その他」の中でスヌーズ・ラベル・やさしく鳴り始めるを変えて保存できる。
    func testMoreScreenChangesAllThreeAndSaves() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )
        // 音がデフォルトの間は「やさしく鳴り始める」を押せない（#312）ので、先に音を選ぶ
        selectSound("library.preset.PresetMarimba.caf")
        let list = app.collectionViews["addAlarm.root"]
        let more = findElement("addAlarm.moreRow")
        scrollTo(more, in: list)
        more.tap()
        XCTAssertTrue(
            app.collectionViews["addAlarm.more.root"].waitForExistence(timeout: 10),
            "more screen should open: \(app.debugDescription)"
        )

        // ラベル
        let label = findElement("addAlarm.labelRow")
        XCTAssertTrue(label.waitForExistence(timeout: 5), app.debugDescription)
        // 末尾にカーソルを置いてから消す（先頭タップだと削除キーが効かない）
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        label.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
        label.typeText("Gym")
        if app.keyboards.buttons["Done"].exists {
            app.keyboards.buttons["Done"].tap()
        }

        // スヌーズ 5分
        let snooze = app.buttons["addAlarm.snoozeRow"]
        XCTAssertTrue(snooze.waitForExistence(timeout: 5), app.debugDescription)
        snooze.tap()
        let fiveMinutes = app.buttons["5 min"]
        XCTAssertTrue(fiveMinutes.waitForExistence(timeout: 5), app.debugDescription)
        fiveMinutes.tap()

        // やさしく鳴り始める 5秒
        let fade = findElement("addAlarm.fadeIn")
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        fade.tap()
        let fiveSeconds = app.buttons["5 seconds"]
        XCTAssertTrue(fiveSeconds.waitForExistence(timeout: 5), app.debugDescription)
        fiveSeconds.tap()

        // 戻ると要約が「変えたもの」に変わる
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(more.label.contains("Label: Gym"), more.label)
        XCTAssertTrue(more.label.contains("Snooze 5 min"), more.label)

        // 保存できる
        app.buttons["addAlarm.save"].tap()
        XCTAssertTrue(
            app.staticTexts["Gym"].waitForExistence(timeout: 15),
            "saved alarm should show the label: \(app.debugDescription)"
        )
    }

    /// #312: 音がデフォルトの間は「やさしく鳴り始める」を押せない。
    /// 押せない間も値はそのまま見せ、音を戻すとその値のまま押せるようになる。
    func testFadeInUnavailableOnlyForDefaultSound() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )

        let fade = findElement("addAlarm.fadeIn")

        // マリンバを選ぶと押せて、15秒を選べる
        selectSound("library.preset.PresetMarimba.caf")
        openMoreScreen()
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(fade.isEnabled, "a preset: the fade row should be enabled")
        fade.tap()
        let fifteenSeconds = app.buttons["15 seconds"]
        XCTAssertTrue(fifteenSeconds.waitForExistence(timeout: 5), app.debugDescription)
        fifteenSeconds.tap()
        closeMoreScreen()

        // デフォルトに戻すと押せないが、15秒の値は残る
        selectSound("library.preset.default")
        let more = findElement("addAlarm.moreRow")
        XCTAssertFalse(
            more.label.contains("Gentle start"),
            "an ineffective setting should leave the summary: \(more.label)"
        )
        openMoreScreen()
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(fade.isEnabled, "default sound: the fade row should be disabled")
        XCTAssertEqual(fade.label, "15 seconds", app.debugDescription)
        closeMoreScreen()

        // マリンバに戻すと、前の値のまま押せる
        selectSound("library.preset.PresetMarimba.caf")
        openMoreScreen()
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(fade.isEnabled, "a preset: the fade row should be enabled again")
        XCTAssertEqual(fade.label, "15 seconds", app.debugDescription)
    }

    /// #224: 小さい音声を取り込んだときだけ、音量を上げた1行を出す。
    func testVolumeNoticeOnlyForQuietImport() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-quiet-crop"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let crop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 20), app.debugDescription)
        crop.tap()

        let notice = findElement("addAlarm.volumeNotice")
        XCTAssertTrue(
            notice.waitForExistence(timeout: 15),
            "quiet import should show the volume notice: \(app.debugDescription)"
        )

        // 別の音を選ぶと、その音の話ではないので1行は消える（#224 レビュー）
        _ = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        XCTAssertTrue(standard.waitForExistence(timeout: 10))
        standard.tap()
        let preset = app.buttons["library.preset.PresetMarimba.caf"]
        XCTAssertTrue(preset.waitForExistence(timeout: 10))
        preset.tap()
        closeStandardSoundsSheet()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))
        XCTAssertFalse(
            findElement("addAlarm.volumeNotice").waitForExistence(timeout: 3),
            "notice should disappear when another sound is selected"
        )

        app.terminate()
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))
        let normalCrop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(normalCrop.waitForExistence(timeout: 20), app.debugDescription)
        normalCrop.tap()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))
        XCTAssertFalse(
            findElement("addAlarm.volumeNotice").waitForExistence(timeout: 3),
            "normal import should not show the volume notice"
        )
    }

    /// #256: 無音の音は保存せず、切り取り画面の中で知らせる。
    func testSilentCropShowsNoticeAndDoesNotSave() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-silent-crop",
            "-uitest-force-light"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let crop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 20), app.debugDescription)
        crop.tap()

        let notice = findElement("silentSound.message")
        XCTAssertTrue(
            notice.waitForExistence(timeout: 15),
            "silent notice should appear: \(app.debugDescription)"
        )
        // ファイル全体が無音なので、範囲を選び直すボタンは出さない（#256 レビュー）
        XCTAssertFalse(findElement("silentSound.reselect").exists)
        XCTAssertTrue(findElement("silentSound.other").exists)
        XCTAssertFalse(findElement("silentSound.useAnyway").exists)

        findElement("silentSound.other").tap()
        XCTAssertFalse(
            crop.waitForExistence(timeout: 3),
            "choosing another sound should close the crop screen"
        )
    }

    /// #256 レビュー: 一部だけ無音のときは範囲の選び直しと別の音の両方を出す。
    func testPartialSilentCropShowsReselectAndOtherSound() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-partial-silent-crop",
            "-uitestCropStart", "1.5",
            "-uitestCropEnd", "3.0",
            "-uitest-force-light"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        let crop = findElement("audioCrop.cropAndSave")
        XCTAssertTrue(crop.waitForExistence(timeout: 20), app.debugDescription)
        crop.tap()

        let notice = findElement("silentSound.message")
        XCTAssertTrue(
            notice.waitForExistence(timeout: 15),
            "partial silent notice should appear: \(app.debugDescription)"
        )
        XCTAssertTrue(findElement("silentSound.reselect").exists)
        XCTAssertTrue(findElement("silentSound.other").exists)
        XCTAssertFalse(findElement("silentSound.useAnyway").exists)

        findElement("silentSound.reselect").tap()
        XCTAssertFalse(notice.waitForExistence(timeout: 3))
        XCTAssertTrue(crop.waitForExistence(timeout: 5))
    }

    /// #256: 既存の無音アラームは一覧で気づけ、押すと音を選べる。
    func testExistingSilentAlarmShowsWarningAndOpensSoundPicker() {
        app.launchArguments = [
            "-uitest-seed-silent-alarm",
            "-uitest-skip-alarm-sync",
            "-uitest-force-light"
        ]
        app.launch()

        let warning = findElement("alarm.silentSoundWarning")
        XCTAssertTrue(
            warning.waitForExistence(timeout: 15),
            "silent alarm warning should appear: \(app.debugDescription)"
        )
        findElement("alarm.row").tap()
        XCTAssertTrue(
            app.collectionViews["alarmSoundChoice.root"].waitForExistence(timeout: 10),
            "sound picker should open: \(app.debugDescription)"
        )
    }

    /// #237: 最大の文字サイズでも、時間の目盛りと開始・終了の行が重ならない。
    func testCropTimeRulerDoesNotOverlapLabelsAtAccessibilitySize() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-open-waveform-crop",
            "-uitest-force-light",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 15))

        // #357: 時刻の行はなくなったので、代わりにつまみと目盛りが重ならないことを見る
        let start = findElement("crop.handle.start.overview")
        XCTAssertTrue(start.waitForExistence(timeout: 30), app.debugDescription)

        let rulers = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "crop.ruler.")
        )
        XCTAssertGreaterThan(rulers.count, 0, app.debugDescription)
        for index in 0..<rulers.count {
            let ruler = rulers.element(boundBy: index)
            XCTAssertFalse(
                ruler.frame.intersects(start.frame),
                "ruler \(ruler.identifier) must not overlap the time labels: \(app.debugDescription)"
            )
        }
    }

    /// #297: 寝過ごし防止の音を準備している間も、「今すぐ鳴らす」は押せる。
    /// 準備中の「試す」は、ぐるぐるではなく進み具合の円を出す。
    func testOwnTestRingStaysEnabledWhileBackupSoundPrepares() {
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-uitest-slow-loud-variant",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10))

        // 大きくした版を持つ音を選ぶ（既定の音は大きくする対象が無い）
        let choice = openSoundChoice()
        let standard = app.buttons["library.standardSounds"]
        scrollTo(standard, in: choice)
        standard.tap()
        let sound = app.buttons["library.preset.PresetMarimba.caf"]
        XCTAssertTrue(sound.waitForExistence(timeout: 10))
        sound.tap()
        closeStandardSoundsSheet()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(findElement("addAlarm.soundRow").waitForExistence(timeout: 10))

        // オンにすると、裏で大きくした版の生成が始まる（UIテストでは遅らせている）
        let form = app.collectionViews["addAlarm.root"]
        let toggle = findElement("addAlarm.backupToggle")
        var swipes = 0
        while !toggle.isHittable && swipes < 8 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(toggle.isHittable, "寝過ごし防止のトグルまでスクロールできるはず")
        toggle.tap()

        let backupTestRing = findElement("addAlarm.backupTestRing")
        swipes = 0
        while !backupTestRing.isHittable && swipes < 6 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(backupTestRing.isHittable, "『試す』までスクロールできるはず")
        backupTestRing.tap()

        let progress = findElement("addAlarm.backupTestRingProgress")
        XCTAssertTrue(
            progress.waitForExistence(timeout: 3),
            "準備中は進み具合の円を出す: \(app.debugDescription)"
        )
        XCTAssertFalse(backupTestRing.isEnabled, "準備中に『試す』を重ねて押せない")
        XCTAssertTrue(
            findElement("addAlarm.testRing").isEnabled,
            "寝過ごし防止の準備中でも『今すぐ鳴らす』は押せる"
        )
    }

    /// PR 用: 音がデフォルトで「やさしく鳴り始める」が押せない画面を1枚だけ撮る。
    /// `TEST_RUNNER_FADE_SCREENSHOTS=1` のときだけ実行する。
    func testCaptureFadeUnavailableScreenshot() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["FADE_SCREENSHOTS"] == "1",
            "Fade screenshots run only with TEST_RUNNER_FADE_SCREENSHOTS=1"
        )
        app.launchArguments = [
            "-uitest-open-add-alarm",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP"
        ]
        app.launch()
        XCTAssertTrue(
            app.collectionViews["addAlarm.root"].waitForExistence(timeout: 10),
            app.debugDescription
        )

        // 15秒を選んでから、音だけデフォルトに戻す（値が残ることを見せる）
        selectSound("library.preset.PresetMarimba.caf")
        openMoreScreen()
        let fade = findElement("addAlarm.fadeIn")
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        fade.tap()
        let fifteenSeconds = app.buttons["15秒"]
        XCTAssertTrue(fifteenSeconds.waitForExistence(timeout: 5), app.debugDescription)
        fifteenSeconds.tap()
        closeMoreScreen()

        selectSound("library.preset.default")
        openMoreScreen()
        XCTAssertTrue(fade.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(fade.isEnabled, "default sound: the fade row should be disabled")

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "fade-default-disabled"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
