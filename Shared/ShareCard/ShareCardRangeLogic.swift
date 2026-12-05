import Foundation

/// 共有カードの帯（#393）。
///
/// 動画全体の波形サンプル（0...1）から、30秒の窓を決める。
/// 窓の移動・リサイズは純粋関数にして、UI とテストで同じ計算を使う。
enum ShareCardRangeLogic {
    static let defaultWindow: Double = 30
    static let minimumWindow: Double = 5
    static let maximumWindow: Double = 30

    /// 鳴らせる終わり。末尾の締めの画面があればその手前まで。
    static func playableEnd(duration: Double, endCardStart: Double?) -> Double {
        let total = max(0, duration)
        guard let endCardStart, endCardStart > 0 else { return total }
        return min(total, max(0, endCardStart - 0.05))
    }

    /// 最初の窓。全体が30秒以下なら全体。長いときは、いちばん大きい30秒。
    static func initialWindow(
        samples: [Float],
        duration: Double,
        endCardStart: Double? = nil
    ) -> ClosedRange<Double> {
        let end = playableEnd(duration: duration, endCardStart: endCardStart)
        guard end > 0 else { return 0...0 }
        guard end > defaultWindow else { return 0...end }

        let window = min(maximumWindow, end)
        guard !samples.isEmpty else { return 0...window }

        let bars = samples.count
        let windowBars = max(1, Int(round(window / end * Double(bars))))
        guard windowBars < bars else { return 0...window }

        var bestStart = 0
        var bestEnergy = -Double.infinity
        var running = 0.0
        for index in 0..<bars {
            running += Double(samples[index])
            if index >= windowBars {
                running -= Double(samples[index - windowBars])
            }
            if index + 1 >= windowBars {
                let energy = running
                if energy > bestEnergy {
                    bestEnergy = energy
                    bestStart = index + 1 - windowBars
                }
            }
        }
        let start = min(
            max(0, Double(bestStart) / Double(bars) * end),
            max(0, end - window)
        )
        return start...(start + window)
    }

    /// 窓を動かす（端は動かさない）。
    static func moving(
        _ range: ClosedRange<Double>,
        by delta: Double,
        playableEnd: Double
    ) -> ClosedRange<Double> {
        let length = min(rangeLength(range), max(0, playableEnd))
        guard length > 0 else { return 0...0 }
        let start = min(max(0, range.lowerBound + delta), max(0, playableEnd - length))
        return start...(start + length)
    }

    /// 端を動かす。最短5秒・最長30秒に収める。
    static func resizing(
        _ range: ClosedRange<Double>,
        edge: Edge,
        to time: Double,
        playableEnd: Double
    ) -> ClosedRange<Double> {
        let end = max(0, playableEnd)
        guard end > 0 else { return 0...0 }
        let minLength = min(minimumWindow, end)
        let maxLength = min(maximumWindow, end)
        switch edge {
        case .start:
            let upper = range.upperBound
            let lower = min(max(0, time), upper - minLength)
            return max(lower, upper - maxLength)...upper
        case .end:
            let lower = range.lowerBound
            let upper = max(min(end, time), lower + minLength)
            return lower...min(upper, lower + maxLength)
        }
    }

    static func rangeLength(_ range: ClosedRange<Double>) -> Double {
        max(0, range.upperBound - range.lowerBound)
    }

    /// 窓の長さの区分（計測用）。
    static func lengthBucket(_ seconds: Double) -> String {
        switch seconds {
        case ..<10: return "5_10s"
        case ..<20: return "10_20s"
        default: return "20_30s"
        }
    }

    enum Edge: Sendable {
        case start
        case end
    }
}
