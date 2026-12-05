import SwiftUI

@main
struct CustomSoundAlarmApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasLaunched = false

    init() {
        // タブの選択中だけはブランドのオレンジ（図形・装飾・#174）。
        // 文字・押せるアイコンは RootTabView の .tint(Color.actionText) を使う。
        UITabBar.appearance().tintColor = UIColor(named: "AccentColor") ?? .systemOrange
        // 画面が出る前に、既存のサムネイルを App Group へ移す（#391 レビュー）。
        SoundThumbnailStore.shared.migrateToAppGroupIfNeeded()
        // 入力中だけ出る iOS 標準の × ボタン（#386）。
        // SwiftUI の1行 TextField は UITextField なので、まとめて付く。
        UITextField.appearance().clearButtonMode = .whileEditing
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .task {
                    guard !hasLaunched else { return }
                    hasLaunched = true

#if DEBUG
                    if AppGroup.isUITestClearAlarms {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                    }

                    // UIテスト用: 鳴った記録の有無を作る（#324）
                    if AppGroup.isUITestClearAlarmHistory || AppGroup.isUITestSeedAlarmFired {
                        try? FileManager.default.removeItem(at: AlarmLocalHistoryStore.fileURL)
                    }
                    if AppGroup.isUITestSeedAlarmFired {
                        AlarmLocalHistoryStore.append(
                            event: "alarm_fired",
                            properties: ["alarm_uid": "uitest-fired"]
                        )
                    }

                    // UIテスト用: 共有の staging を分離する（#222）
                    if AppGroup.isUITestRun
                        && !AppGroup.isUITestSeedShareImportAudio
                        && !AppGroup.isUITestKeepShareImport {
                        let staging = AppGroup.stagingDirectory
                        if let files = try? FileManager.default.contentsOfDirectory(
                            at: staging,
                            includingPropertiesForKeys: nil
                        ) {
                            for file in files {
                                try? FileManager.default.removeItem(at: file)
                            }
                        }
                    }
                    if AppGroup.isUITestSeedShareImportAudio {
                        AppGroup.hasCompletedOnboarding = true
                        let staging = AppGroup.stagingDirectory
                        if let files = try? FileManager.default.contentsOfDirectory(
                            at: staging,
                            includingPropertiesForKeys: nil
                        ) {
                            for file in files {
                                try? FileManager.default.removeItem(at: file)
                            }
                        }
                        if let source = Bundle.main.url(
                            forResource: "PresetMarimba",
                            withExtension: "caf"
                        ) {
                            let stagedName = "SharedTest.caf"
                            try? FileManager.default.copyItem(
                                at: source,
                                to: staging.appendingPathComponent(stagedName)
                            )
                            let pending = PendingSoundImport(
                                displayName: "Shared Sound",
                                stagedFileName: stagedName,
                                mediaKind: "audio"
                            )
                            if let data = try? JSONEncoder().encode(pending) {
                                try? data.write(to: staging.appendingPathComponent(
                                    "SharedTest.json"
                                ))
                            }
                        }
                    }
                    // UIテスト間で前回の設定を持ち越さない（#206）
                    if AppGroup.isUITestRun {
                        AlarmCarryOverStore.clear()
                    }
                    // UIテスト用: fresh onboarding で起動されたら永続化をクリアして空状態にする
                    if AppGroup.isUITestFreshOnboarding {
                        AppGroup.hasCompletedOnboarding = false
                        AlarmStore.shared.resetForUITest()
                        SoundStore.shared.resetForUITest()
                    }
                    if AppGroup.isUITestResetPermissionAfterSave {
                        AppGroup.permissionPromptedAfterSave = false
                    }
                    if AppGroup.isUITestResetPlaylists {
                        PlaylistStore.shared.resetForUITest()
                    }
                    if AppGroup.isUITestResetSounds {
                        // 空のプレイリスト画面で「自分の音0件」の案内を出すため。
                        // オンボーディングは出さずに画面を直接開けるようにする。
                        AppGroup.hasCompletedOnboarding = true
                        SoundStore.shared.resetForUITest()
                    }
                    if AppGroup.isUITestSeedLibrary {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        SoundStore.shared.backfillMissingDurations()
                        let morning = PlaylistStore.shared.add(
                            name: "朝の支度",
                            tracks: [
                                PlaylistTrack(soundFileName: "PresetMarimba.caf"),
                                PlaylistTrack(soundFileName: "PresetBell.caf"),
                                PlaylistTrack(soundFileName: "PresetMusicBox.caf")
                            ],
                            playOrder: .shuffle,
                            transition: .crossfade
                        )
                        let weekend = PlaylistStore.shared.add(
                            name: "週末のカフェ",
                            tracks: [
                                PlaylistTrack(soundFileName: "PresetCrescendo.caf"),
                                PlaylistTrack(soundFileName: "PresetBeep.caf")
                            ],
                            playOrder: .inOrder,
                            transition: .short
                        )
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 7,
                            minute: 30,
                            isEnabled: false,
                            label: String(localized: "alarm_title"),
                            playlistID: morning.id
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 8,
                            minute: 0,
                            isEnabled: false,
                            label: String(localized: "alarm_title"),
                            playlistID: weekend.id
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 9,
                            minute: 0,
                            isEnabled: false,
                            label: String(localized: "alarm_title"),
                            playlistID: weekend.id
                        ))
                    }
                    if AppGroup.isUITestSeedSuggestion {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()

                        let seeds: [(resource: String, fileName: String, name: String)] = [
                            ("PresetBell", "SuggestionBell.caf", "Suggestion Bell"),
                            ("PresetMarimba", "SuggestionMarimba.caf", "Suggestion Marimba"),
                        ]
                        for seed in seeds {
                            let url = AudioConverter.shared.soundsDirectory
                                .appendingPathComponent(seed.fileName)
                            try? FileManager.default.removeItem(at: url)
                            if let source = Bundle.main.url(
                                forResource: seed.resource,
                                withExtension: "caf"
                            ) {
                                try? FileManager.default.copyItem(at: source, to: url)
                                SoundStore.shared.add(AlarmSound(
                                    name: seed.name,
                                    fileName: seed.fileName,
                                    isPreset: false
                                ))
                            }
                        }
                    }
                    if AppGroup.isUITestSeedStore {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()

                        let japanese = Locale.current.language.languageCode?.identifier == "ja"
                        let seeds: [(resource: String, fileName: String, name: String, seconds: Double)] = [
                            ("PresetMusicBox", "StoreSeed1.caf", japanese ? "朝のピアノ" : "Morning Piano", 192),
                            ("PresetMarimba", "StoreSeed2.caf", japanese ? "ライブの動画" : "Live Concert Clip", 125),
                            ("PresetBell", "StoreSeed3.caf", japanese ? "海の音" : "Ocean Waves", 160),
                            ("PresetCrescendo", "StoreSeed4.caf", japanese ? "家族の声" : "Family Voice Memo", 18),
                        ]
                        var tracks: [PlaylistTrack] = []
                        for seed in seeds {
                            let url = AudioConverter.shared.soundsDirectory
                                .appendingPathComponent(seed.fileName)
                            try? FileManager.default.removeItem(at: url)
                            if let source = Bundle.main.url(
                                forResource: seed.resource,
                                withExtension: "caf"
                            ) {
                                try? FileManager.default.copyItem(at: source, to: url)
                                SoundStore.shared.add(AlarmSound(
                                    name: seed.name,
                                    fileName: seed.fileName,
                                    isPreset: false,
                                    durationSeconds: seed.seconds
                                ))
                                tracks.append(PlaylistTrack(soundFileName: seed.fileName))
                            }
                        }
                        let playlist = PlaylistStore.shared.add(
                            name: String(localized: "playlist_suggestion_name"),
                            tracks: tracks,
                            playOrder: .oneRandom,
                            transition: .crossfade
                        )
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 7,
                            minute: 0,
                            isEnabled: false,
                            label: String(localized: "alarm_title"),
                            playlistID: playlist.id
                        ))
                    }
                    if AppGroup.isUITestSeedSkip {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        AppGroup.globalSkip = nil
                        AppGroup.lastSkipTimeZone = TimeZone.current.identifier

                        let calendar = Calendar.current
                        let now = Date()
                        let labels = ["朝", "ストレッチ", "読書"]
                        for (index, label) in labels.enumerated() {
                            let time = calendar.date(
                                byAdding: .hour,
                                value: index + 1,
                                to: now
                            ) ?? now
                            let parts = calendar.dateComponents(
                                [.hour, .minute],
                                from: time
                            )
                            AlarmStore.shared.add(AlarmEntry(
                                hour: parts.hour ?? 7,
                                minute: parts.minute ?? 0,
                                isEnabled: true,
                                label: label,
                                repeatWeekdays: [1, 2, 3, 4, 5, 6, 7],
                                soundFileName: "PresetBell.caf"
                            ))
                        }
                        let oneTime = calendar.date(byAdding: .hour, value: 2, to: now) ?? now
                        let parts = calendar.dateComponents([.hour, .minute], from: oneTime)
                        AlarmStore.shared.add(AlarmEntry(
                            hour: parts.hour ?? 9,
                            minute: parts.minute ?? 0,
                            isEnabled: true,
                            label: "病院",
                            repeatWeekdays: [],
                            soundFileName: "PresetMarimba.caf"
                        ))
                    }
                    if AppGroup.isUITestSeedDesignAudit {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()

                        let japanese = Locale.current.language.languageCode?.identifier == "ja"
                        let customFileName = "DesignAuditFavorite.caf"
                        let customName = japanese ? "お気に入り" : "Favorite"
                        let customURL = AudioConverter.shared.soundsDirectory
                            .appendingPathComponent(customFileName)
                        try? FileManager.default.removeItem(at: customURL)
                        if let source = Bundle.main.url(
                            forResource: "PresetBell",
                            withExtension: "caf"
                        ) {
                            try? FileManager.default.copyItem(at: source, to: customURL)
                            SoundStore.shared.add(AlarmSound(
                                name: customName,
                                fileName: customFileName,
                                isPreset: false
                            ))
                        }

                        let morning = PlaylistStore.shared.add(
                            name: japanese ? "モーニング" : "Morning mix",
                            tracks: [
                                PlaylistTrack(soundFileName: "PresetMarimba.caf"),
                                PlaylistTrack(soundFileName: "PresetBell.caf"),
                                PlaylistTrack(soundFileName: "PresetMusicBox.caf")
                            ],
                            playOrder: .shuffle,
                            transition: .crossfade
                        )
                        _ = PlaylistStore.shared.add(
                            name: japanese ? "週末カフェ" : "Weekend cafe",
                            tracks: [
                                PlaylistTrack(soundFileName: "PresetCrescendo.caf"),
                                PlaylistTrack(soundFileName: "PresetBeep.caf")
                            ],
                            playOrder: .inOrder,
                            transition: .short
                        )

                        // 撮影中に鳴らないよう、今日以外の曜日で「オン」を表現する。
                        let today = Calendar.current.component(.weekday, from: Date())
                        let safeWeekday = today == 1 ? 2 : 1
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 7,
                            minute: 0,
                            isEnabled: true,
                            label: japanese ? "朝" : "Morning",
                            repeatWeekdays: [safeWeekday],
                            soundFileName: "PresetBell.caf"
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 8,
                            minute: 30,
                            isEnabled: false,
                            label: japanese ? "ジョギング" : "Jogging",
                            repeatWeekdays: [2, 4, 6],
                            playlistID: morning.id
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 22,
                            minute: 15,
                            isEnabled: false,
                            label: japanese ? "読書" : "Reading",
                            soundFileName: customFileName
                        ))
                    }
                    if AppGroup.isUITestOpenLibrary {
                        AppGroup.hasCompletedOnboarding = true
                    }
                    // UIテスト・スクショ用: 画像の候補がある音（#391）
                    if AppGroup.isUITestSeedThumbnailCandidates {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()

                        let fileName = "ThumbnailSeed.caf"
                        let url = AudioConverter.shared.soundsDirectory
                            .appendingPathComponent(fileName)
                        try? FileManager.default.removeItem(at: url)
                        if let source = Bundle.main.url(
                            forResource: "PresetBell",
                            withExtension: "caf"
                        ) {
                            try? FileManager.default.copyItem(at: source, to: url)
                        }

                        let colors: [UIColor] = [
                            .systemIndigo, .systemTeal, .systemPink, .systemOrange,
                            .systemGreen, .systemBlue, .systemPurple, .systemRed
                        ]
                        var candidates: [String] = []
                        for (index, color) in colors.enumerated() {
                            let image = UIGraphicsImageRenderer(
                                size: CGSize(width: 300, height: 300)
                            ).image { context in
                                context.cgContext.setFillColor(color.cgColor)
                                context.cgContext.fill(CGRect(x: 0, y: 0, width: 300, height: 300))
                                let text = "\(index + 1)" as NSString
                                text.draw(
                                    at: CGPoint(x: 130, y: 120),
                                    withAttributes: [
                                        .font: UIFont.systemFont(ofSize: 48, weight: .bold),
                                        .foregroundColor: UIColor.white
                                    ]
                                )
                            }
                            if let cgImage = image.cgImage,
                               let name = SoundThumbnailStore.shared.save(cgImage) {
                                candidates.append(name)
                            }
                        }
                        let japanese = Locale.current.language.languageCode?.identifier == "ja"
                        SoundStore.shared.add(AlarmSound(
                            name: japanese ? "サムネイルのテスト" : "Thumbnail Test",
                            fileName: fileName,
                            isPreset: false,
                            thumbnailFileName: candidates.count > 2 ? candidates[2] : nil,
                            thumbnailCandidateFileNames: candidates,
                            importKind: "video"
                        ))
                    }
                    // UIテスト・スクショ用: 音の1行（#387）を20個ぶんで見る
                    if AppGroup.isUITestSeedManySounds {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()

                        let japanese = Locale.current.language.languageCode?.identifier == "ja"
                        if let source = Bundle.main.url(
                            forResource: "PresetBell",
                            withExtension: "caf"
                        ) {
                            for index in 1...20 {
                                let fileName = "ManySound\(index).caf"
                                let url = AudioConverter.shared.soundsDirectory
                                    .appendingPathComponent(fileName)
                                try? FileManager.default.removeItem(at: url)
                                try? FileManager.default.copyItem(at: source, to: url)
                                SoundStore.shared.add(AlarmSound(
                                    name: japanese
                                        ? "音 \(String(format: "%02d", index))"
                                        : "Sound \(String(format: "%02d", index))",
                                    fileName: fileName,
                                    isPreset: false
                                ))
                            }
                        }

                        let tracks = (1...5).map {
                            PlaylistTrack(soundFileName: "ManySound\($0).caf")
                        }
                        _ = PlaylistStore.shared.add(
                            name: japanese ? "モーニング" : "Morning mix",
                            tracks: tracks,
                            playOrder: .shuffle,
                            transition: .crossfade
                        )

                        // アラームの数（2本・1本）が2行目に出ることを見る
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 7,
                            minute: 0,
                            isEnabled: true,
                            label: japanese ? "朝" : "Morning",
                            soundFileName: "ManySound1.caf"
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 8,
                            minute: 30,
                            isEnabled: false,
                            label: japanese ? "ジョギング" : "Jogging",
                            soundFileName: "ManySound1.caf"
                        ))
                        AlarmStore.shared.add(AlarmEntry(
                            hour: 22,
                            minute: 15,
                            isEnabled: false,
                            label: japanese ? "読書" : "Reading",
                            soundFileName: "ManySound20.caf"
                        ))
                    }
                    // UIテスト用: 取り込んだ音が1つある状態（#216）
                    if AppGroup.isUITestSeedOneSound {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        AppGroup.playlistUnlockShown = false

                        let fileName = "UnlockFirst.caf"
                        let url = AudioConverter.shared.soundsDirectory
                            .appendingPathComponent(fileName)
                        try? FileManager.default.removeItem(at: url)
                        if let source = Bundle.main.url(
                            forResource: "PresetBell",
                            withExtension: "caf"
                        ) {
                            try? FileManager.default.copyItem(at: source, to: url)
                            SoundStore.shared.add(AlarmSound(
                                name: "First Sound",
                                fileName: fileName,
                                isPreset: false
                            ))
                        }
                    }

                    // UIテスト用: 5分前のオンのアラームを置く（#198 / #336）
                    if AppGroup.isUITestSeedStackOffer
                        || AppGroup.isUITestSeedStackOfferSoon
                        || AppGroup.isUITestSeedStackOfferLong {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        AppGroup.playlistUnlockShown = true

                        let offset = AppGroup.uitestAddAlarmTimeOffsetMinutes
                            ?? (AppGroup.isUITestSeedStackOfferSoon ? 10 : 120)
                        // 長い一覧では、保存した行がいちばん下に来るように前の時刻へ8本置く
                        let count = AppGroup.isUITestSeedStackOfferLong ? 8 : 1
                        for index in 1...count {
                            guard let date = Calendar.current.date(
                                byAdding: .minute,
                                value: offset - 5 * index,
                                to: Date()
                            ) else { continue }
                            let components = Calendar.current.dateComponents(
                                [.hour, .minute],
                                from: date
                            )
                            AlarmStore.shared.add(AlarmEntry(
                                hour: components.hour ?? 9,
                                minute: components.minute ?? 0,
                                isEnabled: true,
                                label: "Existing",
                                soundFileName: "PresetBell.caf"
                            ))
                        }
                    }

                    // UIテスト・スクショ用: 7:00 と 7:05 の並びを置く（#349）
                    if AppGroup.isUITestSeedStackMenu {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        AppGroup.playlistUnlockShown = true
                        for (hour, minute) in [(7, 0), (7, 5)] {
                            AlarmStore.shared.add(AlarmEntry(
                                hour: hour,
                                minute: minute,
                                isEnabled: true,
                                label: String(localized: "alarm_placeholder"),
                                repeatWeekdays: [1, 2, 3, 4, 5, 6, 7],
                                soundFileName: "PresetMarimba.caf"
                            ))
                        }
                    }

                    // UIテスト用: 1.8.5 より前から2つ以上の音を取り込んでいた状態（#280）
                    if AppGroup.isUITestSeedExistingUnlock
                        || AppGroup.isUITestSeedExistingUnlockOneSound
                        || AppGroup.isUITestSeedExistingUnlockPlaylist
                        || AppGroup.isUITestSeedExistingUnlockShown
                        || AppGroup.isUITestSeedExistingUnlockAlarm {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        PlaylistStore.shared.resetForUITest()
                        AppGroup.dismissedPresetFileNames = []
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        AppGroup.playlistUnlockShown = AppGroup.isUITestSeedExistingUnlockShown

                        let soundCount = AppGroup.isUITestSeedExistingUnlockOneSound ? 1 : 2
                        let presets = [
                            ("PresetBell", "ExistingFirst.caf", "First Sound"),
                            ("PresetMarimba", "ExistingSecond.caf", "Second Sound")
                        ]
                        for (preset, fileName, displayName) in presets.prefix(soundCount) {
                            let url = AudioConverter.shared.soundsDirectory
                                .appendingPathComponent(fileName)
                            try? FileManager.default.removeItem(at: url)
                            if let source = Bundle.main.url(
                                forResource: preset,
                                withExtension: "caf"
                            ) {
                                try? FileManager.default.copyItem(at: source, to: url)
                                SoundStore.shared.add(AlarmSound(
                                    name: displayName,
                                    fileName: fileName,
                                    isPreset: false
                                ))
                            }
                        }
                        if AppGroup.isUITestSeedExistingUnlockPlaylist {
                            PlaylistStore.shared.add(
                                name: "Existing",
                                tracks: [PlaylistTrack(soundFileName: "ExistingFirst.caf")],
                                playOrder: .inOrder,
                                transition: .short
                            )
                        }
                        if AppGroup.isUITestSeedExistingUnlockAlarm {
                            AlarmStore.shared.add(AlarmEntry(
                                hour: 6,
                                minute: 30,
                                isEnabled: false,
                                label: "Existing Alarm",
                                soundFileName: "ExistingFirst.caf"
                            ))
                        }
                        // 2曲目の取り込みトリガーと二重にならないよう、待ち状態は消す。
                        SoundStore.shared.clearPendingPlaylistUnlock()
                    }

                    // UIテスト用: 無音の音を使ったアラーム（#256）
                    if AppGroup.isUITestSeedSilentAlarm {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        SoundStore.shared.resetForUITest()
                        SoundStore.shared.resetPresetNamesForUITest()
                        let fileName = "SilentAlarm.caf"
                        let url = AudioConverter.shared.soundsDirectory
                            .appendingPathComponent(fileName)
                        try? FileManager.default.removeItem(at: url)
                        // ファイル名が同じなので、前回の判定キャッシュを消してから測る
                        AppGroup.silentAlarmScanCache = [:]
                        if (try? SilentTestAudioFactory.makeQuietFile(at: url)) != nil {
                            SoundStore.shared.add(AlarmSound(
                                name: "Silent alarm",
                                fileName: fileName,
                                isPreset: false
                            ))
                            AlarmStore.shared.add(AlarmEntry(
                                hour: 7,
                                minute: 0,
                                isEnabled: true,
                                label: String(localized: "alarm_placeholder"),
                                soundFileName: fileName
                            ))
                        }
                    }

                    // UIテスト用: アラーム一覧を時刻順で検証するためのシード
                    if AppGroup.isUITestSeedEnabledAlarms {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        // 時刻の候補（#206）: 一番遅い 6:30 から +5/+10 分が出る。
                        for (hour, minute) in [(6, 24), (6, 30)] {
                            AlarmStore.shared.add(AlarmEntry(
                                hour: hour,
                                minute: minute,
                                isEnabled: true,
                                label: String(localized: "alarm_placeholder")
                            ))
                        }
                    }

                    if AppGroup.isUITestSeedAlarms {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        let seeds: [(Int, Int)] = [(23, 44), (6, 24), (18, 0)]
                        for (h, m) in seeds {
                            // OFF で入れる: ON だと起動時の syncAlarms で AlarmKit に登録され、
                            // シミュレータで実際に鳴って SpringBoard が落ちる（2026-10 に発生）
                            let alarm = AlarmEntry(
                                hour: h,
                                minute: m,
                                isEnabled: false,
                                label: String(localized: "alarm_placeholder")
                            )
                            AlarmStore.shared.add(alarm)
                        }
                    }

                    // UIテスト用: アラームを2本だけ並べる（#282 レビュー）
                    if AppGroup.isUITestSeedTwoAlarms {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        let seeds: [(Int, Int)] = [(6, 24), (23, 44)]
                        for (h, m) in seeds {
                            // OFF で入れる（上の isUITestSeedAlarms と同じ理由）
                            AlarmStore.shared.add(AlarmEntry(
                                hour: h,
                                minute: m,
                                isEnabled: false,
                                label: String(localized: "alarm_placeholder")
                            ))
                        }
                    }

                    // UIテスト・録画用: 朝のアラームを10本並べる（#282）
                    if AppGroup.isUITestSeedMorningAlarms {
                        AppGroup.hasCompletedOnboarding = true
                        AlarmStore.shared.resetForUITest()
                        let seeds: [(Int, Int)] = [
                            (5, 0), (5, 30), (6, 0), (6, 30), (7, 0),
                            (7, 30), (8, 0), (8, 30), (9, 0), (9, 30)
                        ]
                        for (h, m) in seeds {
                            // OFF で入れる（上の isUITestSeedAlarms と同じ理由）
                            AlarmStore.shared.add(AlarmEntry(
                                hour: h,
                                minute: m,
                                isEnabled: false,
                                label: String(localized: "alarm_placeholder")
                            ))
                        }
                    }
