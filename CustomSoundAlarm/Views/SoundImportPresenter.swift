import SwiftUI
import UniformTypeIdentifiers

/// 取り込み提示（動画シート / ファイル選択 / 音声クロップ）を再利用可能にした ViewModifier（#101 B）。
/// SoundSelectionView と AlarmDetailView の両方で同じ modifier を使い、提示場所だけを変える。
/// 中身の処理（handleImport / importSound / supportedTypes）は SoundSelectionView から
/// そのまま切り出したもので、挙動は変えない。
struct SoundImportModifier: ViewModifier {
    @Binding var selectedSound: AlarmSound?
    @Binding var isImporting: Bool
    @Binding var pendingAudio: PendingAudioImport?
    @Binding var showingVideoImport: Bool
    @Binding var errorMessage: String?
    @Binding var volumeBoostedFileName: String?
    /// 取り込み画面（切り取り・動画）が閉じたとき（#216）
    var onImportFlowDismissed: (() -> Void)?
    /// 取り込みを保存できたとき（#246）。経路も渡す（#392）。
    var onImportSaved: ((AlarmSound, SoundImportSource) -> Void)?
    /// UIテスト用: 動画の切り取り画面を直接開く（#237）
    var initialVideoURL: URL?
    /// ファイルから選んだ動画（#392）
    @State private var pendingVideoURL: URL?

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: Self.supportedTypes,
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            .sheet(item: $pendingAudio, onDismiss: onImportFlowDismissed) { pending in
                NavigationStack {
                    AudioCropView(
                        source: pending,
                        selectedSound: $selectedSound,
                        customSoundSource: pending.source,
                        onSaved: {
                            if let sound = selectedSound {
                                onImportSaved?(sound, pending.source)
                            }
                        },
                        volumeBoostedFileName: $volumeBoostedFileName
                    )
                }
                .interactiveDismissDisabled()
            }
            .sheet(isPresented: $showingVideoImport, onDismiss: {
                pendingVideoURL = nil
                onImportFlowDismissed?()
            }) {
                NavigationStack {
                    VideoImportFlow(
                        selectedSound: $selectedSound,
                        initialFileURL: pendingVideoURL ?? initialVideoURL,
                        onSaved: {
                            if let sound = selectedSound {
                                onImportSaved?(sound, .video)
                            }
                        },
                        volumeBoostedFileName: $volumeBoostedFileName
                    )
                }
                .interactiveDismissDisabled()
            }
    }

    private static let supportedTypes: [UTType] = [
        .mp3, .aiff, .wav, .mpeg4Audio,
        UTType("com.apple.coreaudio-format") ?? .audio,
        .audio,
        // ファイルから動画も選べる（#392）。動画は動画の切り取り画面へ渡す。
        .movie, .mpeg4Movie, .quickTimeMovie
    ]

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            importSound(from: url)
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    /// 選択された音声ファイルを波形クロップUIに渡す（#77）。
    /// security-scoped resource の寿命を最小化するため、
    /// 選択直後に temp へコピー → 即解放する（VideoImportFlow の罠1 対策と同じ）。
    /// 変換・保存はクロップUI（AudioCropView）内で行う。
    /// 取り込み時の名前整形は SoundNameFormatter.sanitizedFileName で行う（#93-2a）。
    private func importSound(from url: URL) {
        guard url.startAccessingSecurityScopedResource() else {
            errorMessage = String(localized: "file_access_denied")
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }

        // 元のファイル名を残したまま temp へコピーする（名前の整形に使う）
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let tempURL = directory.appendingPathComponent(url.lastPathComponent)
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            try FileManager.default.copyItem(at: url, to: tempURL)
        } catch {
            errorMessage = error.localizedDescription
            return
        }

        if isVideoFile(tempURL) {
            // 動画は動画の切り取り画面へ（#392）
            pendingVideoURL = tempURL
            showingVideoImport = true
        } else {
            pendingAudio = PendingAudioImport(
                url: tempURL,
                name: SoundNameFormatter.sanitizedFileName(url.lastPathComponent)
            )
        }
    }

    private func isVideoFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .movie)
    }
}

extension View {
    func soundImport(
        selectedSound: Binding<AlarmSound?>,
        isImporting: Binding<Bool>,
        pendingAudio: Binding<PendingAudioImport?>,
        showingVideoImport: Binding<Bool>,
        errorMessage: Binding<String?>,
        volumeBoostedFileName: Binding<String?>,
        onImportFlowDismissed: (() -> Void)? = nil,
        onImportSaved: ((AlarmSound, SoundImportSource) -> Void)? = nil,
        initialVideoURL: URL? = nil
    ) -> some View {
        modifier(SoundImportModifier(
            selectedSound: selectedSound,
            isImporting: isImporting,
            pendingAudio: pendingAudio,
            showingVideoImport: showingVideoImport,
            errorMessage: errorMessage,
            volumeBoostedFileName: volumeBoostedFileName,
            onImportFlowDismissed: onImportFlowDismissed,
            onImportSaved: onImportSaved,
            initialVideoURL: initialVideoURL
        ))
    }
}
