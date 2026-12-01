import SwiftUI

/// プレイリストの解放シート（#216 / #338）。
///
/// 1段目は、作ると実際に入る音の先頭3つとプレイリストの行。
/// 「作る」を押すと、同じシートのままアラームを選ぶ段階へ移る。
struct PlaylistUnlockSheet: View {
    /// カードに並べる音と、作るときの中身（#338）。
    let plan: PlaylistSuggestionPlan?
    /// 「作る」で作ったプレイリスト。nil ならカード、あれば選ぶ段階。
    let createdPlaylist: Playlist?
    let onCreate: () -> Void
    let onApplyFinish: (PlaylistApplyAction, Int) -> Void
    let onLater: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var artScale: CGFloat = 0.6
    @State private var artOpacity: Double = 0
    @State private var feedbackTrigger = 0
    @State private var didAnimate = false

    private var isAccessibilitySize: Bool {
        dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        if let createdPlaylist {
            PlaylistApplyContent(
                playlistID: createdPlaylist.id,
                summary: PlaylistSummary(
                    playlist: createdPlaylist,
                    sounds: SoundStore.shared.sounds
                ),
                onFinish: onApplyFinish
            )
        } else {
            card
        }
    }

    private var card: some View {
        VStack(spacing: isAccessibilitySize ? 12 : 20) {
            if isAccessibilitySize {
                // 最大の文字では、上を切らずにスクロールできるようにする
                ScrollView {
                    cardHeader
                        .padding(.vertical, 4)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            } else {
                Spacer(minLength: 8)
                cardHeader
            }

            cardActions

            if !isAccessibilitySize {
                Spacer(minLength: 8)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .sensoryFeedback(.success, trigger: feedbackTrigger)
        .onAppear {
            guard !didAnimate else { return }
            didAnimate = true
            feedbackTrigger += 1
            if reduceMotion {
                // 視差効果を減らす: 拡大せずフェードだけ
                withAnimation(.easeOut(duration: 0.25)) {
                    artOpacity = 1
                }
            } else {
                // 今の出方（拡大＋フェード）を、音の並びとプレイリストの行にかける。
                // 行ごとに寄っていく動きは入れない（#338）。
                withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                    artScale = 1.0
                    artOpacity = 1
                }
            }
        }
    }

    private var cardHeader: some View {
        VStack(spacing: isAccessibilitySize ? 16 : 20) {
            Text("playlist_unlock_title")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("playlistUnlock.title")

            preview
        }
    }

    private var cardActions: some View {
        VStack(spacing: isAccessibilitySize ? 16 : 20) {
            Button(action: onCreate) {
                Text("playlist_unlock_create")
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Color.actionFillEnd)
            .accessibilityIdentifier("playlistUnlock.create")

            Button("playlist_unlock_later", action: onLater)
                .buttonStyle(.plain)
                .accessibilityIdentifier("playlistUnlock.later")
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let plan {
            VStack(alignment: .leading, spacing: isAccessibilitySize ? 10 : 8) {
                ForEach(plan.previewSounds) { sound in
                    HStack(spacing: 10) {
                        SoundThumbnail(
                            sound: sound,
                            size: isAccessibilitySize ? 24 : 28
                        )
                        Text(sound.name)
                            .font(.subheadline)
                            .lineLimit(isAccessibilitySize ? 2 : 1)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .accessibilityIdentifier("playlistUnlock.sound")
                }

                // 「この音がこのプレイリストになる」を形で見せる（#338 レビュー）
                Image(systemName: "arrow.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 2)
                    .accessibilityHidden(true)

                PlaylistSummaryRow(summary: plan.summary)
                    .accessibilityIdentifier("playlistUnlock.playlist")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .scaleEffect(reduceMotion ? 1 : artScale)
            .opacity(artOpacity)
        }
    }
}
