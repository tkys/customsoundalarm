import Testing
import Foundation
@testable import CustomSoundAlarm

/// 画像の候補と後片付け（#391）。
@MainActor
@Suite(.serialized)
struct SoundThumbnailStoreTests {

    @Test
    func removingASoundDeletesItsThumbnailAndCandidates() throws {
        let store = SoundStore.shared
        let directory = SoundThumbnailStore.shared.thumbnailsDirectory
        let names = (1...3).map { "__candidate_\(UUID().uuidString)_\($0).jpg" }
        for name in names {
            try Data("test".utf8).write(
                to: directory.appendingPathComponent(name)
            )
        }
        let fileName = "__thumbnail_test_\(UUID().uuidString).caf"
        let sound = AlarmSound(
            name: "Thumbnail test",
            fileName: fileName,
            thumbnailFileName: names[0],
            thumbnailCandidateFileNames: names,
            importKind: "video"
        )
        store.add(sound)
        defer {
            if let added = store.sounds.first(where: { $0.fileName == fileName }) {
                store.remove(added)
            }
            for name in names {
                try? FileManager.default.removeItem(
                    at: directory.appendingPathComponent(name)
                )
            }
        }

        store.remove(sound)

        for name in names {
            #expect(
                !FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent(name).path
                ),
                "\(name) should be removed"
            )
        }
    }
}
