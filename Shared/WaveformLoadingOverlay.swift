import SwiftUI

/// 読み込み中の棒を、0.3秒たってから出し、終わったら本物の波形へクロスフェードする（#399）。
///
/// 0.3秒より早く終わったときは棒を出さない（ちらつき防止）。
/// 文字は出さず、VoiceOver には `accessibilityLabel` だけ残す。
struct WaveformLoadingOverlay<Content: View>: View {
    let isLoading: Bool
    var barHeights: [CGFloat]?
    var barCount: Int = 0
    var color: Color = .orange
    let accessibilityLabel: LocalizedStringKey
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsPlaceholder = false

    var body: some View {
        ZStack {
            content()
                .opacity(isLoading ? 0 : 1)
                .accessibilityHidden(isLoading)
                .animation(RowSpotlightTiming.revealOpacityAnimation, value: isLoading)

            if showsPlaceholder {
                WaveformPlaceholder(
                    barHeights: barHeights,
                    barCount: barCount,
                    color: color,
                    isAnimating: !reduceMotion
                )
                .transition(.opacity)
                .accessibilityElement()
                .accessibilityIdentifier("waveform.loading")
                .accessibilityLabel(Text(accessibilityLabel))
            }
        }
        .task(id: isLoading) {
            if isLoading {
                try? await Task.sleep(
                    for: .milliseconds(
                        Int(WaveformPlaceholderLogic.minimumVisibleDelay * 1000)
                    )
                )
                guard !Task.isCancelled else { return }
                // 出るときは動かさない。終わるときだけクロスフェードする。
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    showsPlaceholder = true
                }
            } else {
                withAnimation(RowSpotlightTiming.revealOpacityAnimation) {
                    showsPlaceholder = false
                }
            }
        }
    }
}
