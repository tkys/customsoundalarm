import Testing
import Foundation
@testable import CustomSoundAlarm

/// プレイリストの「作る1行」の条件と中身（#207）。
struct PlaylistSuggestionLogicTests {

    private func sound(_ name: String) -> AlarmSound {
        AlarmSound(name: name, fileName: "\(name).caf", durationSeconds: 10)
    }

    @Test
    func shownOnlyWithoutPlaylistsAndWithTwoImportedSounds() {
        #expect(PlaylistSuggestionLogic.shouldShow(playlistCount: 0, importedSoundCount: 2))
        #expect(PlaylistSuggestionLogic.shouldShow(playlistCount: 0, importedSoundCount: 10))
        #expect(!PlaylistSuggestionLogic.shouldShow(playlistCount: 0, importedSoundCount: 1))
        #expect(!PlaylistSuggestionLogic.shouldShow(playlistCount: 1, importedSoundCount: 5))
    }

    @Test
    func selectedSoundsUseRecentOrderAndStopAtTen() {
        let imported = (1...12).map { sound("sound\($0)") }
        let recent = (1...12).reversed().map { "sound\($0).caf" }

        let selected = PlaylistSuggestionLogic.selectedSounds(
            imported: imported,
            recentFileNames: recent
        )
        #expect(selected.count == 10)
        #expect(selected.map(\.fileName).first == "sound12.caf")
        #expect(selected.map(\.fileName).last == "sound3.caf")
    }

    @Test
    func selectedSoundsKeepRecentFirstThenOriginalOrder() {
        let imported = [sound("a"), sound("b"), sound("c")]
        let selected = PlaylistSuggestionLogic.selectedSounds(
            imported: imported,
            recentFileNames: ["c.caf"]
        )
        #expect(selected.map(\.fileName) == ["c.caf", "a.caf", "b.caf"])
    }

    @Test
    func createdPlaylistUsesTheSelectedSoundsAndOneRandom() {
        let sounds = [sound("a"), sound("b"), sound("c")]
        let tracks = PlaylistSuggestionLogic.makeTracks(from: sounds)
        #expect(tracks.map(\.soundFileName) == ["a.caf", "b.caf", "c.caf"])
        #expect(PlaylistSuggestionLogic.playOrder == .oneRandom)
        #expect(PlaylistSuggestionLogic.totalSeconds(sounds) == 30)
    }

    @Test
    func totalSecondsIgnoresUnknownDurations() {
        let sounds = [
            AlarmSound(name: "a", fileName: "a.caf", durationSeconds: 12),
            AlarmSound(name: "b", fileName: "b.caf"),
        ]
        #expect(PlaylistSuggestionLogic.totalSeconds(sounds) == 12)
    }

    @Test
    func availableNameUsesTheSmallestFreeNumber() {
        let base = "マイプレイリスト"
        #expect(PlaylistSuggestionLogic.availableName(
            base: base, existingNames: []
        ) == base)
        #expect(PlaylistSuggestionLogic.availableName(
            base: base, existingNames: [base]
        ) == "\(base) 2")
        #expect(PlaylistSuggestionLogic.availableName(
            base: base, existingNames: [base, "\(base) 2"]
        ) == "\(base) 3")
        #expect(PlaylistSuggestionLogic.availableName(
            base: base, existingNames: ["\(base) 2"]
        ) == base)
    }

    @Test
    func planPreviewMatchesTheFirstThreeTracks() throws {
        let imported = (1...5).map { sound("sound\($0)") }
        let plan = try #require(PlaylistSuggestionLogic.plan(
            imported: imported,
            recentFileNames: [],
            baseName: "My Playlist",
            existingNames: []
        ))
        let tracks = PlaylistSuggestionLogic.makeTracks(from: plan.sounds)

        #expect(plan.previewSounds.count == 3)
        #expect(plan.previewSounds == Array(plan.sounds.prefix(3)))
        #expect(
            plan.previewSounds.map(\.fileName)
                == Array(tracks.prefix(3)).map(\.soundFileName)
        )
        #expect(plan.summary.trackCount == 5)
        #expect(plan.summary.totalSeconds == 50)
    }

    @Test
    func planSummaryMatchesTheCreatedPlaylistSummary() throws {
        let imported = (1...4).map { sound("sound\($0)") }
        let plan = try #require(PlaylistSuggestionLogic.plan(
            imported: imported,
            recentFileNames: [],
            baseName: "My Playlist",
            existingNames: []
        ))
        let playlist = Playlist(
            name: plan.name,
            tracks: PlaylistSuggestionLogic.makeTracks(from: plan.sounds),
            transition: .off
        )
        #expect(
            PlaylistSummary(playlist: playlist, sounds: plan.sounds) == plan.summary
        )
    }

    @Test
    func planNeedsAtLeastTwoSounds() {
        #expect(PlaylistSuggestionLogic.plan(
            imported: [sound("a")],
            recentFileNames: [],
            baseName: "My Playlist",
            existingNames: []
        ) == nil)
    }

    @Test
    func durationTextUsesMinutesAndSeconds() {
        #expect(PlaylistSuggestionLogic.formatDuration(0) == "0:00")
        #expect(PlaylistSuggestionLogic.formatDuration(312) == "5:12")
        #expect(PlaylistSuggestionLogic.formatDuration(3600) == "60:00")
    }

    @Test
    func playlistSummaryUsesThePlaylistTracks() {
        let a = sound("a")
        var b = sound("b")
        b.durationSeconds = 20
        let playlist = Playlist(
            name: "My Playlist",
            tracks: [
                PlaylistTrack(soundFileName: a.fileName),
                PlaylistTrack(soundFileName: b.fileName)
            ],
            transition: .off
        )
        let summary = PlaylistSummary(playlist: playlist, sounds: [a, b])
        #expect(summary.name == "My Playlist")
        #expect(summary.trackCount == 2)
        #expect(summary.totalSeconds == 30)
        #expect(summary.durationText == "0:30")
    }
}