#endif

                    // 広告の7日間猶予用に初回起動日を記録（#111）
                    if AppGroup.firstLaunchDate == nil {
                        AppGroup.firstLaunchDate = Date()
                    }

                    #if DEBUG
                    // UIテスト用: アップデート案内を強制（#116）
                    if AppGroup.isUITestUpdateRequired || AppGroup.isUITestUpdateRecommended {
                        AppGroup.hasCompletedOnboarding = true
                        AppGroup.lastUpdateCheckAt = nil
                        AppGroup.cachedAppConfigData = nil
                        AppGroup.cachedAppConfigFetchedAt = nil
                        AppGroup.dismissedRecommendedBuild = nil
                    }
                    #endif

                    // 使われていない「大きくした版」を掃除（#119）
                    BackupLoudVariantService.cleanupUnusedVariants(
                        entries: AlarmStore.shared.alarms,
                        availableSourceFileNames: Set(SoundStore.shared.sounds.map(\.fileName))
                    )

                    #if DEBUG
                    // UIテスト用: 追加・編集画面を直接開く（#122）
                    if AppGroup.isUITestOpenAddAlarm || AppGroup.isUITestOpenEditAlarm {
                        AppGroup.hasCompletedOnboarding = true
                    }
                    if AppGroup.isUITestOpenEditAlarm {
                        AlarmStore.shared.resetForUITest()
                        if AppGroup.isUITestSeedBackupWarning {
                            // 寝過ごし防止がスヌーズより先に鳴るアラーム（#211 レビュー）
                            let japanese = Locale.current.language.languageCode?.identifier == "ja"
                            AlarmStore.shared.add(AlarmEntry(
                                hour: 7,
                                minute: 0,
                                isEnabled: false,
                                label: japanese ? "朝" : "Morning",
                                repeatWeekdays: [],
                                soundFileName: "PresetBell.caf",
                                snoozeMinutes: 9,
                                backupMinutes: 5
                            ))
                        } else {
                            AlarmStore.shared.add(AlarmEntry(
                                hour: 7,
                                minute: 0,
                                isEnabled: false,
                                label: "UITest Alarm",
                                repeatWeekdays: [],
                                soundFileName: "",
                                snoozeMinutes: 9,
                                backupMinutes: nil
                            ))
                        }
                    }
                    #endif

                    // PostHog 計測の初期化（Info.plist にキーが無い場合は安全に無効化）
                    AnalyticsService.shared.configure()
                    // 共有カードが置いた受け取り箱を、オンボ判定より先に取り込む（#393）
                    if ShareCardInboxIngestor.ingest() > 0 {
                        // 拡張が書いた対応表を、同期より先に読み直す。
                        AlarmScheduler.shared.reloadMapsFromAppGroup()
                    }
                    setUserProperties()

                    // 判定前に取り込まれた音を、前面にいる間に1本ずつ判定する（#202）。
                    // 起動直後の処理を重ねないよう、少し待ってから始める。
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        SoundKindAnalysisService.shared.enqueueBackfillIfNeeded()
                        SoundKindAnalysisService.shared.resumeIfNeeded()
                    }

                    // プレイリスト書き出しの計測フック（#151）。
                    // 曲順は起動では変えない（止めたあとの作り直しだけ・#351）。
                    PlaylistRenderService.shared.onRenderFailed = { failure in
                        AnalyticsService.shared.capture(.playlistRenderFailed(
                            reason: failure.reason,
                            isPlaylist: failure.isPlaylist,
                            soundKind: failure.soundKind
                        ))
                    }
                    PlaylistRenderService.shared.onFallback = {
                        AnalyticsService.shared.capture(.playlistRenderFallback)
                    }

                    // プレイリストの編集・音の削除で、使っているアラームを再登録する（#160）
                    PlaylistStore.shared.onPlaylistChanged = { playlistID in
                        AlarmScheduler.shared.resync(entriesUsingPlaylist: playlistID)
                    }

                    // #98: オンボの要否は Entitlements のネットワーク待ちより前に
                    // 同期的に決める（ContentView も即座に同じ入力で判定する。await の後で
                    // App が評価するとレースし、ユーザーがオンボ完了後に二重で
                    // reconcile/sync/startObserving が走る恐れがある — レビュー指摘2）
