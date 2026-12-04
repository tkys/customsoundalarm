import Testing
import Foundation
@testable import CustomSoundAlarm

/// 保存するときに同じ名前へ番号を付ける（#372）。
/// 実ストアに一時的に足して、最後に消す。
@MainActor
@Suite(.serialized)
struct UniqueNameStoreTests {

    // MARK: - 音

    @Test
    func soundAddAndRenameUseUniqueNames() {
        let store = SoundStore.shared
        let base = "NameTest-\(UUID().uuidString)"
        let file1 = "__name_test_1_\(UUID().uuidString).caf"
        let file2 = "__name_test_2_\(UUID().uuidString).caf"
        let file3 = "__name_test_3_\(UUID().uuidString).caf"
        defer {
            for file in [file1, file2, file3] {
                if let sound = store.sounds.first(where: { $0.fileName == file }) {
                    store.remove(sound)
                }
            }
            store.clearPendingPlaylistUnlock()
        }

        store.add(AlarmSound(name: "  \(base)  ", fileName: file1))
        #expect(store.sounds.first { $0.fileName == file1 }?.name == base)

        // 大文字小文字と前後の空白を無視して重複を判定する
        let saved = store.add(AlarmSound(name: base.uppercased(), fileName: file2))
        // 取り込み画面が選ぶのは、番号の付いた保存後の音
        #expect(saved.name == "\(base.uppercased()) 2")
        #expect(
            store.sounds.first { $0.fileName == file2 }?.name
                == "\(base.uppercased()) 2"
        )
        store.add(AlarmSound(name: "   \(base.lowercased())  ", fileName: file3))
        #expect(
            store.sounds.first { $0.fileName == file3 }?.name
                == "\(base.lowercased()) 3"
        )

        // 自分自身の名前は比べる相手から外す
        let first = store.sounds.first { $0.fileName == file1 }!
        store.rename(first, to: first.name)
        #expect(store.sounds.first { $0.fileName == file1 }?.name == base)

        // ほかの音と同じ名前に変えると番号が付く
        let secondName = store.sounds.first { $0.fileName == file2 }!.name
        store.rename(first, to: secondName)
        #expect(
            store.sounds.first { $0.fileName == file1 }?.name
                == "\(secondName) 2"
        )
    }

    @Test
    func soundNamesCompareWithPresets() throws {
        let store = SoundStore.shared
        let presetName = try #require(
            store.sounds.first(where: { $0.isPreset })?.name
        )
        let fileName = "__name_test_preset_\(UUID().uuidString).caf"
        let expected = UniqueNameLogic.availableName(
            base: presetName,
            existingNames: store.sounds.map(\.name)
        )
        defer {
            if let sound = store.sounds.first(where: { $0.fileName == fileName }) {
                store.remove(sound)
            }
            store.clearPendingPlaylistUnlock()
        }

        store.add(AlarmSound(name: presetName, fileName: fileName))
        #expect(store.sounds.first { $0.fileName == fileName }?.name == expected)
        #expect(expected != presetName, "preset と同じ名前には番号が付く")
    }

    // MARK: - プレイリスト

    @Test
    func playlistAddAndRenameUseUniqueNames() {
        let store = PlaylistStore.shared
        let base = "PlaylistNameTest-\(UUID().uuidString)"
        let first = store.add(name: base)
        let second = store.add(name: " \(base.uppercased()) ")
        defer {
            store.remove(id: first.id)
            store.remove(id: second.id)
        }

        #expect(store.playlist(id: first.id)?.name == base)
        #expect(
            store.playlist(id: second.id)?.name
                == "\(base.uppercased()) 2"
        )

        // 自分自身の名前は比べる相手から外す
        var renamedFirst = first
        renamedFirst.name = base
        store.upsert(renamedFirst)
        #expect(store.playlist(id: first.id)?.name == base)

        // ほかのプレイリストと同じ名前に変えると番号が付く
        var renamedSecond = second
        renamedSecond.name = base
        store.upsert(renamedSecond)
        #expect(
            store.playlist(id: second.id)?.name == "\(base) 2"
        )
    }
}
