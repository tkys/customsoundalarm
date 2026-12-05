import Foundation

/// アナリティクス用の区分（バケット）変換。純粋関数・単体テスト対象。
/// 生の秒数を送らず区分で送ることで、ダッシュボードで「一瞬見て閉じた」か
/// 「朝まで置いた」かを判別できる粒度に保つ（秒単位の精度は不要）。
enum AnalyticsBuckets {

    /// ベッドサイドモードの滞在時間（秒）→ 滞在区分。
    ///
    /// | 区分 | 範囲 |
    /// |---|---|
    /// | `under_1min` | 0秒以上 1分未満 |
    /// | `1_5min` | 1分以上 5分未満 |
    /// | `5_30min` | 5分以上 30分未満 |
    /// | `30min_2h` | 30分以上 2時間未満 |
    /// | `over_2h` | 2時間以上 |
    static func durationBucket(seconds: TimeInterval) -> String {
        switch seconds {
        case ..<60: return "under_1min"
        case ..<300: return "1_5min"
        case ..<1800: return "5_30min"
        case ..<7200: return "30min_2h"
        default: return "over_2h"
        }
    }

    /// 音源の長さ（秒）→ 秒数区分。
    /// Pro の制限値候補として現実的な「1分」「5分」の境界を含める。
    ///
    /// | 区分 | 範囲 |
    /// |---|---|
    /// | `under_1min` | 0秒以上 1分未満 |
    /// | `1_5min` | 1分以上 5分未満 |
    /// | `5_15min` | 5分以上 15分未満 |
    /// | `over_15min` | 15分以上 |
    static func secondsBucket(seconds: TimeInterval) -> String {
        switch seconds {
        case ..<60: return "under_1min"
        case ..<300: return "1_5min"
        case ..<900: return "5_15min"
        default: return "over_15min"
        }
    }

    /// プレイリストの合計時間（秒）→ 区分（#151）。
    static func playlistSecondsBucket(seconds: TimeInterval) -> String {
        switch seconds {
        case ..<60: return "under_1min"
        case ..<300: return "1_5min"
        case ..<600: return "5_10min"
        default: return "10min"
        }
    }

    /// 取り込みの処理時間（ミリ秒）→ 区分（#399）。
    ///
    /// | 区分 | 範囲 |
    /// |---|---|
    /// | `under_300ms` | 0ms以上 300ms未満 |
    /// | `300_1000ms` | 300ms以上 1秒未満 |
    /// | `1_3s` | 1秒以上 3秒未満 |
    /// | `3_10s` | 3秒以上 10秒未満 |
    /// | `over_10s` | 10秒以上 |
    static func processingMillisecondsBucket(milliseconds: Int) -> String {
        switch milliseconds {
        case ..<300: return "under_300ms"
        case ..<1000: return "300_1000ms"
        case ..<3000: return "1_3s"
        case ..<10000: return "3_10s"
        default: return "over_10s"
        }
    }

    /// 取り込んだ自分の音の数 → 区分（#339）。
    ///
    /// | 区分 | 範囲 |
    /// |---|---|
    /// | `0` | 0（負数も 0 扱い） |
    /// | `1` | 1 |
    /// | `2-4` | 2〜4 |
    /// | `5+` | 5以上 |
    static func ownSoundsBucket(count: Int) -> String {
        switch count {
        case ..<1: return "0"
        case 1: return "1"
        case 2...4: return "2-4"
        default: return "5+"
        }
    }

    /// BPM → 区分（#202）。出せなかったときは none。
    static func bpmBucket(bpm: Int?) -> String {
        guard let bpm else { return "none" }
        switch bpm {
        case ..<80: return "<80"
        case ..<100: return "80-100"
        case ..<120: return "100-120"
        case ..<140: return "120-140"
        default: return "140+"
        }
    }
}