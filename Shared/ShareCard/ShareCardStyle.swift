import SwiftUI
import UIKit

/// 共有カードの色（#393）。
/// 拡張にはアセットカタログを増やさず、アプリと同じ値の動的色を持つ。
enum ShareCardStyle {
    static let accent = dynamic(
        light: (1.000, 0.518, 0.231),
        dark: (1.000, 0.584, 0.337)
    )
    static let actionText = dynamic(
        light: (0.761, 0.278, 0.000),
        dark: (1.000, 0.584, 0.337)
    )
    /// 白文字を載せるボタンの地（ライト・ダークとも白が読める濃さ）。
    static let actionFill = dynamic(
        light: (0.702, 0.278, 0.000),
        dark: (0.702, 0.278, 0.000)
    )
    static let cardBackground = dynamic(
        light: (1.000, 0.980, 0.961),
        dark: (0.180, 0.129, 0.239)
    )
    static let screenBackground = dynamic(
        light: (0.980, 0.961, 0.941),
        dark: (0.122, 0.078, 0.180)
    )
    static let spotlight = accent.opacity(RowSpotlightTiming.accentOpacity)
    static let dim = Color.black.opacity(0.28)

    private static func dynamic(
        light: (Double, Double, Double),
        dark: (Double, Double, Double)
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: value.0,
                green: value.1,
                blue: value.2,
                alpha: 1
            )
        })
    }
}
