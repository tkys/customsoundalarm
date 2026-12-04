import Foundation

/// アラームの保存後に、許可を確かめて何をするか（#383）。
///
/// - denied でまだ出していない → 設定アプリの案内シート
/// - denied で出したことがある → 何もしない（あとは一覧の1行に任せる）
/// - notDetermined → システムの許可ダイアログ
/// - authorized → 何もしない。出した記録を消す
enum PermissionPromptAfterSaveAction: Equatable, Sendable {
    /// 設定アプリの行の見本と「設定を開く」のシート（#239）。
    case settingsSheet
    /// システムの許可ダイアログ。
    case requestAuthorization
    /// 何もしない。
    case none
}

/// 判定の結果。記録を消すかも一緒に返す。
struct PermissionPromptAfterSaveDecision: Equatable, Sendable {
    let action: PermissionPromptAfterSaveAction
    /// 「出した」の記録を消すか。authorized になったら消す。
    let clearsRecord: Bool
}

enum PermissionPromptAfterSaveLogic {

    /// 保存後に何をするか決める。
    /// - Parameters:
    ///   - status: いまの AlarmKit の許可状態。
    ///   - hasPrompted: このアプリで一度出したか（`AppGroup.permissionPromptedAfterSave`）。
    static func decide(
        status: AlarmPermissionStatus,
        hasPrompted: Bool
    ) -> PermissionPromptAfterSaveDecision {
        switch status {
        case .authorized:
            return PermissionPromptAfterSaveDecision(action: .none, clearsRecord: true)
        case .denied:
            return PermissionPromptAfterSaveDecision(
                action: hasPrompted ? .none : .settingsSheet,
                clearsRecord: false
            )
        case .notDetermined:
            return PermissionPromptAfterSaveDecision(
                action: .requestAuthorization,
                clearsRecord: false
            )
        case .requestFailed, .unknown:
            return PermissionPromptAfterSaveDecision(action: .none, clearsRecord: false)
        }
    }

    /// 保存後に「あと◯時間で鳴ります」を出してよいか（#289）。
    /// 鳴らないのに「鳴ります」と出さないよう、許可済みのときだけ出す。
    static func showsUntilRing(status: AlarmPermissionStatus) -> Bool {
        status == .authorized
    }

    /// 許可ダイアログの結果を「出した」として記録するか。
    /// 許可されたら記録は不要（次に denied へ戻ったら、また1回出せる）。
    static func recordsAfterAuthorizationRequest(granted: Bool) -> Bool {
        !granted
    }
}
