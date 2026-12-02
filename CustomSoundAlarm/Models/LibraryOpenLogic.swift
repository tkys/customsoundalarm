import Foundation

/// ライブラリを前面にいる間に1回だけ記録するための状態（#339）。
///
/// - 前面にいる間は、最初にライブラリを開いたときだけ送る
/// - アプリが裏に回ったらリセットし、次に前面で開いたらまた1回送る
struct LibraryOpenLogic: Equatable, Sendable {
    /// この前面で送ったか
    private(set) var hasSentInForeground = false

    /// アプリが裏に回ったとき（次の前面でまた1回送れるようにする）
    mutating func resetForBackground() {
        hasSentInForeground = false
    }

    /// ライブラリを開いたときに呼ぶ。送るなら true。
    mutating func markOpened() -> Bool {
        guard !hasSentInForeground else { return false }
        hasSentInForeground = true
        return true
    }
}
