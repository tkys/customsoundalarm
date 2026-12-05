import SwiftUI

/// ルートのタブ（#160 PR-2）。アラームとライブラリ。
enum RootTab: Hashable {
    case alarms
    case library
}

struct RootTabView: View {
    @State private var selection: RootTab = {
        #if DEBUG
        if AppGroup.isUITestOpenLibrary { return .library }
        #endif
        return .alarms
    }()
    @State private var unlock = PlaylistUnlockCoordinator.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    /// 解放シートの表示（coordinator の変更をローカル状態に写す・#216）
    @State private var showingUnlock = false
    /// 作ったあとに使うアラームを選ぶ（#324）
    @State private var apply = PlaylistApplyCoordinator.shared
    @State private var shareLanding = ShareImportLanding.shared
    /// スクリーンショット用（DEBUGのみ・#239）
    @State private var showingShareReceipt = false
    /// スクリーンショット・UIテスト用の共有カード（DEBUGのみ・#393）
    @State private var showingShareCard = false
    /// コントロールセンターから開く要求（#272）
    @State private var controlOpenKind: ControlOpenKind?
    @State private var controlRouter = ControlOpenRouter.shared
    /// ライブラリを前面にいる間に1回だけ記録する（#339）
    @State private var libraryOpen = LibraryOpenLogic()
    /// コードからライブラリへ切り替えた印（via=auto の見分け・#339）
    @State private var programmaticLibraryOpen = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selection) {
            ContentView(controlOpenKind: $controlOpenKind)
                .tabItem {
                    Label(String(localized: "alarm_title"), systemImage: "alarm.fill")
                }
                .tag(RootTab.alarms)

            LibraryView()
                .tabItem {
                    Label(String(localized: "library_title"), systemImage: "music.note.list")
                }
                .tag(RootTab.library)
        }
        // 文字・押せるアイコンは濃いオレンジ（#174）。タブの選択中は
        // App 側の UITabBarAppearance でブランドのオレンジに固定する。
        .tint(Color.actionText)
        // スクリーンショット撮影用の外観固定（DEBUGのみ・#173）。
        .preferredColorScheme(uiTestColorScheme)
        .task {
            // 端末の外観を記録する（#291）。画面の見た目は変えない。
            recordAnalyticsAppearance()
            // 起動直後からライブラリを開いているとき（#339）
            if selection == .library {
                recordLibraryOpened(via: .auto)
            }
            if let kind = controlRouter.pending {
                controlRouter.pending = nil
                handleControlOpen(kind)
            }
            #if DEBUG
            if AppGroup.isUITestControlList {
                handleControlOpen(.list)
            } else if AppGroup.isUITestControlAdd {
                handleControlOpen(.add)
            }
            if AppGroup.isUITestShowShareReceipt {
                showingShareReceipt = true
            }
            if AppGroup.isUITestOpenShareCard {
                showingShareCard = true
            }
            if ShareCardPendingIngestor.presentIfNeeded() {
                selection = .alarms
            }
            if AppGroup.isUITestShowPlaylistUnlock {
                try? await Task.sleep(for: .milliseconds(500))
                unlock.presentForUITest()
            }
            #endif
        }
        .onOpenURL { url in
            guard url.scheme == "customsoundalarm" else { return }
            if ShareCardPendingIngestor.presentIfNeeded() {
                selection = .alarms
            }
        }
        .onChange(of: unlock.isPresented) { _, isPresented in
            showingUnlock = isPresented
        }
        .onChange(of: apply.pendingAddAlarmPlaylistID) { _, playlistID in
            if playlistID != nil { selection = .alarms }
        }
        .onChange(of: shareLanding.librarySoundFileName) { _, fileName in
            if fileName != nil { selectLibrary() }
        }
        .onChange(of: shareLanding.addAlarmSound) { _, sound in
            if sound != nil { selection = .alarms }
        }
        .onChange(of: controlRouter.pending) { _, kind in
            guard let kind else { return }
            controlRouter.pending = nil
            handleControlOpen(kind)
        }
        .onChange(of: colorScheme) { _, _ in
            // ライト／ダークを切り替えたら、共通の計測値を更新する（#291）。
            recordAnalyticsAppearance()
        }
        .onChange(of: selection) { _, newSelection in
            guard newSelection == .library else {
                programmaticLibraryOpen = false
                return
            }
            let via: LibraryOpenVia = programmaticLibraryOpen ? .auto : .tab
            programmaticLibraryOpen = false
            recordLibraryOpened(via: via)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                // 次に前面へ戻って開いたら、また1回送る（#339）
                libraryOpen.resetForBackground()
            case .active:
                if selection == .library {
                    recordLibraryOpened(via: .auto)
                }
            default:
                break
            }
        }
        .sheet(isPresented: $showingUnlock, onDismiss: {
            if unlock.isPresented {
                unlock.isPresented = false
            }
            unlock.handleDismiss()
        }) {
            let playlist = unlock.createdPlaylistID.flatMap {
                PlaylistStore.shared.playlist(id: $0)
            }
            PlaylistUnlockSheet(
                plan: unlock.suggestionPlan,
                createdPlaylist: playlist,
                onCreate: { unlock.create() },
                onApplyFinish: { action, selectedCount in
                    if action == .apply {
                        selection = .alarms
                    }
                    apply.finish(action, selectedCount: selectedCount)
                    unlock.isPresented = false
                },
                onLater: { unlock.later() }
            )
            // 選ぶ段階は、アラームが3本以下なら medium のまま（#338 レビュー）
            .presentationDetents(
                PlaylistApplyPresentation.size(
                    alarmCount: AlarmStore.shared.alarms.count,
                    isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                    isChoosingAlarms: playlist != nil
                ) == .large
                    ? [.large]
                    : [.medium]
            )
        }
        .sheet(item: $apply.request) { request in
            if let playlist = PlaylistStore.shared.playlist(id: request.playlistID) {
                PlaylistApplyView(
                    playlist: playlist,
                    onFinish: { action, selectedCount in
                        if action == .apply {
                            selection = .alarms
                        }
                        apply.finish(action, selectedCount: selectedCount)
                    }
                )
            }
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showingShareReceipt) {
            ShareReceiptPreviewView()
        }
        .fullScreenCover(isPresented: $showingShareCard) {
            ShareCardPreviewView(mediaPath: AppGroup.uiTestShareCardMediaPath)
        }
        #endif
    }

    /// コントロールから起動したときの入口（#272）。
    /// 一覧はアラームタブ、追加は ContentView が追加画面を出す。
    private func handleControlOpen(_ kind: ControlOpenKind) {
        selection = .alarms
        AnalyticsService.shared.capture(.controlOpened(kind: kind))
        controlOpenKind = kind
    }

    /// コードからライブラリへ切り替える（via=auto の印を立てる・#339）。
    private func selectLibrary() {
        guard selection != .library else { return }
        programmaticLibraryOpen = true
        selection = .library
    }

    /// ライブラリを開いた（前面にいる間に1回・#339）。
    private func recordLibraryOpened(via: LibraryOpenVia) {
        guard libraryOpen.markOpened() else { return }
        AnalyticsService.shared.capture(.libraryOpened(
            via: via,
            ownSoundsBucket: AnalyticsBuckets.ownSoundsBucket(
                count: SoundPickerLogic.mySounds(in: SoundStore.shared.sounds).count
            ),
            hasPlaylists: !PlaylistStore.shared.playlists.isEmpty
        ))
    }

    /// 端末の外観（ライト／ダーク）を PostHog の super property として記録する（#291）。
    private func recordAnalyticsAppearance() {
        AnalyticsService.shared.setSuperProperties(
            AnalyticsAppearance(colorScheme: colorScheme).superProperties
        )
    }

    private var uiTestColorScheme: ColorScheme? {
        #if DEBUG
        if CommandLine.arguments.contains("-uitest-force-dark") { return .dark }
        if CommandLine.arguments.contains("-uitest-force-light") { return .light }
        #endif
        return nil
    }
}
