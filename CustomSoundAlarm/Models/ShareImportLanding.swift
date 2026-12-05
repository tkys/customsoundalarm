import Foundation

enum ShareImportDestination: String, Sendable, CaseIterable {
    case addAlarm = "add_alarm"
    case library
}

/// 共有から保存したあとの着地先を、タブをまたいで伝える（#246）。
@Observable
@MainActor
final class ShareImportLanding {
    static let shared = ShareImportLanding()

    /// ライブラリでスクロール＆ハイライトする音のファイル名。
    var librarySoundFileName: String?
    /// アラームが無いときに開く追加画面へ渡す音。
    var addAlarmSound: AlarmSound?
    /// 共有カードの許可待ちから開く追加画面の初期値（#393）。
    var shareCardDraft: ShareCardAlarmDraft?
    /// 共有カードを開いた時刻。許可待ちの着地計測に使う（#393）。
    var shareCardStartedAt: Date?

    private init() {}
}
