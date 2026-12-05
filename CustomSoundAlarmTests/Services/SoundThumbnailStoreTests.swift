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

// MARK: - 移し替えと差し替え（#391 レビュー）

extension SoundThumbnailStoreTests {

    private static let pixelPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Y9Z0xkAAAAASUVORK5CYII=")!

    private func writePixel(_ name: String, in directory: URL) throws {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        try Self.pixelPNG.write(to: directory.appendingPathComponent(name))
    }

    @Test
    func imageFallsBackToTheLegacyFolder() throws {
        let store = SoundThumbnailStore.shared
        SoundThumbnailStore.resetMigrationForTesting()
        let name = "__legacy_thumbnail_\(UUID().uuidString).png"
        try writePixel(name, in: store.legacyThumbnailsDirectory)
        defer {
            try? FileManager.default.removeItem(
                at: store.thumbnailsDirectory.appendingPathComponent(name)
            )
            try? FileManager.default.removeItem(
                at: store.legacyThumbnailsDirectory.appendingPathComponent(name)
            )
        }

        #expect(store.image(fileName: name) != nil)
    }

    @Test
    func migrationMovesTheLegacyThumbnailToTheSharedFolder() throws {
        let store = SoundThumbnailStore.shared
        SoundThumbnailStore.resetMigrationForTesting()
        let name = "__migrated_thumbnail_\(UUID().uuidString).png"
        try writePixel(name, in: store.legacyThumbnailsDirectory)
        defer {
            try? FileManager.default.removeItem(
                at: store.thumbnailsDirectory.appendingPathComponent(name)
            )
        }

        store.migrateToAppGroupIfNeeded()

        #expect(
            FileManager.default.fileExists(
                atPath: store.thumbnailsDirectory.appendingPathComponent(name).path
            )
        )
        #expect(
            !FileManager.default.fileExists(
                atPath: store.legacyThumbnailsDirectory.appendingPathComponent(name).path
            )
        )
    }

    @Test
    func replacingAPhotoDeletesThePreviousPhoto() throws {
        let store = SoundStore.shared
        let thumbnails = SoundThumbnailStore.shared.thumbnailsDirectory
        let photo1 = "__photo1_\(UUID().uuidString).jpg"
        let photo2 = "__photo2_\(UUID().uuidString).jpg"
        try writePixel(photo1, in: thumbnails)
        try writePixel(photo2, in: thumbnails)
        let fileName = "__photo_test_\(UUID().uuidString).caf"
        let sound = AlarmSound(
            name: "Photo test",
            fileName: fileName,
            thumbnailFileName: photo1,
            thumbnailCandidateFileNames: [],
            importKind: "video"
        )
        store.add(sound)
        defer {
            if let added = store.sounds.first(where: { $0.fileName == fileName }) {
                store.remove(added)
            }
            for name in [photo1, photo2] {
                try? FileManager.default.removeItem(
                    at: thumbnails.appendingPathComponent(name)
                )
            }
        }

        store.updateThumbnail(soundID: sound.id, fileName: photo2)

        #expect(!FileManager.default.fileExists(
            atPath: thumbnails.appendingPathComponent(photo1).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: thumbnails.appendingPathComponent(photo2).path
        ))
    }

    @Test
    func replacingACandidateWithAPhotoKeepsTheCandidate() throws {
        let store = SoundStore.shared
        let thumbnails = SoundThumbnailStore.shared.thumbnailsDirectory
        let candidate = "__candidate_keep_\(UUID().uuidString).jpg"
        let photo = "__photo_keep_\(UUID().uuidString).jpg"
        try writePixel(candidate, in: thumbnails)
        try writePixel(photo, in: thumbnails)
        let fileName = "__candidate_photo_test_\(UUID().uuidString).caf"
        let sound = AlarmSound(
            name: "Candidate test",
            fileName: fileName,
            thumbnailFileName: candidate,
            thumbnailCandidateFileNames: [candidate],
            importKind: "video"
        )
        store.add(sound)
        defer {
            if let added = store.sounds.first(where: { $0.fileName == fileName }) {
                store.remove(added)
            }
            for name in [candidate, photo] {
                try? FileManager.default.removeItem(
                    at: thumbnails.appendingPathComponent(name)
                )
            }
        }

        store.updateThumbnail(soundID: sound.id, fileName: photo)

        #expect(FileManager.default.fileExists(
            atPath: thumbnails.appendingPathComponent(candidate).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: thumbnails.appendingPathComponent(photo).path
        ))
    }
}
