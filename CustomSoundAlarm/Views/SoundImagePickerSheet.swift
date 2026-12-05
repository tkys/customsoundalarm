import SwiftUI
import PhotosUI

/// 音の画像を変えるシート（#391）。
/// 上に取り込み時の候補、下に「写真から選ぶ」。説明の文は置かない。
struct SoundImagePickerSheet: View {
    let soundID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var soundStore = SoundStore.shared
    @State private var selectedItem: PhotosPickerItem?

    private var sound: AlarmSound? {
        soundStore.sounds.first { $0.id == soundID }
    }

    private var candidates: [String] {
        sound?.thumbnailCandidateFileNames ?? []
    }

    private var currentFileName: String? {
        sound?.thumbnailFileName
    }

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 8),
        count: 4
    )

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if !candidates.isEmpty {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(Array(candidates.enumerated()), id: \.element) { index, name in
                                candidateButton(name: name, index: index)
                            }
                        }
                    }

                    PhotosPicker(selection: $selectedItem, matching: .images) {
                        Label("video_source_photo_row", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("changeImage.photo")
                }
                .padding(20)
            }
            .navigationTitle(String(localized: "change_image"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: selectedItem) { _, item in
            guard let item else { return }
            Task { await applyPhoto(item) }
        }
    }

    private func candidateButton(name: String, index: Int) -> some View {
        Button {
            chooseCandidate(name)
        } label: {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let image = SoundThumbnailStore.shared.image(fileName: name) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color.secondary.opacity(0.15)
                    }
                }
                .frame(width: 62, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                if name == currentFileName {
                    Image(systemName: "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Color.actionText)
                        .padding(3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("changeImage.candidate.\(index)")
    }

    private func chooseCandidate(_ name: String) {
        guard let sound else { return }
        soundStore.updateThumbnail(soundID: sound.id, fileName: name)
        recordChange(source: sound.importKind == "video" ? .frame : .artwork, sound: sound)
        dismiss()
    }

    private func applyPhoto(_ item: PhotosPickerItem) async {
        guard let sound,
              let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)?.cgImage,
              let name = SoundThumbnailStore.shared.saveSquare(image) else {
            return
        }
        soundStore.updateThumbnail(soundID: sound.id, fileName: name)
        recordChange(source: .photo, sound: sound)
        dismiss()
    }

    private func recordChange(source: ThumbnailChangeSource, sound: AlarmSound) {
        AnalyticsService.shared.capture(.soundThumbnailChanged(
            source: source,
            soundKind: soundKind(sound)
        ))
    }

    private func soundKind(_ sound: AlarmSound) -> ThumbnailSoundKind {
        switch sound.importKind {
        case "video": return .video
        case "music": return .music
        default: return .audio
        }
    }
}
