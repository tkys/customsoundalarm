import Foundation

/// 共有カードの時刻・完了文言（#393）。
enum ShareCardTimeLogic {
    /// 最初の時刻。いつもの候補の1つ目、無ければ 7:00。
    static func initialHourAndMinute(
        entries: [AlarmEntry],
        after now: Date = Date(),
        calendar: Calendar = .current
    ) -> (hour: Int, minute: Int) {
        if let suggestion = AlarmTimeSuggestionLogic.suggestions(
            entries: entries,
            after: now,
            calendar: calendar
        ).first {
            return (suggestion.hour, suggestion.minute)
        }
        return (7, 0)
    }

    /// 次に鳴る日時。繰り返しが無ければ次の時刻、あれば次の曜日。
    static func nextFireDate(
        hour: Int,
        minute: Int,
        repeatWeekdays: [Int],
        after now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date? {
        AlarmEntry(
            hour: hour,
            minute: minute,
            isEnabled: true,
            repeatWeekdays: repeatWeekdays,
            soundFileName: ""
        ).nextFireDate(from: now, calendar: calendar)
    }

    /// 時刻の下に出す「今日（金）」「明日（土）」など。
    static func relativeDayText(
        fireDate: Date,
        now: Date = Date(),
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        bundle: Bundle = .main
    ) -> String {
        let narrow = weekdayText(
            fireDate,
            width: .narrow,
            locale: locale,
            calendar: calendar
        )
        if calendar.isDate(fireDate, inSameDayAs: now) {
            return String(
                format: bundle.localizedString(
                    forKey: "share_card_day_today_fmt",
                    value: nil,
                    table: nil
                ),
                narrow
            )
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(fireDate, inSameDayAs: tomorrow) {
            return String(
                format: bundle.localizedString(
                    forKey: "share_card_day_tomorrow_fmt",
                    value: nil,
                    table: nil
                ),
                narrow
            )
        }
        return weekdayText(
            fireDate,
            width: .wide,
            locale: locale,
            calendar: calendar
        )
    }

    /// 「明日 7:00 に鳴ります」「平日 7:00 に鳴ります」。
    static func completionText(
        hour: Int,
        minute: Int,
        repeatWeekdays: [Int],
        now: Date = Date(),
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        bundle: Bundle = .main
    ) -> String {
        let time = AlarmTimeFormat.display(
            hour: hour,
            minute: minute,
            locale: locale,
            calendar: calendar
        )
        if !repeatWeekdays.isEmpty {
            let summary = AlarmRepeatSummary.text(for: repeatWeekdays)
            return String(
                format: bundle.localizedString(
                    forKey: "alarm_will_ring_on_weekday_fmt",
                    value: nil,
                    table: nil
                ),
                summary,
                time
            )
        }
        guard let fireDate = nextFireDate(
            hour: hour,
            minute: minute,
            repeatWeekdays: [],
            after: now,
            calendar: calendar
        ) else {
            return time
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(fireDate, inSameDayAs: tomorrow) {
            return String(
                format: bundle.localizedString(
                    forKey: "share_card_ring_tomorrow_fmt",
                    value: nil,
                    table: nil
                ),
                time
            )
        }
        return String(
            format: bundle.localizedString(
                forKey: "alarm_will_ring_on_weekday_fmt",
                value: nil,
                table: nil
            ),
            weekdayText(fireDate, width: .wide, locale: locale, calendar: calendar),
            time
        )
    }

    /// 繰り返しの種類（計測用）。
    static func repeatKind(weekdays: [Int]) -> String {
        let days = Array(Set(weekdays.filter { (1...7).contains($0) })).sorted()
        if days.isEmpty { return "one_time" }
        if days.count == 7 { return "every_day" }
        if days == [2, 3, 4, 5, 6] { return "weekdays" }
        if days == [1, 7] { return "weekends" }
        return "custom"
    }

    /// 共有された音の長さの区分（計測用）。
    static func mediaDurationBucket(_ seconds: Double) -> String {
        switch seconds {
        case ..<30: return "under_30s"
        case ..<60: return "30_60s"
        case ..<180: return "1_3min"
        default: return "over_3min"
        }
    }

    private static func weekdayText(
        _ date: Date,
        width: Date.FormatStyle.Symbol.Weekday,
        locale: Locale,
        calendar: Calendar
    ) -> String {
        var style = Date.FormatStyle().weekday(width)
        style.locale = locale
        style.calendar = calendar
        return date.formatted(style)
    }
}
