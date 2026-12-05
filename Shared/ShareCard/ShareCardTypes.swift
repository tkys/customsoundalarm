import Foundation

/// 共有カードで作った音の情報（#393）。拡張から本体へ受け渡す。
struct ShareCardSound: Codable, Sendable, Equatable {
    var id: UUID
    var name: String
    var fileName: String
    var thumbnailFileName: String?
    var durationSeconds: Double?
    var lufsAtImport: Double?
    var gainDbAtImport: Double?
    var importKind: String

    func alarmSound() -> AlarmSound {
        AlarmSound(
            id: id,
            name: name,
            fileName: fileName,
            isPreset: false,
            durationSeconds: durationSeconds,
            thumbnailFileName: thumbnailFileName,
            importKind: importKind,
            lufsAtImport: lufsAtImport,
            gainDbAtImport: gainDbAtImport
        )
    }
}

/// 共有カードで決めたアラームの設定（#393）。拡張から本体へ受け渡す。
struct ShareCardAlarmDraft: Codable, Sendable, Equatable {
    var hour: Int
    var minute: Int
    var repeatWeekdays: [Int]
    var snoozeMinutes: Int
    var label: String
    var backupMinutes: Int?

    func entry(entryID: UUID, soundFileName: String) -> AlarmEntry {
        AlarmEntry(
            id: entryID,
            hour: hour,
            minute: minute,
            isEnabled: true,
            label: label,
            repeatWeekdays: repeatWeekdays.sorted(),
            soundFileName: soundFileName,
            snoozeMinutes: snoozeMinutes,
            backupMinutes: backupMinutes,
            playlistID: nil,
            fadeIn: .off
        )
    }
}

/// 受け取り箱の1件（#393）。拡張は追記だけし、本体が取り込む。
struct ShareCardInboxItem: Codable, Sendable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var entryID: UUID
    var alarmKitID: UUID
    var sound: ShareCardSound
    var alarm: ShareCardAlarmDraft
}

/// 許可が無いときに本体へ渡す1件（#393）。
struct PendingShareAlarm: Codable, Sendable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var sound: ShareCardSound
    var alarm: ShareCardAlarmDraft
}

/// 名前の整形と受け渡しをまとめる（#393）。
enum ShareCardPayload {
    static func sound(
        id: UUID = UUID(),
        name: String,
        fileName: String,
        thumbnailFileName: String?,
        durationSeconds: Double?,
        lufsAtImport: Double?,
        gainDbAtImport: Double?,
        importKind: String
    ) -> ShareCardSound {
        ShareCardSound(
            id: id,
            name: name,
            fileName: fileName,
            thumbnailFileName: thumbnailFileName,
            durationSeconds: durationSeconds,
            lufsAtImport: lufsAtImport,
            gainDbAtImport: gainDbAtImport,
            importKind: importKind
        )
    }
}
