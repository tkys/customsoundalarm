import Foundation

/// 名前の入力欄の判定（#386）。
///
/// 空白や改行だけの名前で保存できないように、前後を落としてから見る。
/// プレイリスト・アラームの名前は今までどおり個別に整えているが、
/// 動画・音の切り取りとライブラリの名前変更も同じ扱いにそろえる。
enum NameInputLogic {

    /// 前後の空白・改行を落とした名前。
    static func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 名前として使えるか。空白・改行だけは使えない。
    static func canUse(_ name: String) -> Bool {
        !trimmed(name).isEmpty
    }
}
