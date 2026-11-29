import SwiftUI
import Accessibility

/// 行の下に出す提案のボタン（#198）。
enum StackNoticeAction: Equatable {
    /// 「5分おきにあと2本」
    case offer(intervalMinutes: Int, count: Int)
    /// 「取り消す」
    case undo
}

/// 光っている行の2行目に、次に鳴るまでの1文を数秒だけ出す（#289）。
/// 連続アラームの提案があるときは、ボタン用の action も持つ（#198）。
///
/// 行の高さを変えないよう、`metadataLine` の上に重ねてクロスフェードする。
/// 状態は「どの行に・何の文を・見えているか」だけを持つ。
@MainActor
@Observable
final class UntilRingNoticeController {
    /// 出している行。別の行に移ったら前の行は戻す。
    private(set) var alarmID: UUID?
    /// 出す1文。
    private(set) var text: String?
    /// 文が見えているか。
    private(set) var isVisible = false
    /// 提案のボタン。nil なら通常の1文だけ。
    private(set) var stackAction: StackNoticeAction?

    private var task: Task<Void, Never>?

    enum Timing {
        /// 通常の1文（約3秒）
        static let visible: TimeInterval = 3.0
        /// 連続アラームの提案（約6秒）
        static let stackOfferVisible: TimeInterval = 6.0
        /// 消えるとき
        static let exit: TimeInterval = 0.45
        /// Reduce Motion のフェード
        static let fade: TimeInterval = 0.2
    }

    /// 指定した行に1文を出す。同じ行で続けて呼ばれたら文だけ入れ替える。
    func show(
        _ text: String,
        for alarmID: UUID,
        stackAction: StackNoticeAction? = nil
    ) {
        task?.cancel()
        self.alarmID = alarmID
        self.text = text
        self.stackAction = stackAction
        isVisible = true

        // 画面の文と同じ1文を読み上げる（行の accessibilityLabel は変えない）
        AccessibilityNotification.Announcement(text).post()
        scheduleHide(
            visible: AppGroup.isUITestHoldUntilRing
                ? 10
                : (stackAction == nil ? Timing.visible : Timing.stackOfferVisible)
        )
    }

    /// 取り消しなどで、すぐに消す。
    func hide() {
        task?.cancel()
        isVisible = false
        alarmID = nil
        text = nil
        stackAction = nil
    }

    private func scheduleHide(visible: TimeInterval) {
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(visible - Timing.exit))
            guard !Task.isCancelled else { return }
            self?.isVisible = false
            try? await Task.sleep(for: .seconds(Timing.exit))
            guard !Task.isCancelled else { return }
            self?.alarmID = nil
            self?.text = nil
            self?.stackAction = nil
        }
    }
}
