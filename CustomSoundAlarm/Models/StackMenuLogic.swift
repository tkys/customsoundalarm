import Foundation

/// 長押しメニューの「あと2本」の1項目（#349）。
struct StackMenuOption: Equatable, Sendable, Identifiable {
    /// 何分おきに足すか
    let intervalMinutes: Int
    /// 足す2本の時刻（起点からの順）
    let addedTimes: [StackOfferTime]

    var id: Int { intervalMinutes }
}

/// 長押しメニューの「あと2本」（#349）。
struct StackMenu: Equatable, Sendable {
    /// 起点の行。並びがあれば最後の1本、無ければ押した行。
    let anchorID: UUID
    /// 上から順に出す項目（最大3つ）。空ならセクションを出さない。
    let options: [StackMenuOption]
    /// 並びの続きとして足すか（間隔を並びから決めたか）。
    let isChained: Bool
}

/// 長押しメニューの「あと2本」の条件と、足すアラームの組み立て（#349）。
///
/// 起点・間隔・時刻・出す条件はすべてここに置き、`ContentView` は表示するだけにする。
enum StackMenuLogic {
    /// 押した行と同じ並びとみなす、隣どうしの最大の差（分）。
    static let maximumIntervalMinutes = StackOfferLogic.maximumIntervalMinutes

    /// 押した行から出す「あと2本」の項目を作る。出せないときは nil。
    /// - Parameters:
    ///   - pressed: 長押しした行
    ///   - alarms: いまの一覧（押した行を含む）
    ///   - registeredAlarmCount: いま AlarmKit に登録されている数
    static func menu(
        for pressed: AlarmEntry,
        alarms: [AlarmEntry],
        now: Date,
        calendar: Calendar = .current,
        registeredAlarmCount: Int
    ) -> StackMenu? {
        guard pressed.isEnabled,
              let pressedNext = pressed.nextFireDate(from: now, calendar: calendar)
        else { return nil }

        // 登録数の上限に近いときは、どの項目も出さない（#198 と同じ目安）。
        guard registeredAlarmCount + StackOfferLogic.addedCount
            <= StackOfferLogic.maximumScheduledAlarms
        else { return nil }

        let run = chain(
            for: pressed,
            pressedNext: pressedNext,
            alarms: alarms,
            now: now,
            calendar: calendar
        )
        guard let anchorItem = run.last else { return nil }
        let anchor = anchorItem.alarm
        let anchorNext = anchorItem.next

        let chained: Bool
        let chainedInterval: Int?
        if run.count >= 2, let previous = run.dropLast().last?.next {
            chained = true
            chainedInterval = minutes(from: previous, to: anchorNext)
        } else {
            chained = false
            chainedInterval = nil
        }

        // 並びの間隔をいちばん上にし、残りを 1・5・10 から小さい順に足して計3つ。
        var intervals: [Int] = []
        if let chainedInterval {
            intervals.append(chainedInterval)
        }
        intervals.append(contentsOf: [1, 5, 10]
            .filter { $0 != chainedInterval }
            .prefix(3 - intervals.count))

        let options = intervals.compactMap { interval -> StackMenuOption? in
            option(
                interval: interval,
                anchorNext: anchorNext,
                alarms: alarms,
                calendar: calendar
            )
        }

        guard !options.isEmpty else { return nil }
        return StackMenu(
            anchorID: anchor.id,
            options: options,
            isChained: chained
        )
    }

    /// 項目1つ。日付をまたぐ・時刻がふさがっているときは nil。
    private static func option(
        interval: Int,
        anchorNext: Date,
        alarms: [AlarmEntry],
        calendar: Calendar
    ) -> StackMenuOption? {
        var times: [StackOfferTime] = []
        for index in 1...StackOfferLogic.addedCount {
            guard let date = calendar.date(
                byAdding: .minute,
                value: interval * index,
                to: anchorNext
            ) else { return nil }
            guard calendar.isDate(date, inSameDayAs: anchorNext) else { return nil }
            let components = calendar.dateComponents([.hour, .minute], from: date)
            guard let hour = components.hour, let minute = components.minute else {
                return nil
            }
            times.append(StackOfferTime(hour: hour, minute: minute))
        }

        for time in times
        where alarms.contains(where: {
            $0.isEnabled && $0.hour == time.hour && $0.minute == time.minute
        }) {
            return nil
        }

        return StackMenuOption(intervalMinutes: interval, addedTimes: times)
    }

