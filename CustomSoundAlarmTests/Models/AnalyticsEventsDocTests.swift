import Testing
import Foundation
@testable import CustomSoundAlarm

/// `docs/analytics-events.md` に全イベント名が載っていることを検証する（#124）。
struct AnalyticsEventsDocTests {

    private static let allEventNames = [
        "alarm_created",
        "alarm_edited",
        "alarm_deleted",
        "alarm_duplicated",
        "alarm_permission",
        "permission_banner_shown",
        "permission_banner_tapped",
        "sound_import_landed",
        "sound_thumbnail_changed",
        "share_card_shown",
        "share_alarm_created",
        "share_card_dismissed",
        "share_card_ingested",
        "silent_sound_blocked",
        "alarm_fired",
        "alarm_stopped",
        "alarm_snoozed",
        "alarm_toggled",
        "time_suggestion_shown",
        "alarm_orphan_cancelled",
        "test_ring_scheduled",
        "test_ring_stopped",
        "test_ring_alerted",
        "test_ring_failed",
        "backup_alarm_enabled",
        "backup_alarm_disabled",
        "backup_alarm_fired",
        "backup_alarm_stopped",
        "backup_alarm_cancelled_by_stop",
        "backup_loud_variant_generated",
        "backup_loud_variant_failed",
        "volume_guide_opened",
        "update_prompt_shown",
        "update_prompt_tapped",
        "update_prompt_dismissed",
        "sound_selected",
        "ad_slot_eligible",
        "sound_preview_played",
        "music_library_unavailable",
        "alarm_editor_more_opened",
        "control_opened",
        "alarm_skip_set",
        "alarm_skip_undone",
        "skip_all_set",
        "skip_all_sheet_opened",
        "skip_all_undone",
        "holiday_skip_toggled",
        "holiday_ring_override",
        "custom_sound_imported",
        "sound_analyzed",
        "stack_offer_shown",
        "stack_offer_accepted",
        "stack_offer_undone",
        "feature_unlock_shown",
        "feature_unlock_action",
        "playlist_apply_shown",
        "playlist_apply_action",
        "video_import_started",
        "video_import_failed",
        "sound_picker_recent_used",
        "bedside_entered",
        "settings_opened",
        "support_contact_opened",
        "review_link_opened",
        "first_alarm_followup_shown",
        "first_alarm_followup_action",
        "bedside_exited",
        "bedside_setting_changed",
        "onboarding_step_viewed",
        "onboarding_source_selected",
        "onboarding_completed",
        "review_requested",
        "review_request_blocked"
    ]