#if DEBUG
                    let effectiveHasCompletedForLaunch: Bool
                    if AppGroup.isUITestFreshOnboarding {
                        effectiveHasCompletedForLaunch = false
                    } else {
                        effectiveHasCompletedForLaunch = AppGroup.hasCompletedOnboarding
                    }
#else
                    let effectiveHasCompletedForLaunch = AppGroup.hasCompletedOnboarding
#endif
                    let showsOnboardingAtLaunch = OnboardingLogic.shouldShow(
                        hasCompleted: effectiveHasCompletedForLaunch,
                        alarmCount: AlarmStore.shared.alarms.count,
                        importedSoundCount: SoundStore.shared.sounds.filter { !$0.isPreset }.count
                    )
                    if OnboardingLogic.shouldMarkCompleted(
                        hasCompleted: AppGroup.hasCompletedOnboarding,
                        shouldShowOnboarding: showsOnboardingAtLaunch
                    ) {
                        // 既存ユーザー（アップデートで来た人）は初回起動時に完了扱いにして以後出さない
                        AppGroup.hasCompletedOnboarding = true
                    }

                    // 課金権利の監視開始（Transaction.updates）と最新化
                    // StoreKit の作法: 起動のできるだけ早い段階で監視を開始し、
                    // アプリ外で完了したトランザクション（Ask to Buy 等）を受け取る
                    Entitlements.shared.startObservingUpdates()
                    await Entitlements.shared.refresh()

                    // #98 Phase 1: オンボを出す人は許可要求を場面3へ移す（価値を見せてから聞く）
                    if OnboardingLogic.shouldRequestAuthorizationAtLaunch(shouldShowOnboarding: showsOnboardingAtLaunch) {
                        let authorized = await AlarmScheduler.shared.requestAuthorization()
                        if authorized {
                            // 起動時: AlarmKit と AlarmStore の整合性チェック
                            // （キル中に発火した一回限りアラームを自動 OFF）
                            AlarmScheduler.shared.reconcileOnLaunch()
                            // AlarmKit に現在の設定を反映
                            // 停止 Intent によるバックグラウンド起動なら intent として記録する（#163）
                            let launchTrigger = AlarmSyncTriggerLogic.launchTrigger(
                                now: Date(),
                                lastStopIntentAt: AppGroup.lastStopIntentAt
                            )
                            AlarmScheduler.shared.syncAlarms(
                                AlarmStore.shared.alarms,
                                trigger: launchTrigger
                            )
                            // 一回限りアラーム発火後の自動 OFF を監視
                            AlarmScheduler.shared.startObservingAlarmStates()
                        }
                    }
                    // オンボを出す人は場面3で「続ける」を押した時点で
                    // requestAuthorization → reconcileOnLaunch / syncAlarms / startObservingAlarmStates
                    // を同じ順に実行する（OnboardingView 側）
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        // 共有カードが置いた受け取り箱を先に取り込む（#393）。
                        // 対応表を入れてから同期するので、取り残しの掃除で消えない。
                        if ShareCardInboxIngestor.ingest() > 0 {
                            AlarmScheduler.shared.reloadMapsFromAppGroup()
                        }
                        // Share Extension 等の外部変更を反映
                        SoundStore.shared.reload()
                        // 前面に戻るたびに再同期する（#110）。
                        // 差分同期は軽く、停止 Intent で取りこぼした最終アラームの保険にもなる。
                        AlarmStore.shared.reload()
                        // 休みの間に鳴るはずだった1回きりが時刻を過ぎていたら、
                        // 鳴った扱いにせずオフにして休みの対象から外す（#305）。
                        AlarmSkipService.expireGloballySkippedOneTimeAlarms()
                        AlarmScheduler.shared.syncAlarms(
                            AlarmStore.shared.alarms,
                            trigger: .foreground
                        )
                        // 判定前に取り込まれた音の続きを、前面にいる間に進める（#202）
                        SoundKindAnalysisService.shared.enqueueBackfillIfNeeded()
                        SoundKindAnalysisService.shared.resumeIfNeeded()
                    }
                }
        }
    }
}

