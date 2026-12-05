import SwiftUI

/// 共有カードの帯1本（#393）。
/// 全体の波形の上に30秒の窓を置き、動かす・端を縮めることができる。
struct ShareCardWaveformStrip: View {
    @Bindable var session: ShareCardSession
    var glow: Bool

    @State private var draggingEdge: ShareCardRangeLogic.Edge?
    @State private var baseRange: ClosedRange<Double>?
    @State private var baseHandleTime: Double?

    private let stripHeight: CGFloat = 74
    private let handleWidth: CGFloat = 20

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let playableEnd = ShareCardRangeLogic.playableEnd(
                duration: session.media?.duration ?? 0,
                endCardStart: session.media?.endCardStart
            )
            let leading = x(for: session.range.lowerBound, width: width, playableEnd: playableEnd)
            let trailing = x(for: session.range.upperBound, width: width, playableEnd: playableEnd)
            let selectedWidth = max(0, trailing - leading)

            ZStack(alignment: .leading) {
                waveform(width: width)
                    .frame(width: width, height: stripHeight)

                // 選択範囲の外を暗くする
                HStack(spacing: 0) {
                    Color.black.opacity(0.52).frame(width: max(0, leading))
                    Color.clear.frame(width: selectedWidth)
                    Color.black.opacity(0.52).frame(width: max(0, width - trailing))
                }
                .frame(height: stripHeight)
                .allowsHitTesting(false)

                // 選んだ窓
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(ShareCardStyle.accent.opacity(0.08))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(ShareCardStyle.accent.opacity(0.8), lineWidth: 1.5)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(ShareCardStyle.spotlight)
                            .opacity(glow ? 1 : 0)
                    }
                    .frame(width: selectedWidth, height: stripHeight)
                    .offset(x: leading)
                    .contentShape(Rectangle())
                    .gesture(windowGesture(width: width, playableEnd: playableEnd))

                handle(at: leading, edge: .start, width: width, playableEnd: playableEnd)
                handle(at: trailing, edge: .end, width: width, playableEnd: playableEnd)
            }
            .frame(width: width, height: stripHeight)
            .accessibilityElement()
            .accessibilityLabel(Text("share_card_range"))
            .accessibilityValue(Text(session.rangeText))
            .accessibilityAdjustableAction { direction in
                let delta: Double = direction == .increment ? 1 : -1
                session.setRange(ShareCardRangeLogic.moving(
                    session.range,
                    by: delta,
                    playableEnd: playableEnd
                ))
            }
        }
        .frame(height: stripHeight)
        .accessibilityIdentifier("shareCard.strip")
    }

    @ViewBuilder
    private func waveform(width: CGFloat) -> some View {
        if let samples = session.media?.samples, !samples.isEmpty {
            Canvas { context, size in
                let count = max(1, Int((size.width + 2) / 4))
                let heights = resample(samples, count: count)
                let barWidth: CGFloat = 2
                let pitch: CGFloat = 4
                for (index, level) in heights.enumerated() {
                    let barHeight = max(2, CGFloat(max(0, min(1, level))) * size.height * 0.92)
                    let rect = CGRect(
                        x: CGFloat(index) * pitch,
                        y: (size.height - barHeight) / 2,
                        width: barWidth,
                        height: barHeight
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: 1),
                        with: .color(ShareCardStyle.accent)
                    )
                }
            }
        } else {
            WaveformPlaceholder(color: ShareCardStyle.accent)
                .padding(.horizontal, 4)
        }
    }

    private func handle(
        at x: CGFloat,
        edge: ShareCardRangeLogic.Edge,
        width: CGFloat,
        playableEnd: Double
    ) -> some View {
        Capsule()
            .fill(.white)
            .frame(width: 4, height: 30)
            .overlay {
                Capsule().strokeBorder(.black.opacity(0.08), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            .frame(width: handleWidth, height: stripHeight)
            .contentShape(Rectangle())
            .offset(x: x - handleWidth / 2)
            .gesture(handleGesture(edge: edge, width: width, playableEnd: playableEnd))
    }

    private func windowGesture(
        width: CGFloat,
        playableEnd: Double
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if baseRange == nil { baseRange = session.range }
                guard let baseRange else { return }
                let delta = Double(value.translation.width / width) * playableEnd
                session.setRange(ShareCardRangeLogic.moving(
                    baseRange,
                    by: delta,
                    playableEnd: playableEnd
                ))
            }
            .onEnded { _ in
                baseRange = nil
            }
    }

    private func handleGesture(
        edge: ShareCardRangeLogic.Edge,
        width: CGFloat,
        playableEnd: Double
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if draggingEdge == nil {
                    draggingEdge = edge
                    baseRange = session.range
                    baseHandleTime = edge == .start
                        ? session.range.lowerBound
                        : session.range.upperBound
                }
                guard let baseRange, let baseHandleTime else { return }
                let delta = Double(value.translation.width / width) * playableEnd
                session.setRange(ShareCardRangeLogic.resizing(
                    baseRange,
                    edge: edge,
                    to: baseHandleTime + delta,
                    playableEnd: playableEnd
                ))
            }
            .onEnded { _ in
                draggingEdge = nil
                baseRange = nil
                baseHandleTime = nil
            }
    }

    private func x(for seconds: Double, width: CGFloat, playableEnd: Double) -> CGFloat {
        guard playableEnd > 0 else { return 0 }
        return CGFloat(min(max(0, seconds / playableEnd), 1)) * width
    }

    private func resample(_ samples: [Float], count: Int) -> [Float] {
        guard count > 0, !samples.isEmpty else { return [] }
        guard samples.count != count else { return samples }
        return (0..<count).map { index in
            let lower = index * samples.count / count
            let upper = max(lower + 1, (index + 1) * samples.count / count)
            return samples[lower..<min(upper, samples.count)].max() ?? 0
        }
    }
}
