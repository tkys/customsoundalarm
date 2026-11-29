import SwiftUI

/// プレイリストの行ラベル（ライブラリ・音の選択で共通・#160 PR-2）。
struct PlaylistRowLabel: View {
    let playlist: Playlist
    var isSelected: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Brand.orange)
            }
        }
        .contentShape(Rectangle())
    }

    private var summary: String {
        String(
            format: String(localized: "playlist_summary_fmt"),
            playlist.trackCount,
            localizedPlayOrderTitle(playlist.playOrder)
        )
    }
}

/// プレイリストの名前・曲数・合計時間の行（#338）。
/// 解放カードと、作ったあとのアラームを選ぶ画面で同じ見た目にする。
struct PlaylistSummaryRow: View {
    let summary: PlaylistSummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // 最大の文字では、名前と曲数・合計時間を縦に積んで切らない
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Image(systemName: "music.note.list")
                            .foregroundStyle(Color.actionText)
                            .accessibilityHidden(true)
                        Text(summary.name)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(summary.detailText)
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(spacing: 12) {
                    Image(systemName: "music.note.list")
                        .foregroundStyle(Color.actionText)
                        .accessibilityHidden(true)
                    Text(summary.name)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Text(summary.detailText)
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// プレイリスト見出し。
struct PlaylistSectionHeader: View {
    var body: some View {
        Text("playlist_title")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Brand.heading)
    }
}

/// 再生順の表示名。
func localizedPlayOrderTitle(_ order: PlaylistPlayOrder) -> String {
    switch order {
    case .inOrder: String(localized: "play_order_in_order")
    case .shuffle: String(localized: "play_order_shuffle")
    case .oneRandom: String(localized: "play_order_one_random")
    }
}


// MARK: - Suggestion (#207)

/// プレイリストが無いときの「作る1行」。
struct PlaylistSuggestionRow: View {
    let importedCount: Int
    let subtitle: LocalizedStringKey
    let onCreate: () -> Void

    @State private var reported = false

    var body: some View {
        Button(action: onCreate) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "music.note.list")
                    .foregroundStyle(Color.actionText)
                    .padding(4)
                    .background(
                        Circle()
                            .fill(Color.actionText.opacity(0.12))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(String(
                        format: String(localized: "playlist_suggestion_title"),
                        min(importedCount, PlaylistSuggestionLogic.maxTracks)
                    ))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("playlist.suggestion")
        .onAppear {
            guard !reported else { return }
            reported = true
            AnalyticsService.shared.capture(.playlistSuggestionShown)
        }
    }
}

// MARK: - Empty state (#183)

/// プレイリストが空のときの共通表示。
/// ライブラリとアラームの「音」選択の両方で使い、使い道と作成導線を伝える。
struct PlaylistEmptyStateView: View {
    let source: PlaylistSource
    let hasOwnSounds: Bool
    let createButtonIdentifier: String
    let onCreate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("playlist_empty_explanation")
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("playlist.empty.explanation")

            if !hasOwnSounds {
                Text("playlist_empty_import_hint")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("playlist.empty.importHint")
            }

            Button {
                onCreate()
            } label: {
                Label("playlist_new", systemImage: "plus")
                    .foregroundStyle(Color.actionText)
            }
            // List の行全体ではなく、ボタンの部分だけが反応するようにする
            // （説明文のタップで作成画面が開かないように）。
            .buttonStyle(.borderless)
            .accessibilityIdentifier(createButtonIdentifier)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .onAppear {
            PlaylistEmptyViewTracker.shared.recordViewed(
                source: source,
                hasOwnSounds: hasOwnSounds
            )
        }
    }
}
