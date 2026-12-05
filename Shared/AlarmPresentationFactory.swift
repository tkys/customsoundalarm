import AlarmKit
import SwiftUI

/// 鳴っている間のバー（アラート）の見た目（#358）。
///
/// バーは iOS が描く。こちらが渡せるのは色・名前・スヌーズの記号だけなので、
/// 組み立てを1か所にまとめて、通常のアラームと「試しに鳴らす」で同じ色を使う。
enum AlarmPresentationFactory {
    /// スヌーズの記号（#358）。時計ではなく「もう少し寝る」が伝わる一般的な記号。
    static let snoozeSymbol = "zzz"

    /// 通常のアラームのアラート。スヌーズの有無と iOS の版で分岐する。
    static func alert(label: String, hasSnooze: Bool) -> AlarmPresentation.Alert {
        let title = LocalizedStringResource(stringLiteral: label)
        if hasSnooze {
            if #available(iOS 26.1, *) {
                return AlarmPresentation.Alert(
                    title: title,
                    secondaryButton: snoozeButton(),
                    secondaryButtonBehavior: .countdown
                )
            } else {
                return AlarmPresentation.Alert(
                    title: title,
                    stopButton: stopButton(),
                    secondaryButton: snoozeButton(),
                    secondaryButtonBehavior: .countdown
                )
            }
        }
        if #available(iOS 26.1, *) {
            return AlarmPresentation.Alert(title: title)
        } else {
            return AlarmPresentation.Alert(title: title, stopButton: stopButton())
        }
    }

    /// 通常のアラームの attributes（色は `AlarmTint`）。
    static func attributes(
        label: String,
        hasSnooze: Bool,
        metadata: CustomAlarmMetadata
    ) -> AlarmAttributes<CustomAlarmMetadata> {
        let countdown = hasSnooze
            ? AlarmPresentation.Countdown(
                title: LocalizedStringResource(stringLiteral: label),
                pauseButton: nil
            )
            : nil
        return AlarmAttributes(
            presentation: AlarmPresentation(
                alert: alert(label: label, hasSnooze: hasSnooze),
                countdown: countdown,
                paused: nil
            ),
            metadata: metadata,
            tintColor: AlarmTint.color
        )
    }

    /// 「試しに鳴らす」の attributes（スヌーズなし・停止のみ）。
    static func testRingAttributes(
        metadata: CustomAlarmMetadata
    ) -> AlarmAttributes<CustomAlarmMetadata> {
        let title = LocalizedStringResource("test_ring_alarm_title")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(title: title, stopButton: stopButton())
        }
        return AlarmAttributes(
            presentation: AlarmPresentation(alert: alert, countdown: nil, paused: nil),
            metadata: metadata,
            tintColor: AlarmTint.color
        )
    }

    private static func snoozeButton() -> AlarmButton {
        AlarmButton(
            text: "snooze",
            // シミュレーターでは textColor がそのまま使われる。地は tintColor なので、
            // 同じ色にすると文字が読めない。実機の塗り替えも当てにせず白にする（#358）。
            textColor: .white,
            systemImageName: snoozeSymbol
        )
    }

    /// 停止ボタンは意味のある赤のまま（#358）。
    private static func stopButton() -> AlarmButton {
        AlarmButton(text: "stop_alarm", textColor: .red, systemImageName: "stop.fill")
    }
}
