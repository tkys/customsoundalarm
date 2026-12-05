import Foundation
import os

/// アラーム音の管理（保存・読み込み・削除）
/// App Group UserDefaultsで永続化（Share Extensionと共有）
@Observable
@MainActor
final class SoundStore {
    static let shared = SoundStore()

    private let logger = Logger(subsystem: "com.tkysdev.customsoundalarm", category: "SoundStore")
    private let key = "saved_alarm_sounds"

    private(set) var sounds: [AlarmSound] = []

    /// 2つ目の取り込みで、プレイリストの解放を待っている（#216）。
    private(set) var hasPendingPlaylistUnlock = false

    private init() {
        migrateFromStandard()
        load()
        hasPendingPlaylistUnlock = AppGroup.hasPendingPlaylistUnlock
        registerPresets()
    }

    /// - Returns: 保存した音（同じ名前があれば番号が付いている・#372）
    @discardableResult
    func add(_ sound: AlarmSound) -> AlarmSound {
        var sound = sound
        let previousCustomCount = customSoundCount
        // 同じ名前があれば番号を付ける（プリセットは除く・#372）
        if !sound.isPreset {
            sound.name = UniqueNameLogic.availableName(
                base: sound.name,
                existingNames: sounds.map(\.name)
            )
        }
        // 追加時に秒数を記録する（起動のたびに全ファイルを AVURLAsset で読まない・#68）
        if !sound.isPreset && sound.durationSeconds == nil {
            sound.durationSeconds = AudioConverter.shared.measureDurationSeconds(fileName: sound.fileName)
        }
        sounds.append(sound)
        save()

        if shouldEvaluatePlaylistUnlock(for: sound) {
            let shouldPend = PlaylistUnlockLogic.shouldPend(
                previousCustomSoundCount: previousCustomCount,
                newCustomSoundCount: customSoundCount,
                playlistCount: PlaylistStore.shared.playlists.count,
                hasShown: AppGroup.playlistUnlockShown
            )
            if shouldPend {
                hasPendingPlaylistUnlock = true
                AppGroup.hasPendingPlaylistUnlock = true
            }
        }
        return sound
    }

    /// 解放の待ち状態を消す（表示したとき・#216 / #324）。
    func clearPendingPlaylistUnlock() {
        hasPendingPlaylistUnlock = false
        AppGroup.hasPendingPlaylistUnlock = false
    }

    /// 取り込んだ音（プリセットを除く）の数（#280）。
    var customSoundCount: Int {
        sounds.filter { !$0.isPreset }.count
    }

    private func shouldEvaluatePlaylistUnlock(for sound: AlarmSound) -> Bool {
        guard !sound.isPreset else { return false }
        #if DEBUG
        // UIテストでは、解放の確認をするテストだけ有効にする（#216）
        return !AppGroup.isUITestRun || AppGroup.isUITestPlaylistUnlock
        #else
        return true
        #endif
    }

    /// 既存のカスタム音源のうち秒数が未記録のものを一度だけ補完して永続化する。
    /// バージョンアップで `durationSeconds` が追加される前にインポートされた音源向け（#17 罠1対応）。
    /// 計測済みの音源は対象外なので、起動のたびに全ファイルを読むことはない。
    /// - Returns: 補完して保存したか（ユーザープロパティの再送判定用）
    @discardableResult
    func backfillMissingDurations() -> Bool {
        var changed = false
        for index in sounds.indices
        where !sounds[index].isPreset && sounds[index].durationSeconds == nil {
            if let seconds = AudioConverter.shared.measureDurationSeconds(fileName: sounds[index].fileName) {
                sounds[index].durationSeconds = seconds
                changed = true
            }
        }
        if changed { save() }
        return changed
    }

    /// カスタム音源のうち秒数が未記録のものがあるか（バックフィル要否判定）
    func hasMissingDurations() -> Bool {
        sounds.contains { !$0.isPreset && $0.durationSeconds == nil }
    }

    /// 端末内の判定結果を保存する（#202）。
    func updateAnalysis(
        soundID: UUID,
        contentKind: SoundContentKind,
        bpm: Int?,
        vocalStartSeconds: Double?,
        analysisVersion: Int
    ) {
        guard let index = sounds.firstIndex(where: { $0.id == soundID }) else { return }
        sounds[index].contentKind = contentKind
        sounds[index].bpm = bpm
        sounds[index].vocalStartSeconds = vocalStartSeconds
        sounds[index].analysisVersion = analysisVersion
        save()
    }

    /// 画像を差し替える（#391）。
    /// 前の画像が候補でなければ（写真から選んだものなど）、ファイルを消す（#391 レビュー）。
    func updateThumbnail(soundID: UUID, fileName: String) {
        guard let index = sounds.firstIndex(where: { $0.id == soundID }) else { return }
        let previous = sounds[index].thumbnailFileName
        sounds[index].thumbnailFileName = fileName
        if let previous,
           previous != fileName,
           !(sounds[index].thumbnailCandidateFileNames ?? []).contains(previous) {
            SoundThumbnailStore.shared.delete(fileName: previous)
        }
        save()
    }

    func rename(_ sound: AlarmSound, to newName: String) {
        guard let index = sounds.firstIndex(where: { $0.id == sound.id }) else { return }
        // 自分の名前は比べる相手から外す（#372）
        let others = sounds.filter { $0.id != sound.id }.map(\.name)
        sounds[index].name = UniqueNameLogic.availableName(
            base: newName,
            existingNames: others
        )
        save()
    }

