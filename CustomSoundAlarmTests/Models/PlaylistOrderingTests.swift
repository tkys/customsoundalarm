import Testing
import Foundation
@testable import CustomSoundAlarm

/// プレイリストの表示順（#372）。
struct PlaylistOrderingTests {

    @Test
    func newestFirstReversesTheSavedOrder() {
        let a = Playlist(name: "A", tracks: [])
        let b = Playlist(name: "B", tracks: [])
        let c = Playlist(name: "C", tracks: [])

        #expect(
            PlaylistOrdering.newestFirst([a, b, c]).map(\.name) == ["C", "B", "A"]
        )
        #expect(PlaylistOrdering.newestFirst([]).isEmpty)
        #expect(PlaylistOrdering.newestFirst([a]).map(\.name) == ["A"])
    }
}
