import SwiftUI

/// アラームの「音」を1つ選ぶ画面（#160 PR-2）。
/// ライブラリと同じ並び（プレイリスト／自分の音／プリセット）から1つ選ぶ。
struct AlarmSoundChoiceView: View {
    @Binding var playlistID: UUID?
    @Binding var selectedSound: AlarmSound?
    @Binding var volumeBoostedFileName: String?
    /// 無音のアラームを直すときなど、選んだ瞬間に閉じたい画面用（#256）
    var onSelection: ((AlarmSound?, UUID?) -> Void)?
    /// 取り込みを保存してこの画面を閉じたあと（#357）。編集画面で音の行を光らせる。
    var onImportedAndReturned: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var store = PlaylistStore.shared
    @State private var soundStore = SoundStore.shared
    @State private var audioPlayer = AudioPlayer.shared
    @State private var editingPlaylist: Playlist?
    @State private var showingNewPlaylist = false
    @State private var musicLibrary = MusicLibraryImportController()
    /// 取り込みの保存まで終わり、シートが閉じたら編集画面へ戻る（#357）
    @State private var returnsAfterImport = false
    /// 取り込みで保存した音（#357）。無音を直す画面では、これを選んだ扱いにする。
    @State private var importedSound: AlarmSound?
    /// 画像を変えるシート（#391）
    @State private var changingImageSound: AlarmSound?

    private var importedCount: Int {
        SoundPickerLogic.mySounds(in: soundStore.sounds).count
    }

    var body: some View {
        List {
            SoundLibrarySections(
                isSelecting: true,
                selectedSound: $selectedSound,
                musicLibrary: musicLibrary,
                selectionActive: playlistID == nil,
                onSelect: { sound in
                    // 選んでも画面は閉じない。タップで鳴らした音を確かめてから戻れる（#196）
                    playlistID = nil
                    selectedSound = sound
                    onSelection?(sound, nil)
                },
                middle: AnyView(playlistSectionView),
                volumeBoostedFileName: $volumeBoostedFileName,
                // 取り込みのシートが閉じきってから、この画面を閉じて編集画面へ戻る（#357）
                onImportFlowDismissed: {
                    guard returnsAfterImport else { return }
                    if let onSelection, let importedSound {
                        // 無音を直す画面は、選んだ時点で親が閉じる（#256）。
                        // ここで dismiss も呼ぶと二重に閉じるので、渡すだけにする。
                        onSelection(importedSound, nil)
                    } else {
                        dismiss()
                    }
                },
                onImportedSound: { sound, source in
                    // 保存したときだけ「戻る予定」を立てる。キャンセルでは立てない。
                    returnsAfterImport = true
                    importedSound = sound
                    let decision = SoundImportLandingLogic.decide(
                        isInsideEditor: true,
                        hasQueuedShare: false
                    )
                    AnalyticsService.shared.capture(.soundImportLanded(
                        source: source,
                        destination: decision.destination
                    ))
                },
                onChangeImage: { sound in
                    changingImageSound = sound
                }
            )
        }
        .accessibilityIdentifier("alarmSoundChoice.root")
        .warmListBackground()
        .sheet(item: $changingImageSound) { sound in
            SoundImagePickerSheet(soundID: sound.id)
        }
        .musicLibraryImport(musicLibrary)
        .navigationTitle(String(localized: "sound"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            // 画面を閉じたら試し聴きを止める（#196）
            if SoundPreviewLogic.shouldStop(playingFileName: audioPlayer.playingFileName) {
                audioPlayer.stop()
            }
            // 取り込みから戻ったときは、編集画面の遷移が終わってから音の行を光らせる（#357）
            if returnsAfterImport {
                returnsAfterImport = false
                onImportedAndReturned?()
            }
        }
        .onChange(of: selectedSound?.id) { _, newValue in
            // 取り込みで新しい音が選ばれたら、プレイリスト選択を解除する
            if newValue != nil { playlistID = nil }
        }
        .sheet(isPresented: $showingNewPlaylist) {
            NavigationStack {
                PlaylistEditorView(
                    playlist: nil,
                    creationSource: .soundChoice
                ) { playlist in
                    playlistID = playlist.id
                    selectedSound = nil
                    onSelection?(nil, playlist.id)
                }
            }
        }
        .sheet(item: $editingPlaylist) { playlist in
            NavigationStack {
                PlaylistEditorView(playlist: playlist) { _ in }
            }
        }
    }

    // MARK: - Playlists (#207)

    @ViewBuilder
    private var playlistSectionView: some View {
        if store.playlists.isEmpty {
            if PlaylistSuggestionLogic.shouldShow(
                playlistCount: 0,
                importedSoundCount: importedCount
            ) {
                Section {
                    PlaylistSuggestionRow(
                        importedCount: importedCount,
                        subtitle: "playlist_suggestion_alarm_subtitle"
                    ) {
                        createSuggestedPlaylist()
                    }
                    .accessibilityIdentifier("alarmSoundChoice.playlistSuggestion")
                }
            }
        } else {
            Section {
                ForEach(PlaylistOrdering.newestFirst(store.playlists)) { playlist in
                    HStack(spacing: 12) {
                        Button {
                            select(playlist)
                        } label: {
                            PlaylistRowLabel(
                                playlist: playlist,
                                isSelected: playlistID == playlist.id
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(
                            "alarmSoundChoice.playlist.\(playlist.name)"
                        )

                        Button {
                            editingPlaylist = playlist
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("edit"))
                        .accessibilityIdentifier(
                            "alarmSoundChoice.edit.\(playlist.name)"
                        )
                    }
                }

                Button {
                    showingNewPlaylist = true
                } label: {
                    Label("playlist_new", systemImage: "plus")
                }
                .accessibilityIdentifier("alarmSoundChoice.addPlaylist")
            } header: {
                PlaylistSectionHeader()
            }
        }
    }

    private func createSuggestedPlaylist() {
        if let playlist = PlaylistSuggestionService.create() {
            playlistID = playlist.id
            selectedSound = nil
            onSelection?(nil, playlist.id)
            dismiss()
        }
    }

    private func select(_ playlist: Playlist) {
        playlistID = playlist.id
        selectedSound = nil
        onSelection?(nil, playlist.id)
        dismiss()
    }
}
