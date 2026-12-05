import Foundation

/// 追加画面・共有カードの時刻候補（#206）。共有の拡張からも使う。

struct AlarmTimeSuggestion: Identifiable, Equatable {
    let hour: Int
    let minute: Int

    var id: String { "\(hour):\(minute)" }
    var label: String { label(locale: .current) }

    /// 端末の 12/24 時間設定に合わせた表示（#206 レビュー）。
    func label(locale: Locale, calendar: Calendar = .current) -> String {
        var components = calendar.dateComponents([.year, .month, .day], from: Date())
        components.hour = hour
        components.minute = minute
        guard let date = calendar.date(from: components) else {
            return String(format: "%d:%02d", hour, minute)
        }
        return date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)
        )
    }
}

enum AlarmTimeSuggestionLogic {
    /// 次に鳴る日の、いちばん遅い時刻の +5分・+10分。
    /// オフのアラームは含めない。日付をまたぐ時刻も時・分だけ返す。
    static func suggestions(
        entries: [AlarmEntry],
        after now: Date = Date(),
        calendar: Calendar = .current
    ) -> [AlarmTimeSuggestion] {
        let upcoming = entries
            .filter(\.isEnabled)
            .compactMap { entry -> (AlarmEntry, Date)? in
                entry.nextFireDate(from: now, calendar: calendar).map { (entry, $0) }
            }
        guard let firstDay = upcoming.map({ calendar.startOfDay(for: $0.1) }).min() else {
            return []
        }
        let sameDay = upcoming.filter { calendar.isDate($0.1, inSameDayAs: firstDay) }
        guard let latest = sameDay.map(\.1).max() else { return [] }

        return [5, 10].compactMap { offset in
            guard let date = calendar.date(byAdding: .minute, value: offset, to: latest) else {
                return nil
            }
            let components = calendar.dateComponents([.hour, .minute], from: date)
            return AlarmTimeSuggestion(
                hour: components.hour ?? 0,
                minute: components.minute ?? 0
            )
        }
    }
}