    func remove(_ sound: AlarmSound) {
        sounds.removeAll { $0.id == sound.id }
        // 最終アラーム用の大きくした版も一緒に消す（#119）
        BackupLoudVariantService.deleteVariant(for: sound.fileName)
        if !sound.isPreset {
            try? AudioConverter.shared.deleteSound(fileName: sound.fileName)
            // サムネイルと候補も一緒に消す（#86 / #391）
            if let thumbnailFileName = sound.thumbnailFileName {
                SoundThumbnailStore.shared.delete(fileName: thumbnailFileName)
            }
            for candidate in sound.thumbnailCandidateFileNames ?? [] {
                SoundThumbnailStore.shared.delete(fileName: candidate)
            }
        } else {
            // プリセット削除を記録し、再起動時に復活しないようにする（罠1）
            var dismissed = AppGroup.dismissedPresetFileNames
            dismissed.insert(sound.fileName)
            AppGroup.dismissedPresetFileNames = dismissed
        }
        save()
        // プレイリストからも外し、使っているアラームを再登録する（#160）。
        PlaylistStore.shared.removeTrack(fileName: sound.fileName)
    }

    /// ファイル名からサウンドの表示名を返す。
    /// 未登録のファイル名の場合はローカライズされた「見つかりません」文言を返し、
    /// 生ファイル名（UUID.caf）が表示されることを防ぐ。
    func displayName(for fileName: String) -> String {
        if fileName.isEmpty { return "" }
        return sounds.first { $0.fileName == fileName }?.name
            ?? String(localized: "sound_missing")
    }

    /// フォアグラウンド復帰時に再読み込み
    func reload() {
        load()
    }

#if DEBUG
    /// UIテスト用: カスタム音をクリアして空状態にする（プリセットは残す）
    func resetForUITest() {
        sounds = sounds.filter(\.isPreset)
        hasPendingPlaylistUnlock = false
        AppGroup.hasPendingPlaylistUnlock = false
        save()
    }

    /// UIテスト用: プリセット名を現在の言語で登録し直す（DEBUGのみ・#173）。
    func resetPresetNamesForUITest() {
        sounds.removeAll { $0.isPreset }
        registerPresets()
        save()
    }
#endif

    // MARK: - Persistence

    private func load() {
        guard let data = AppGroup.userDefaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([AlarmSound].self, from: data) else {
            return
        }
        sounds = decoded
        logger.info("Loaded \(self.sounds.count) sounds")
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(sounds) else { return }
        AppGroup.userDefaults.set(data, forKey: key)
    }

    /// プリセット音源の定義リスト。
    /// 音源追加手順:
    /// 1. CAF ファイル（PCM 16-bit / 44.1kHz / mono / 30秒以内 / 商用利用可）を
    ///    CustomSoundAlarm/Resources/Sounds/ に配置
    /// 2. 以下のリストに (fileName, labelKey) を追加
    /// 3. Localizable.strings（en/ja）に labelKey の翻訳を追加
    /// 4. docs/adding-preset-sounds.md も参照
    static let presetDefinitions: [PresetRegistration.Definition] = [
        PresetRegistration.Definition(fileName: "PresetMarimba.caf", labelKey: "preset_marimba"),
        PresetRegistration.Definition(fileName: "PresetBell.caf", labelKey: "preset_bell"),
        PresetRegistration.Definition(fileName: "PresetCrescendo.caf", labelKey: "preset_crescendo"),
        PresetRegistration.Definition(fileName: "PresetBeep.caf", labelKey: "preset_beep"),
        PresetRegistration.Definition(fileName: "PresetAscending.caf", labelKey: "preset_ascending"),
        PresetRegistration.Definition(fileName: "PresetDualTone.caf", labelKey: "preset_dual_tone"),
        PresetRegistration.Definition(fileName: "PresetMusicBox.caf", labelKey: "preset_music_box"),
    ]

    /// プリセット音源を登録（未登録かつ未削除のもののみ）
    private func registerPresets() {
        let existing = Set(sounds.map(\.fileName))
        let dismissed = AppGroup.dismissedPresetFileNames
        let toRegister = PresetRegistration.presetsToRegister(
            definitions: SoundStore.presetDefinitions,
            existingFileNames: existing,
            dismissedFileNames: dismissed
        )
        for def in toRegister {
            add(AlarmSound(
                name: String(localized: String.LocalizationValue(def.labelKey)),
                fileName: def.fileName,
                isPreset: true,
                durationSeconds: AudioConverter.shared.measureDurationSeconds(
                    fileName: def.fileName
                )
            ))
        }
        // 既存ユーザーのプリセットにも長さを記録する（プレイリストの合計時間表示・#151）
        var didBackfill = false
        for index in sounds.indices
        where sounds[index].isPreset && sounds[index].durationSeconds == nil {
            if let seconds = AudioConverter.shared.measureDurationSeconds(
                fileName: sounds[index].fileName
            ) {
                sounds[index].durationSeconds = seconds
                didBackfill = true
            }
        }
        if didBackfill {
            save()
        }
        if !toRegister.isEmpty {
            logger.info("Registered \(toRegister.count) preset sound(s)")
        }
    }

    /// 旧UserDefaults.standardからの一回限りマイグレーション
    private func migrateFromStandard() {
        let oldKey = key
        guard let oldData = UserDefaults.standard.data(forKey: oldKey),
              AppGroup.userDefaults.data(forKey: key) == nil else {
            return
        }
        AppGroup.userDefaults.set(oldData, forKey: key)
        UserDefaults.standard.removeObject(forKey: oldKey)
        logger.info("Migrated sounds from standard UserDefaults to app group")
    }
}

