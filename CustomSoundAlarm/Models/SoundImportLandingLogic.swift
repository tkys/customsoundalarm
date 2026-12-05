import Foundation

/// 取り込みを保存したあとの行き先（#392）。
enum SoundImportLandingAction: Equatable, Sendable {
    /// その音を選んだアラームの追加画面を開く
    case addAlarm
    /// ライブラリに戻り、取り込んだ行を光らせる
    case library
    /// 追加・編集画面の中から取り込んだので、その画面に戻る
    case editor
    /// 続けて共有された次の1件を開く
    case nextShare
}

struct SoundImportLandingDecision: Equatable, Sendable {
    let action: SoundImportLandingAction
    /// 計測に載せる着地先（sound_import_landed）。
    let destination: ShareImportDestination
}

enum SoundImportLandingLogic {

    /// 取り込みの保存後にどこへ行くか。
    ///
    /// - 追加・編集画面の中から取り込んだ → その画面へ戻る（今の動作）
    /// - 次の共有がある → 次の切り取りへ（最後の1件のあとだけ追加画面）
    /// - それ以外 → アラームがあるかどうかに関係なく、追加画面を開く
    static func decide(
        alarmCount: Int,
        isInsideEditor: Bool,
        hasQueuedShare: Bool
    ) -> SoundImportLandingDecision {
        _ = alarmCount // 以前は 0 件のときだけ追加画面にしていた（#246）。今は件数で分けない。
        if isInsideEditor {
            return SoundImportLandingDecision(action: .editor, destination: .addAlarm)
        }
        if hasQueuedShare {
            return SoundImportLandingDecision(action: .nextShare, destination: .addAlarm)
        }
        return SoundImportLandingDecision(action: .addAlarm, destination: .addAlarm)
    }
}