// MARK: - User Properties

@MainActor
private func setUserProperties() {
    // 初回インストールバージョンを記録（一度だけ）
    if AppGroup.firstInstallVersion == nil {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        AppGroup.firstInstallVersion = version
    }

    AnalyticsService.shared.setUserProperties(userPropertiesPayload())

    // 最初にインストールしたビルド番号（#124）。取れたときだけ送る。
    Task {
        if let build = await FirstInstallBuild.load() {
            AnalyticsService.shared.setUserProperties(
                userPropertiesPayload(firstInstallBuild: build)
            )
        }
    }

    // 既存のカスタム音源で秒数が未記録のものがある場合のみ、一度だけ遅延バックフィルして再送する。
    // 起動直後のクリティカルパスを重くしないため 1 秒遅延させ、計測済み音源は対象外なので
    // 起動のたびに全ファイルを読むことはない（#68・追加時記録との併用）。
    if SoundStore.shared.hasMissingDurations() {
        Task {
            try? await Task.sleep(for: .seconds(1))
            if SoundStore.shared.backfillMissingDurations() {
                AnalyticsService.shared.setUserProperties(userPropertiesPayload())
            }
        }
    }
}

/// ユーザープロパティのペイロードを組み立てる。
/// サウンドの長さ・件数の分布は区分（バケット）で送る（生の秒数は不要・#68）。
@MainActor
private func userPropertiesPayload(firstInstallBuild: Int? = nil) -> [String: Any] {
    let customSounds = SoundStore.shared.sounds.filter { !$0.isPreset }
    let durations = customSounds.compactMap(\.durationSeconds)
    let totalSeconds = durations.reduce(0, +)
    let maxSeconds = durations.max()

    let customSoundCount = customSounds.count
    let alarmCount = AlarmStore.shared.alarms.count
    let firstVersion = AppGroup.firstInstallVersion ?? "unknown"

    var payload: [String: Any] = [
        "custom_sound_count": customSoundCount,
        "alarm_count": alarmCount,
        "first_install_version": firstVersion,
        "sound_total_seconds_bucket": AnalyticsBuckets.secondsBucket(seconds: totalSeconds),
        "sound_max_seconds_bucket": maxSeconds.map { AnalyticsBuckets.secondsBucket(seconds: $0) }
            ?? AnalyticsBuckets.secondsBucket(seconds: 0),
        "backup_alarm_count": AnalyticsUserProperties.backupAlarmCount(alarms: AlarmStore.shared.alarms),
        "backup_early_access": AppGroup.backupEarlyAccessGranted,
        "playlist_count": PlaylistStore.shared.playlists.count,
        "playlist_early_access": AppGroup.playlistEarlyAccessGranted
    ]
    payload.merge(
        AnalyticsUserProperties.soundKindProperties(sounds: SoundStore.shared.sounds)
    ) { _, new in new }
    if let firstInstallBuild {
        payload["first_install_build"] = firstInstallBuild
    }
    return payload
}
