import Foundation

/// いちばん最近作ったアラームから、カードに必要な設定だけを引き継ぐ（#393）。
enum ShareCardRecentAlarm {
    static func newest(in entries: [AlarmEntry]) -> AlarmEntry? {
        entries.last
    }

    static func defaultLabel(bundle: Bundle = .main) -> String {
        bundle.localizedString(
            forKey: "alarm_placeholder",
            value: nil,
            table: nil
        )
    }
}
