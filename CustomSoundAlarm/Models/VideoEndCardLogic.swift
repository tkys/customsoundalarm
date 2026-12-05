import Foundation

/// 動画の1コマの明るさ（0...1）と分散。
struct VideoFrameLuminance: Equatable, Sendable {
    let time: Double
    let mean: Double
    let variance: Double
}

/// 動画の末尾にある「締めの画面」を判定する（#392・純粋関数）。
///
/// TikTok などで保存した動画の末尾には、ロゴだけの暗い画面が数秒付くことがある。
/// ファイル名ではなく、最後の約4秒のコマが「暗い・ほぼ一色」で続くかで決める。
enum VideoEndCardLogic {

    /// 末尾を見る長さ（秒）
    static let maxDuration: Double = 4.0
    /// これより暗ければ「暗い」（平均輝度 0...1）
    static let darkMean: Double = 0.14
    /// これより分散が小さければ「ほぼ一色」
    static let solidVariance: Double = 0.006
    /// 締めの画面とみなす最小のコマ数
    static let minimumFrames = 2

    static func isEndCard(_ frame: VideoFrameLuminance) -> Bool {
        frame.mean < darkMean && frame.variance < solidVariance
    }

    /// 末尾の締めの画面の開始秒。なければ nil。
    /// - Parameters:
    ///   - frames: 動画全体のコマ（少なくとも末尾の数秒を含む）
    ///   - duration: 動画の長さ（秒）
    static func endCardStart(
        frames: [VideoFrameLuminance],
        duration: Double
    ) -> Double? {
        guard duration > 0, !frames.isEmpty else { return nil }
        // 動画全体が暗い場合は、締めの画面ではなく暗い動画として扱う
        guard !frames.allSatisfy(isEndCard) else { return nil }

        let tail = frames
            .filter { $0.time >= duration - maxDuration }
            .sorted { $0.time < $1.time }
        guard tail.count >= minimumFrames else { return nil }

        var firstIndex = tail.count
        for index in stride(from: tail.count - 1, through: 0, by: -1) {
            if isEndCard(tail[index]) {
                firstIndex = index
            } else {
                break
            }
        }
        guard firstIndex < tail.count else { return nil }
        guard tail.count - firstIndex >= minimumFrames else { return nil }
        return tail[firstIndex].time
    }
}
