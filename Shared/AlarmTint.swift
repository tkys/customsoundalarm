import SwiftUI

/// 鳴っている間のバーの色（#358）。
///
/// バーはアプリの外（iOS）が描くため、`Color("AccentColor")` のような名前ではなく
/// 値で渡す。地はいつも黒なので、アプリとアイコンのオレンジのダークモード用の
/// 明るい方（#FF9556）を使う。
///
/// 置き場所は `Shared/`。アプリ・ウィジェット・共有拡張のどこからでも読める。
enum AlarmTint {
    static let color = Color(red: 1.0, green: 0.584, blue: 0.337)
}
