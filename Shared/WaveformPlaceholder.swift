import SwiftUI

/// 取り込み中の波形プレースホルダ（#399）。
///
/// 本物の波形と同じ形・同じ色の棒を薄く出し、左から右へ明るさの山を流す。
/// 画像・動画・Lottie は使わず、図形だけで描く（共有の拡張でも使う）。
struct WaveformPlaceholder: View {
    /// 棒の高さ（0...1）。nil なら決まった形を使う。
    var barHeights: [CGFloat]?
    /// 棒の本数。0 なら幅に合わせて本物の波形と同じ間隔（2pt 幅・4pt ピッチ）で並べる。
    /// `barHeights` があるときはその本数を優先する。
    var barCount: Int = 0
    var color: Color = .orange
    /// 動かすか。Reduce Motion のときは呼び出し側で false にする。
    var isAnimating: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(
            minimumInterval: 1.0 / 30.0,
            paused: !isAnimating || reduceMotion
        )) { timeline in
            Canvas { context, size in
                let heights = heights(for: size.width)
                guard !heights.isEmpty, size.width > 0, size.height > 0 else { return }

                let barWidth: CGFloat = 2
                let pitch: CGFloat = 4
                let count = heights.count
                let phase = isAnimating && !reduceMotion
                    ? WaveformPlaceholderLogic.phase(at: timeline.date)
                    : 0
                let radius = barWidth / 2

                for (index, normalized) in heights.enumerated() {
                    let x = CGFloat(index) * pitch
                    let barHeight = max(2, normalized * size.height)
                    let rect = CGRect(
                        x: x,
                        y: (size.height - barHeight) / 2,
                        width: barWidth,
                        height: barHeight
                    )
                    let path = Path(roundedRect: rect, cornerRadius: radius)
                    let opacity = WaveformPlaceholderLogic.opacity(
                        normalizedX: count > 1
                            ? Double(index) / Double(count - 1)
                            : 0,
                        phase: phase,
                        reduceMotion: reduceMotion || !isAnimating
                    )
                    context.fill(path, with: .color(color.opacity(opacity)))
                }
            }
        }
    }

    private func heights(for width: CGFloat) -> [CGFloat] {
        if let barHeights, !barHeights.isEmpty {
            return barHeights.map { min(max($0, 0), 1) }
        }
        let fitCount = max(1, Int((width + 2) / 4))
        return WaveformPlaceholderLogic.defaultHeights(
            count: barCount > 0 ? barCount : fitCount
        )
    }
}

/// プレースホルダの時間・濃さ・固定の形（純粋関数・#399）。
enum WaveformPlaceholderLogic {
    /// これより早く終わったら棒を出さない（ちらつき防止）。
    static let minimumVisibleDelay: TimeInterval = 0.3
    /// 明るさの山が一周する時間。
    static let cycle: TimeInterval = 1.6
    /// Reduce Motion のときの濃さ。
    static let staticOpacity: Double = 0.35

    /// 読み込みが0.3秒以上続いたか。
    static func shouldShowPlaceholder(elapsed: TimeInterval) -> Bool {
        elapsed >= minimumVisibleDelay
    }

    /// 時間から、山の位置（0...1）を返す。
    static func phase(at date: Date) -> Double {
        let seconds = date.timeIntervalSinceReferenceDate
        let remainder = seconds.truncatingRemainder(dividingBy: cycle)
        return (remainder < 0 ? remainder + cycle : remainder) / cycle
    }

    /// 棒の濃さ（0.25...0.5）。左から右へ山が流れる。
    /// Reduce Motion のときは動かさず、薄い1つの濃さにする。
    static func opacity(
        normalizedX: Double,
        phase: Double,
        reduceMotion: Bool = false
    ) -> Double {
        guard !reduceMotion else { return staticOpacity }
        let shifted = (normalizedX - phase + 1).truncatingRemainder(dividingBy: 1)
        let wave = max(0, cos(shifted * 2 * .pi))
        return 0.25 + 0.25 * pow(wave, 3)
    }

    /// 本物の波形が無いときの、決まった形。
    static func defaultHeights(count: Int) -> [CGFloat] {
        guard count > 0 else { return [] }
        return (0..<count).map { index in
            let x = count > 1 ? Double(index) / Double(count - 1) : 0
            let a = abs(sin(x * .pi * 3.4 + 0.8))
            let b = abs(sin(x * .pi * 8.1 + 1.7)) * 0.25
            return CGFloat(min(1, 0.18 + 0.62 * a + b))
        }
    }
}