    /// 押した行と同じ並びを、次に鳴る日時でつないで返す（押した行を含む）。
    ///
    /// 並びの条件: オン・繰り返しの曜日がまったく同じ・隣どうしの差が1〜15分。
    /// 同じ時刻（差0分）の行は並びに数えない。
    private static func chain(
        for pressed: AlarmEntry,
        pressedNext: Date,
        alarms: [AlarmEntry],
        now: Date,
        calendar: Calendar
    ) -> [(alarm: AlarmEntry, next: Date)] {
        let weekdays = pressed.repeatWeekdays.sorted()
        var all: [(alarm: AlarmEntry, next: Date)] = []
        for alarm in alarms where alarm.isEnabled
            && alarm.repeatWeekdays.sorted() == weekdays {
            guard let next = alarm.nextFireDate(from: now, calendar: calendar) else {
                continue
            }
            all.append((alarm, next))
        }
        all.sort { $0.next < $1.next }

        // 同じ時刻の行は並びに数えない。押した行を残す。
        var candidates: [(alarm: AlarmEntry, next: Date)] = []
        for item in all {
            if let last = candidates.last, last.next == item.next {
                if item.alarm.id == pressed.id {
                    candidates[candidates.count - 1] = item
                }
                continue
            }
            candidates.append(item)
        }

        guard let pressedIndex = candidates.firstIndex(where: {
            $0.alarm.id == pressed.id
        }) else {
            return [(pressed, pressedNext)]
        }

        var start = pressedIndex
        var end = pressedIndex
        while start > 0 {
            let gap = minutes(from: candidates[start - 1].next, to: candidates[start].next)
            guard (1...maximumIntervalMinutes).contains(gap) else { break }
            start -= 1
        }
        while end + 1 < candidates.count {
            let gap = minutes(from: candidates[end].next, to: candidates[end + 1].next)
            guard (1...maximumIntervalMinutes).contains(gap) else { break }
            end += 1
        }
        return Array(candidates[start...end])
    }

    private static func minutes(from start: Date, to end: Date) -> Int {
        Int((end.timeIntervalSince(start) / 60).rounded())
    }

    /// 「複製」のサブメニューにするか。ずらす行が1つも無ければ、入れ子にしない（#349）。
    static func usesDuplicateSubmenu(_ menu: StackMenu?) -> Bool {
        guard let menu else { return false }
        return !menu.options.isEmpty
    }

    // MARK: - 足すアラーム

    /// 項目から足すアラームを作る。中身は #198 の `StackOfferLogic.entries` と同じ。
    static func entries(
        for anchor: AlarmEntry,
        option: StackMenuOption,
        batchID: UUID = UUID()
    ) -> [AlarmEntry] {
        let offer = StackOffer(
            savedAlarmID: anchor.id,
            matchedAlarmID: anchor.id,
            intervalMinutes: option.intervalMinutes,
            count: option.addedTimes.count,
            direction: .later,
            batchID: batchID,
            addedTimes: option.addedTimes
        )
        return StackOfferLogic.entries(for: anchor, offer: offer)
    }

    // MARK: - 全体の休み

    /// 全体の休み中に足すときの `entryIDs`。起点が休みに入っていなければ変えない。
    static func globalSkipEntryIDsAfterAdding(
        current: [UUID],
        anchorID: UUID,
        addedIDs: [UUID]
    ) -> [UUID] {
        guard current.contains(anchorID) else { return current }
        var updated = current
        for id in addedIDs where !updated.contains(id) {
            updated.append(id)
        }
        return updated
    }

    /// 取り消したときに、足した ID を全体の休みから外す。
    static func globalSkipEntryIDsAfterRemoving(
        current: [UUID],
        addedIDs: [UUID]
    ) -> [UUID] {
        let removed = Set(addedIDs)
        return current.filter { !removed.contains($0) }
    }
}
