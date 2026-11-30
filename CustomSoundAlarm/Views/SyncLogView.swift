#if DEBUG
import SwiftUI

/// 同期の実行記録（DEBUG のみ・#163）。
/// 「なぜ作り直したか」を確認するための開発者向け画面。
struct SyncLogView: View {
    @State private var entries: [AlarmSyncLogEntry] = AppGroup.alarmSyncLog
    @State private var probeRecords: [RingDelayProbeRecord] = RingDelayProbe.records()
    @State private var counts = AlarmScheduler.shared.debugAlarmCounts()

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm:ss"
        return formatter
    }()

    var body: some View {
        List {
            // 取り残し（アプリに出ないのに AlarmKit に残っているアラーム）の確認用
            Section("AlarmKit") {
                row("登録", "\(counts.registered)件")
                row("対応表", "\(counts.mapped)件")
                row("取り残し", "\(counts.unmapped)件")
                    .accessibilityIdentifier("syncLog.unmapped")
            }
            Section("鳴り始めの記録（試作）") {
                if probeRecords.isEmpty {
                    Text("記録はありません")
                        .foregroundStyle(Color.textSecondary)
                } else {
                    ForEach(probeRecords.reversed()) { record in
                        row("アラーム", probeLabel(record))
                        row("時刻", probeDetail(record))
                    }
                }
                Button("消去") {
                    RingDelayProbe.clear()
                    probeRecords = []
                }
                .accessibilityIdentifier("syncLog.probeClear")
            }
            if entries.isEmpty {
                Text("同期の記録はまだありません")
                    .foregroundStyle(Color.textSecondary)
            } else {
                ForEach(entries.reversed()) { entry in
                    Section {
                        row("きっかけ", entry.trigger.rawValue)
                        row("時刻", Self.timestampFormatter.string(from: entry.timestamp))
                        row("作り直し", "\(entry.rescheduledCount)件")
                        row("延期", "\(entry.deferredCount)件")
                        if entry.rescheduledCount > 0 {
                            row(
                                "理由",
                                "changed \(entry.changedCount) / missing \(entry.missingCount) / forced \(entry.forcedCount)"
                            )
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("syncLog.root")
        .navigationTitle("同期ログ")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("消去") {
                    AppGroup.alarmSyncLog = []
                    entries = []
                }
                .accessibilityIdentifier("syncLog.clear")
            }
        }
        .onAppear {
            entries = AppGroup.alarmSyncLog
            probeRecords = RingDelayProbe.records()
            counts = AlarmScheduler.shared.debugAlarmCounts()
        }
        .refreshable {
            entries = AppGroup.alarmSyncLog
            probeRecords = RingDelayProbe.records()
            counts = AlarmScheduler.shared.debugAlarmCounts()
        }
    }

    private func probeLabel(_ record: RingDelayProbeRecord) -> String {
        guard let id = UUID(uuidString: record.entryID),
              let entry = AlarmStore.shared.alarms.first(where: { $0.id == id })
        else { return record.entryID }
        return entry.label.isEmpty ? entry.timeString : "\(entry.timeString) \(entry.label)"
    }

    private func probeDetail(_ record: RingDelayProbeRecord) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        guard let id = UUID(uuidString: record.entryID),
              let scheduled = AppGroup.primaryScheduledFireDates[id]
        else {
            return formatter.string(from: record.firstSeenAt)
        }
        let delay = Int(record.firstSeenAt.timeIntervalSince(scheduled).rounded())
        return "予定 \(formatter.string(from: scheduled)) / 記録 \(formatter.string(from: record.firstSeenAt)) / \(delay)秒"
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Color.textSecondary)
            Spacer()
            Text(value)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .font(.caption)
    }
}
#endif
