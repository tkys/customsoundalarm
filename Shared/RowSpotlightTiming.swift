import SwiftUI

/// 行の光・開き方の時間と曲線（#282）。
/// 共有の拡張（#399）からも同じ数値を使うため Shared に置く。
///
/// アラームの新規作成・時刻の編集・共有後の着地（#246）・連続作成（#198）で使う。
/// 時間とカーブはここにまとめ、行には光らせる部品を付けるだけで使える。
enum RowSpotlightTiming {
    // MARK: 光り方（オーナー決定・2）

    /// 立ち上がり
    static let rise: TimeInterval = 0.35
    /// 光ったまま保つ
    static let hold: TimeInterval = 0.4
    /// 消え方
    static let fade: TimeInterval = 1.6

    /// 行の背景に重ねるアクセントの濃さ
    static let accentOpacity: Double = 0.11

    /// 行が入り終わってから点け始めるまでの間
    static let glowDelayAfterReveal: TimeInterval = 0.08

    static let riseAnimation: Animation = .timingCurve(0.05, 0.7, 0.1, 1, duration: rise)
    static let fadeAnimation: Animation = .timingCurve(0.4, 0, 0.2, 1, duration: fade)

    // MARK: スクロール（オーナー決定・D）

    /// 距離に関係なく足す基本の時間
    static let scrollBase: TimeInterval = 0.45
    /// 距離1ptあたりに足す時間の分母
    static let scrollDistanceFactor: CGFloat = 1400
    static let scrollMinimum: TimeInterval = 0.5
    static let scrollMaximum: TimeInterval = 1.0

    /// 共有後の着地（#246）で使うスクロール位置（アラームの追加は最小移動・#282）
    static let scrollAnchor = UnitPoint(x: 0.5, y: 0.45)
    /// 行を画面内に残すときの上下の余白（#282）
    static let minimumVisibleInset: CGFloat = 24

    /// 距離からスクロール時間を求める（0.5〜1.0秒）。
    static func scrollDuration(for distance: CGFloat) -> TimeInterval {
        let extra = TimeInterval(max(0, distance) / scrollDistanceFactor)
        return min(scrollMaximum, max(scrollMinimum, scrollBase + extra))
    }

    /// 動き出しはゆっくり、止まり際は長く減速するカーブ。
    static func scrollAnimation(duration: TimeInterval) -> Animation {
        .timingCurve(0.33, 0, 0.15, 1, duration: duration)
    }

    // MARK: 行の入り方

    static let revealHeight: TimeInterval = 0.35
    static let revealOpacity: TimeInterval = 0.3
    static let revealHeightAnimation: Animation =
        .timingCurve(0.05, 0.7, 0.1, 1, duration: revealHeight)
    static let revealOpacityAnimation: Animation = .easeOut(duration: revealOpacity)
}

