import SwiftUI

/// ライブラリ・プレイリスト・曲を足す画面で共通の音の1行（#387）。
///
/// - 48pt のサムネイル（動画のひとこま・埋め込みジャケット・波形）
/// - 名前と、その下に「長さ · 使っているアラームの数」
/// - 右端に再生・停止
/// - 鳴っている間はサムネイルをオレンジで光らせる
struct SoundRowContent: View {
    let sound: AlarmSound?
    let name: String
    /// 選んでいる印（チェック）を出すか。
    let showsSelectionMark: Bool
    let isSelected: Bool
    let rowIdentifier: String
    let playIdentifier: String?
    /// 選んだ印に付ける識別子（UIテスト用）。
    var selectionMarkIdentifier: String? = nil
    /// 行を押したとき（選ぶ・鳴らす・止める）。
    let onTap: () -> Void
    /// 右端の再生・停止。nil なら出さない。
    let onPlay: (() -> Void)?

    @State private var audioPlayer = AudioPlayer.shared
    @State private var alarmStore = AlarmStore.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isPlaying: Bool {
        guard let sound else { return false }
        return audioPlayer.playingFileName == sound.fileName
    }

    /// 2行目。「0:32 · アラーム 2」。使っていない音にはアラームの数を出さない。
    private var subtitle: String? {
        guard let sound else { return nil }
        var parts: [String] = []
        if let seconds = sound.durationSeconds {
            parts.append(Self.durationText(seconds))
        }
        let count = usedAlarmCount
        // 最大の文字サイズでは、2行目が縦に折れて読みにくくなるので長さだけにする
        if count > 0, !dynamicTypeSize.isAccessibilitySize {
            parts.append("\(String(localized: "alarm_title")) \(count)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var usedAlarmCount: Int {
        guard let fileName = sound?.fileName else { return 0 }
        return alarmStore.alarms.filter {
            $0.playlistID == nil && $0.soundFileName == fileName
        }.count
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // 最大の文字サイズでは、編集の − と並べ替えのつまみで横が狭くなる。
            // 再生は右下に下ろして、名前と長さに幅を渡す。
            VStack(alignment: .trailing, spacing: 8) {
                contentButton
                    .frame(maxWidth: .infinity, alignment: .leading)
                playButton
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else {
            HStack(spacing: 12) {
                contentButton
                playButton
            }
        }
    }

    private var contentButton: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 3) {
                    Text(name)
                        .font(.body)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(verbatim: subtitle)
                            .font(.footnote)
                            .foregroundStyle(Color.textSecondary)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsSelectionMark, isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Brand.orange)
                        .fontWeight(.semibold)
                        .accessibilityIdentifier(selectionMarkIdentifier ?? "")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityIdentifier(rowIdentifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        #if DEBUG
        // UIテスト用: いまの画像のファイル名を読めるようにする（#391）
        .accessibilityValue(sound?.thumbnailFileName ?? "")
        #endif
    }

    @ViewBuilder
    private var playButton: some View {
        if let onPlay, sound != nil {
            Button(action: onPlay) {
                Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle")
                    .font(.title2)
                    .foregroundStyle(Color.actionText)
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? Text("stop") : Text("preview"))
            .accessibilityIdentifier(playIdentifier ?? "")
        }
    }

    /// 鳴っている間は、34pt のときと同じ形の光を 48pt に合わせて大きくする。
    private var thumbnail: some View {
        ZStack {
            if isPlaying {
                Circle()
                    .fill(Brand.orange.opacity(0.25))
                    .frame(width: 54, height: 54)
                    .blur(radius: 5)
            }

            SoundThumbnail(sound: sound, size: 48)

            if isPlaying {
                RoundedRectangle(cornerRadius: 48 * 0.22, style: .continuous)
                    .strokeBorder(Brand.orange, lineWidth: 1.5)
                    .frame(width: 48, height: 48)
            }
        }
        .frame(width: 54)
    }

    static func durationText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
