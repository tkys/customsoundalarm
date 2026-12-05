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
        ).first,
           let fire = nextFireDate(
               hour: suggestion.hour,
               minute: suggestion.minute,
               repeatWeekdays: [],
               after: now,
               calendar: calendar
           ),
           fire.timeIntervalSince(now) > 60 * 60 {
            return (suggestion.hour, suggestion.minute)
        }
        // 候補が1時間以内に鳴るなら使わない。7:00 の次の回にする。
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

    /// 時刻の下に出す日付。「12月6日（土）」。
    static func dateText(
        _ fireDate: Date,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        bundle: Bundle = .main
    ) -> String {
        var dateStyle = Date.FormatStyle.dateTime.month(.abbreviated).day()
        dateStyle.locale = locale
        dateStyle.calendar = calendar
        let date = fireDate.formatted(dateStyle)
        let weekday = weekdayText(
            fireDate,
            width: .abbreviated,
            locale: locale,
            calendar: calendar
        )
        return String(
            format: bundle.localizedString(
                forKey: "share_card_date_weekday_fmt",
                value: nil,
                table: nil
            ),
            date,
            weekday
        )
    }

    /// 「あと6時間」「あと45分」。1時間以上は分を切り捨てる。
    static func remainingText(
        until fireDate: Date,
        now: Date = Date(),
        bundle: Bundle = .main
    ) -> String {
        let seconds = max(0, fireDate.timeIntervalSince(now))
        if seconds >= 3600 {
            return String(
                format: bundle.localizedString(
                    forKey: "share_card_remaining_hours_fmt",
                    value: nil,
                    table: nil
                ),
                Int(seconds / 3600)
            )
        }
        return String(
            format: bundle.localizedString(
                forKey: "share_card_remaining_minutes_fmt",
                value: nil,
                table: nil
            ),
            max(1, Int(seconds / 60))
        )
    }

    /// 「12月6日（土）・あと6時間」。繰り返しは「平日・…」。
    static func dateAndRemainingText(
        fireDate: Date,
        now: Date = Date(),
        repeatSummary: String? = nil,
        locale: Locale = .autoupdatingCurrent,
        calendar: Calendar = .autoupdatingCurrent,
        bundle: Bundle = .main
    ) -> String {
        let date = dateText(
            fireDate,
            locale: locale,
            calendar: calendar,
            bundle: bundle
        )
        let remaining = remainingText(until: fireDate, now: now, bundle: bundle)
        if let repeatSummary, !repeatSummary.isEmpty {
            return String(
                format: bundle.localizedString(
                    forKey: "share_card_repeat_date_fmt",
                    value: nil,
                    table: nil
                ),
                repeatSummary,
                date,
                remaining
            )
        }
        return String(
            format: bundle.localizedString(
                forKey: "share_card_date_remaining_fmt",
                value: nil,
                table: nil
            ),
            date,
            remaining
        )
    }

    /// 「12月6日（土）7:00 に鳴ります」「平日 7:00 に鳴ります」。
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
        return String(
            format: bundle.localizedString(
                forKey: "alarm_will_ring_on_weekday_fmt",
                value: nil,
                table: nil
            ),
            dateText(fireDate, locale: locale, calendar: calendar, bundle: bundle),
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