    private var docURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Models
            .deletingLastPathComponent() // CustomSoundAlarmTests
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("docs/analytics-events.md")
    }

    @Test
    func allEventNamesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        for name in Self.allEventNames {
            #expect(doc.contains("| `\(name)` |"), "docs/analytics-events.md の表に `\(name)` がありません")
        }
    }

    @Test
    func alarmCreatedCarryOverPropertiesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `alarm_created` |") }
        )
        #expect(row.contains("time_suggestion_used"))
        #expect(row.contains("carried_over"))
    }

    @Test
    func customSoundImportedProcessingBucketIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `custom_sound_imported` |") }
        )
        #expect(row.contains("processing_ms_bucket"))
        #expect(row.contains("under_300ms"))
    }

    @Test
    func shareCardEventsAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        for name in ["share_card_shown", "share_alarm_created", "share_card_dismissed", "share_card_ingested"] {
            #expect(doc.contains("| `\(name)` |"), "\(name) が docs にありません")
        }
    }

    @Test
    func alarmEditedSoundChangedIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `alarm_edited` |") }
        )
        #expect(row.contains("sound_changed"))
        #expect(row.contains("via"))
    }

    @Test
    func permissionBannerOriginIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first {
                $0.hasPrefix("| `permission_banner_tapped` |")
            }
        )
        #expect(row.contains("origin"))
        #expect(row.contains("list_banner"))
        #expect(row.contains("after_save"))
    }

    @Test
    func featureUnlockFiredBeforeIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `feature_unlock_shown` |") }
        )
        #expect(row.contains("fired_before"))
    }

    @Test
    func playlistApplyPropertiesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let shown = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `playlist_apply_shown` |") }
        )
        #expect(shown.contains("source"))
        #expect(shown.contains("alarm_count_bucket"))
        let action = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `playlist_apply_action` |") }
        )
        #expect(action.contains("selected_count"))
    }

    @Test
    func firstAlarmFollowupEventsAreDocumentedAsDeprecated() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        for name in ["first_alarm_followup_shown", "first_alarm_followup_action"] {
            let row = try #require(
                doc.split(separator: "\n").first { $0.hasPrefix("| `\(name)` |") }
            )
            #expect(row.contains("1.8.6 で廃止"))
        }
    }

    @Test
    func skipAllPresetsAndSheetOpenedAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let opened = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `skip_all_sheet_opened` |") }
        )
        #expect(opened.contains("1.8.6"))
        let set = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `skip_all_set` |") }
        )
        #expect(set.contains("24h/7d/custom"))
        #expect(!set.contains("3d/"), "3日間は 1.8.6 で廃止（#332）")
    }

    @Test
    func soundKindAnalyticsAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let imported = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `custom_sound_imported` |") }
        )
        #expect(!imported.contains("content_kind"))
        #expect(!imported.contains("bpm_bucket"))
        let analyzed = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `sound_analyzed` |") }
        )
        #expect(analyzed.contains("content_kind"))
        #expect(analyzed.contains("bpm_bucket"))
        #expect(analyzed.contains("trigger"))
        #expect(analyzed.contains("source"))
        for key in ["has_music_sound", "has_voice_sound", "has_animal_sound"] {
            #expect(doc.contains("| `\(key)` |"))
        }
    }

    @Test
    func stackOfferAnalyticsAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let created = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `alarm_created` |") }
        )
        #expect(created.contains("stack_offer"))
        #expect(created.contains("batch_id"))
        #expect(created.contains("batch_index"))
        for name in ["stack_offer_shown", "stack_offer_accepted", "stack_offer_undone"] {
            let row = try #require(
                doc.split(separator: "\n").first { $0.hasPrefix("| `\(name)` |") }
            )
            #expect(row.contains("interval"))
            #expect(row.contains("count"))
        }
    }

    @Test
    func alarmFiredDetectionValuesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `alarm_fired` |") }
        )
        for detection in ["observer", "reconcile", "stopped"] {
            #expect(
                row.contains(detection),
                "docs/analytics-events.md の alarm_fired に detection=\(detection) がありません"
            )
        }
    }

    @Test
    func bufferedEventTimestampIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        #expect(doc.contains("実際の発生時刻"))
        #expect(doc.contains("properties.timestamp"))
    }

    @Test
    func soundPreviewSourcesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let row = try #require(
            doc.split(separator: "\n").first { $0.hasPrefix("| `sound_preview_played` |") }
        )
        for source in SoundPreviewSource.allCases {
            #expect(
                row.contains(source.rawValue),
                "docs/analytics-events.md の sound_preview_played に \(source.rawValue) がありません"
            )
        }
    }

    @Test
    func userPropertiesAreDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        let properties = [
            "custom_sound_count",
            "alarm_count",
            "first_install_version",
            "sound_total_seconds_bucket",
            "sound_max_seconds_bucket",
            "backup_alarm_count",
            "backup_early_access",
            "first_install_build"
        ]
        for name in properties {
            #expect(doc.contains("| `\(name)` |"), "docs/analytics-events.md の表に `\(name)` がありません")
        }
    }

    @Test
    func appearanceSuperPropertyIsDocumented() throws {
        let doc = try String(contentsOf: docURL, encoding: .utf8)
        #expect(doc.contains("| `ui_appearance` |"))
        #expect(doc.contains("light"))
        #expect(doc.contains("dark"))
    }
}
