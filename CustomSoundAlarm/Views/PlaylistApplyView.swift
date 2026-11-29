import SwiftUI

/// プレイリストを作ったあとに、使うアラームを選ぶ中身（#324 / #338）。
///
/// 解放カードの「作る」のあとは同じシートの中に置き、ライブラリの提案からは
/// `PlaylistApplyView` のシートに置く。どちらも同じ部品を使う。
struct PlaylistApplyContent: View {
    let playlistID: UUID
    let summary: PlaylistSummary
    let onFinish: (PlaylistApplyAction, Int) -> Void

    @State private var alarmStore = AlarmStore.shared
    @State private var selectedIDs: Set<UUID> = []
    @State private var didFinish = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var selectedAlarms: [AlarmEntry] {
        alarmStore.alarms.filter { selectedIDs.contains($0.id) }
    }

    private var showsBackupNote: Bool {
        selectedAlarms.contains { $0.backupMinutes != nil }
    }

    private var confirmTitle: String {
        String(
            format: String(localized: "playlist_apply_confirm_fmt"),
            selectedIDs.count
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    playlistRow
                        .accessibilityIdentifier("playlistApply.playlist")
                }

                Section {
                    ForEach(alarmStore.alarms) { alarm in
                        Button {
                            toggle(alarm.id)
                        } label: {
                            alarmRow(alarm)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("playlistApply.alarm")
                        .accessibilityAddTraits(
                            selectedIDs.contains(alarm.id) ? .isSelected : []
                        )
                    }
                } footer: {
                    if showsBackupNote {
                        Text("playlist_backup_note")
                            .font(.footnote)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityIdentifier("playlistApply.root")

            Divider()

            VStack(spacing: 8) {
                Button {
                    apply()
                } label: {
                    Text(confirmTitle)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(Color.actionFillEnd)
                .disabled(selectedIDs.isEmpty)
                .accessibilityIdentifier("playlistApply.apply")

                Button("playlist_apply_later") {
                    finish(.later)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("playlistApply.later")
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .onDisappear {
            finish(.dismissed)
        }
    }

    private var playlistRow: some View {
        PlaylistSummaryRow(summary: summary)
    }

    private func alarmRow(_ alarm: AlarmEntry) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if dynamicTypeSize.isAccessibilitySize {
                    // 最大の文字では時刻・ラベル・音を縦に積んで切らない
                    Text(alarm.displayTime)
                        .foregroundStyle(alarm.isEnabled ? .primary : Color.textMuted)
                    if !alarm.label.isEmpty {
                        Text(alarm.label)
                            .foregroundStyle(alarm.isEnabled ? .primary : Color.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    HStack(spacing: 6) {
                        Text(alarm.displayTime)
                            .foregroundStyle(alarm.isEnabled ? .primary : Color.textMuted)
                        if !alarm.label.isEmpty {
                            Text(alarm.label)
                                .foregroundStyle(alarm.isEnabled ? .primary : Color.textMuted)
                                .lineLimit(1)
                        }
                    }
                }
                HStack(spacing: 4) {
                    if !alarm.repeatWeekdays.isEmpty {
                        Text(AlarmRepeatSummary.text(for: alarm.repeatWeekdays))
                        Text("・")
                    }
                    Text(AlarmSoundDisplay.name(for: alarm))
                }
                .font(.footnote)
                .foregroundStyle(alarm.isEnabled ? Color.textSecondary : Color.textMuted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: selectedIDs.contains(alarm.id)
                ? "checkmark.circle.fill"
                : "circle")
                .font(.title3)
                .foregroundStyle(selectedIDs.contains(alarm.id)
                    ? Brand.orange
                    : Color.textMuted)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggle(_ id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func apply() {
        guard !selectedIDs.isEmpty else { return }
        let listBefore = alarmStore.alarms
        let updated = PlaylistApplyLogic.appliedAlarms(
            alarmStore.alarms,
            selectedIDs: selectedIDs,
            playlistID: playlistID
        )
        let changed = updated.filter { selectedIDs.contains($0.id) }
        for alarm in changed {
            guard let previous = listBefore.first(where: { $0.id == alarm.id }) else {
                continue
            }
            alarmStore.update(alarm)
            var context = AlarmHistoryLogic.context(for: alarm)
            context.list = AlarmHistoryLogic.listSnapshot(listBefore)
            context.prevAlarmTime = previous.timeString
            AnalyticsService.shared.capture(
                AlarmSaveAnalytics.editedEvent(
                    entry: alarm,
                    wasEnabled: previous.isEnabled,
                    soundChanged: true,
                    via: .playlistApply,
                    context: context
                ),
                properties: AlarmSaveAnalytics.hoursUntilProperties(for: alarm)
            )
        }
        for alarm in changed {
            if let source = BackupLoudVariantService.sourceToPrepare(
                backupMinutes: alarm.backupMinutes,
                resolvedSourceFileName: AlarmScheduler.shared.backupSourceFileName(for: alarm)
            ) {
                BackupLoudVariantService.prepareInBackground(for: source)
            }
        }
        AlarmScheduler.shared.syncAlarms(
            alarmStore.alarms,
            editedEntryIDs: selectedIDs,
            trigger: .edit
        )
        finish(.apply)
    }

    private func finish(_ action: PlaylistApplyAction) {
        guard !didFinish else { return }
        didFinish = true
        onFinish(action, selectedIDs.count)
    }
}

/// プレイリストを作ったあとに、使うアラームを選ぶシート（#324）。
/// ライブラリの提案から作ったときの入口。解放カードは同じ中身をシート内に置く。
struct PlaylistApplyView: View {
    let playlist: Playlist
    let onFinish: (PlaylistApplyAction, Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PlaylistApplyContent(
            playlistID: playlist.id,
            summary: PlaylistSummary(
                playlist: playlist,
                sounds: SoundStore.shared.sounds
            ),
            onFinish: onFinish
        )
        .presentationDetents(
            PlaylistApplyPresentation.size(
                alarmCount: AlarmStore.shared.alarms.count,
                isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                isChoosingAlarms: true
            ) == .large
                ? [.large]
                : [.medium]
        )
        .presentationDragIndicator(.visible)
    }
}
