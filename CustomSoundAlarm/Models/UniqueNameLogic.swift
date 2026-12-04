import Foundation

/// 同じ名前が並ぶときに、空いている番号を付ける（#372）。
///
/// ファイルアプリと同じく、前後の空白を除いて大文字小文字を区別せずに比べる。
/// 止めたり確認を出したりはせず、すでに重なっている既存のデータは直さない。
enum UniqueNameLogic {

    /// 比較用のキー。前後の空白を落とし、大文字小文字をそろえる。
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// 同じ名前が既にあるとき、空いている最小の番号を付ける。
    /// 例: 「朝」がある → 「朝 2」、さらに「朝 2」がある → 「朝 3」。
    static func availableName(base: String, existingNames: [String]) -> String {
        let base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = Set(existingNames.map(key))
        guard existing.contains(key(base)) else { return base }
        var number = 2
        while existing.contains(key("\(base) \(number)")) {
            number += 1
        }
        return "\(base) \(number)"
    }
}
