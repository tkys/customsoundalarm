import Foundation

/// 2本目を保存した直後に出す「5分おきにあと2本」の提案（#198）。
struct StackOffer: Equatable, Sendable {
    enum Direction: String, Sendable {
        /// 今作ったアラームより後の時刻へ足す。
        case later
        /// 今作ったアラームより前の時刻へ足す。
        case earlier
    }

    let savedAlarmID: UUID
    let matchedAlarmID: UUID
    let intervalMinutes: Int
    let count: Int
    let direction: Direction
    let batchID: UUID
    let addedTimes: [StackOfferTime]
}

struct StackOfferTime: Equatable, Sendable {
    let hour: Int
    let minute: Int
}

/// 連続アラームの提案条件と、足すアラームの組み立て（#198）。
enum StackOfferLogic {
    static let minimumIntervalMinutes = 1
    static let maximumIntervalMinutes = 15
    static let addedCount = 2
    /// 15分以内に鳴るアラーム（試しに作ったもの）には出さない。
    /// 1時間以内の1回きりのうち85%は10分以内（11/29 集計）。昼寝などの本番には出したいので15分にした。
    static let minimumLeadSeconds: TimeInterval = 15 * 60
    /// AlarmKit の上限は公開されていない。未文書の実測として 64 件前後という報告があるため、
    /// 安全側で 64 を目安にし、足す余裕が無いときは提案しない。
    static let maximumScheduledAlarms = 64

    /// 提案を出してよいか。出す条件をすべて満たすときだけ返す。
    /// - Parameters:
    ///   - registeredAlarmCount: いま AlarmKit に登録されている数（試しアラームを含む）。
    ///   - isNew: 新規作成の保存だけ true。編集では呼ばない/呼んでも nil。
    static func offer(
        for saved: AlarmEntry,
        alarms: [AlarmEntry],
        now: Date,
        calendar: Calendar = .current,
        isNew: Bool,
        registeredAlarmCount: Int,
        batchID: UUID = UUID()
    ) -> StackOffer? {
        guard isNew, saved.isEnabled else { return nil }
        guard let savedNext = saved.nextFireDate(from: now, calendar: calendar) else {
            return nil
        }
        // 試しに作った15分以内のアラームには出さない。
        guard savedNext.timeIntervalSince(now) >= minimumLeadSeconds else { return nil }

        let candidates = alarms
            .filter { $0.id != saved.id && $0.isEnabled }
            .compactMap { alarm -> (alarm: AlarmEntry, next: Date, delta: TimeInterval)? in
                guard let next = alarm.nextFireDate(from: now, calendar: calendar) else {
                    return nil
                }
                let delta = next.timeIntervalSince(savedNext)
                let minutes = Int((abs(delta) / 60).rounded())
                guard (minimumIntervalMinutes...maximumIntervalMinutes).contains(minutes) else {
                    return nil
                }
                return (alarm, next, delta)
            }
            .sorted { lhs, rhs in
                let left = abs(lhs.delta)
                let right = abs(rhs.delta)
                if left != right { return left < right }
                return lhs.next < rhs.next
            }
        guard let matched = candidates.first else { return nil }

        let interval = Int((abs(matched.delta) / 60).rounded())
        guard (minimumIntervalMinutes...maximumIntervalMinutes).contains(interval) else {
            return nil
        }
        let direction: StackOffer.Direction = matched.delta < 0 ? .later : .earlier
        let sign = direction == .later ? 1 : -1

        var addedTimes: [StackOfferTime] = []
        for index in 1...addedCount {
            guard let date = calendar.date(
                byAdding: .minute,
                value: sign * interval * index,
                to: savedNext
            ) else { return nil }
            // 足すアラームが日付をまたがない。
            guard calendar.isDate(date, inSameDayAs: savedNext) else { return nil }
            let components = calendar.dateComponents([.hour, .minute], from: date)
            guard let hour = components.hour, let minute = components.minute else {
                return nil
            }
            addedTimes.append(StackOfferTime(hour: hour, minute: minute))
        }

        // 同じ時刻のオンのアラームがすでにあれば、その時刻は作らない。
        // 「あと2本」と言い切るため、2本とも空いているときだけ提案する。
        for time in addedTimes
        where alarms.contains(where: {
            $0.isEnabled && $0.hour == time.hour && $0.minute == time.minute
        }) {
            return nil
        }

        // AlarmKit の登録数の上限に近いときは出さない。
        // 保存した1本（寝過ごし防止があれば2枠）と、足す2本の余裕を見る。
        let savedSlots = saved.backupMinutes == nil ? 1 : 2
        guard registeredAlarmCount + savedSlots + addedCount <= maximumScheduledAlarms else {
            return nil
        }

        return StackOffer(
            savedAlarmID: saved.id,
            matchedAlarmID: matched.alarm.id,
            intervalMinutes: interval,
            count: addedCount,
            direction: direction,
            batchID: batchID,
            addedTimes: addedTimes
        )
    }

    /// 提案から足すアラームを作る。設定は今作ったアラームからコピーし、寝過ごし防止は外す。
    static func entries(for saved: AlarmEntry, offer: StackOffer) -> [AlarmEntry] {
        offer.addedTimes.map { time in
            AlarmEntry(
                hour: time.hour,
                minute: time.minute,
                isEnabled: true,
                label: saved.label,
                repeatWeekdays: saved.repeatWeekdays,
                soundFileName: saved.soundFileName,
                snoozeMinutes: saved.snoozeMinutes,
                backupMinutes: nil,
                playlistID: saved.playlistID,
                fadeIn: saved.fadeIn,
                skipDates: saved.skipDates,
                skipsHolidays: saved.skipsHolidays,
                holidayRingOverrides: saved.holidayRingOverrides,
                skipDisabledDate: saved.skipDisabledDate
            )
        }
    }

    /// 取り消しで消すアラーム。足した ID に一致するものだけ返す。
    static func entriesToRemove(
        from alarms: [AlarmEntry],
        ids: Set<UUID>
    ) -> [AlarmEntry] {
        alarms.filter { ids.contains($0.id) }
    }
}
