import Foundation

/// プレイリストの提案で作る中身（#207 / #338）。
///
/// カードに並べる音と、実際にプレイリストへ入る音は、この同じ計画から作る。
struct PlaylistSuggestionPlan: Equatable, Sendable {
    /// カードに並べる音の数（#338）。
    static let previewCount = 3

    let sounds: [AlarmSound]
    let name: String

    var trackCount: Int { sounds.count }
    var totalSeconds: TimeInterval { PlaylistSuggestionLogic.totalSeconds(sounds) }
    var previewSounds: [AlarmSound] { Array(sounds.prefix(Self.previewCount)) }
    var summary: PlaylistSummary {
        PlaylistSummary(
            name: name,
            trackCount: trackCount,
            totalSeconds: totalSeconds
        )
    }
}

/// プレイリストの名前・曲数・合計時間（#338）。カードと選ぶ画面で同じ行を出す。
struct PlaylistSummary: Equatable, Sendable {
    let name: String
    let trackCount: Int
    let totalSeconds: TimeInterval

    init(name: String, trackCount: Int, totalSeconds: TimeInterval) {
        self.name = name
        self.trackCount = trackCount
        self.totalSeconds = totalSeconds
    }

    init(playlist: Playlist, sounds: [AlarmSound]) {
        let durations = playlist.tracks.map { track in
            sounds.first { $0.fileName == track.soundFileName }?.durationSeconds ?? 0
        }
        self.init(
            name: playlist.name,
            trackCount: playlist.tracks.count,
            totalSeconds: PlaylistRenderLogic.totalDuration(
                trackDurations: durations,
                transition: playlist.transition
            )
        )
    }

    var durationText: String {
        PlaylistSuggestionLogic.formatDuration(totalSeconds)
    }

    var detailText: String {
        String(
            format: String(localized: "playlist_unlock_summary_fmt"),
            trackCount,
            durationText
        )
    }
}

/// プレイリストの「作る1行」の条件と中身（#207）。
enum PlaylistSuggestionLogic {
    static let maxTracks = 10

    /// プレイリストが無く、取り込んだ音が2つ以上あるときだけ出す。
    static func shouldShow(playlistCount: Int, importedSoundCount: Int) -> Bool {
        playlistCount == 0 && importedSoundCount >= 2
    }

    /// 最近使った順に最大 `maxTracks` 曲。
    static func selectedSounds(
        imported: [AlarmSound],
        recentFileNames: [String],
        maxTracks: Int = maxTracks
    ) -> [AlarmSound] {
        Array(
            SoundPickerLogic.mySoundsByRecentUse(
                in: imported,
                recentFileNames: recentFileNames
            )
            .prefix(maxTracks)
        )
    }

    static func totalSeconds(_ sounds: [AlarmSound]) -> TimeInterval {
        sounds.reduce(0) { $0 + ($1.durationSeconds ?? 0) }
    }

    /// カードの表示と作成で共有する計画（#338）。
    /// 音の並びは最近使った順で最大10曲、名前は空いている最小の番号。
    static func plan(
        imported: [AlarmSound],
        recentFileNames: [String],
        baseName: String,
        existingNames: [String]
    ) -> PlaylistSuggestionPlan? {
        let sounds = selectedSounds(
            imported: imported,
            recentFileNames: recentFileNames
        )
        guard sounds.count >= 2 else { return nil }
        return PlaylistSuggestionPlan(
            sounds: sounds,
            name: availableName(base: baseName, existingNames: existingNames)
        )
    }

    /// 秒 → "5:12" 形式。カードの合計時間に使う（#338）。
    static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// 同じ名前が既にあるとき、空いている最小の番号を付ける。
    /// 例: なし→「マイプレイリスト」、無印あり→「マイプレイリスト 2」。
    static func availableName(base: String, existingNames: [String]) -> String {
        let existing = Set(existingNames)
        guard existing.contains(base) else { return base }
        var number = 2
        while existing.contains("\(base) \(number)") {
            number += 1
        }
        return "\(base) \(number)"
    }

    /// 提案から作るプレイリストの鳴らし方。
    static let playOrder: PlaylistPlayOrder = .oneRandom

    /// 提案から作るプレイリストの曲。
    static func makeTracks(from sounds: [AlarmSound]) -> [PlaylistTrack] {
        sounds.map { PlaylistTrack(soundFileName: $0.fileName) }
    }
}

/// 提案からプレイリストを作る（#207）。
@MainActor
enum PlaylistSuggestionService {
    /// いま作ると入る中身。カードの表示と作成で同じものを使う（#338）。
    static func plan() -> PlaylistSuggestionPlan? {
        let store = SoundStore.shared
        let imported = store.sounds.filter { !$0.isPreset }
        let existing = Set(store.sounds.map(\.fileName))
        let recent = SoundUsageHistory.recentFileNames(
            limit: store.sounds.count,
            existingFileNames: existing
        )
        return PlaylistSuggestionLogic.plan(
            imported: imported,
            recentFileNames: recent,
            baseName: String(localized: "playlist_suggestion_name"),
            existingNames: PlaylistStore.shared.playlists.map(\.name)
        )
    }

    /// 作ったプレイリスト。2曲未満なら作らない。
    /// `preparedPlan` を渡すと、カードに並べた音と同じ中身で作る。
    static func create(
        source: PlaylistSource = .suggestion,
        using preparedPlan: PlaylistSuggestionPlan? = nil
    ) -> Playlist? {
        guard let plan = preparedPlan ?? plan() else { return nil }
        let playlist = PlaylistStore.shared.add(
            name: plan.name,
            tracks: PlaylistSuggestionLogic.makeTracks(from: plan.sounds),
            playOrder: PlaylistSuggestionLogic.playOrder
        )
        AnalyticsService.shared.capture(.playlistCreated(
            trackCount: plan.sounds.count,
            totalSecondsBucket: AnalyticsBuckets.playlistSecondsBucket(
                seconds: plan.totalSeconds
            ),
            playOrder: PlaylistSuggestionLogic.playOrder,
            transition: .off,
            source: source
        ))
        return playlist
    }
}
