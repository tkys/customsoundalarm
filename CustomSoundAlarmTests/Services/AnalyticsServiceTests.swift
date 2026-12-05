import Testing
import Foundation
@testable import CustomSoundAlarm

// MARK: - MockBackend

/// テスト用 PostHog バックエンドのモック。SDK に依存せず、
/// 最後に capture されたイベント名とプロパティを記録する。
private final class MockBackend: AnalyticsBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var _captures: [(event: String, properties: [String: Any]?, timestamp: Date?)] = []
    private var _userProperties: [String: Any] = [:]
    private var _superProperties: [String: Any] = [:]

    var captures: [(event: String, properties: [String: Any]?, timestamp: Date?)] {
        lock.withLock { _captures }
    }

    var captureCount: Int {
        lock.withLock { _captures.count }
    }

    var userProperties: [String: Any] {
        lock.withLock { _userProperties }
    }

    var superProperties: [String: Any] {
        lock.withLock { _superProperties }
    }

    func capture(_ event: String, properties: [String: Any]?, timestamp: Date?) {
        lock.withLock {
            _captures.append((event, properties, timestamp))
        }
    }

    func setUserProperties(_ properties: [String: Any]) {
        lock.withLock {
            _userProperties = properties
        }
    }

    func register(_ properties: [String: Any]) {
        lock.withLock {
            _superProperties.merge(properties) { _, new in new }
        }
    }
}

// MARK: - AnalyticsEventTests

/// AnalyticsEvent の「イベント名・プロパティ変換ロジック」を SDK 非依存で検証する。
struct AnalyticsEventTests {

    @Test
    func eventNameMapping() {
        #expect(AnalyticsEvent.alarmCreated(hasCustomSound: true, isRepeating: false, snoozeMinutes: 0).name == "alarm_created")
        #expect(AnalyticsEvent.backupAlarmStopped(minutes: 15, snoozesBefore: 2, hour: 7).name == "backup_alarm_stopped")
        #expect(AnalyticsEvent.soundSelected(kind: .imported, rankBucket: "2-3").name == "sound_selected")
        #expect(AnalyticsEvent.customSoundImported(source: .video).name == "custom_sound_imported")
        #expect(AnalyticsEvent.customSoundImported(source: .audio).name == "custom_sound_imported")
        #expect(AnalyticsEvent.soundPreviewPlayed(source: .selectTap).name == "sound_preview_played")
        #expect(AnalyticsEvent.alarmSkipSet(scope: .day, days: 1, alarmCount: 3).name == "alarm_skip_set")
        #expect(AnalyticsEvent.alarmSkipUndone.name == "alarm_skip_undone")
        #expect(AnalyticsEvent.skipAllSet(preset: "24h", alarmCount: 3).name == "skip_all_set")
        #expect(AnalyticsEvent.skipAllSheetOpened.name == "skip_all_sheet_opened")
        #expect(AnalyticsEvent.skipAllUndone.name == "skip_all_undone")
        #expect(AnalyticsEvent.holidaySkipToggled(enabled: true).name == "holiday_skip_toggled")
        #expect(AnalyticsEvent.holidayRingOverride.name == "holiday_ring_override")
        // Phase 2
        #expect(AnalyticsEvent.alarmEdited(hasCustomSound: true, isRepeating: false, snoozeMinutes: 0).name == "alarm_edited")
        #expect(AnalyticsEvent.alarmDeleted.name == "alarm_deleted")
        #expect(AnalyticsEvent.alarmPermission(status: .authorized).name == "alarm_permission")
        #expect(AnalyticsEvent.videoImportStarted(source: .photoLibrary).name == "video_import_started")
        #expect(AnalyticsEvent.videoImportFailed(reason: .unknown).name == "video_import_failed")
        #expect(AnalyticsEvent.alarmDuplicated.name == "alarm_duplicated")
        #expect(AnalyticsEvent.soundPickerRecentUsed.name == "sound_picker_recent_used")
        // Phase 3
        #expect(AnalyticsEvent.alarmFired(wasAppForeground: true, hour: 8, isRepeating: false, detection: "observer").name == "alarm_fired")
        #expect(AnalyticsEvent.alarmStopped(hour: 8).name == "alarm_stopped")
        #expect(AnalyticsEvent.alarmSnoozed(from: "observer").name == "alarm_snoozed")
        #expect(AnalyticsEvent.alarmToggled(
            enabled: true,
            daysSinceCreated: 2
        ).name == "alarm_toggled")
        #expect(AnalyticsEvent.timeSuggestionShown(
            suggestions: "6:35,6:40"
        ).name == "time_suggestion_shown")
        // Phase 4（ベッドサイドモード・#68）
        #expect(AnalyticsEvent.bedsideEntered(layout: "digital_large", theme: "white", hour: 23, entry: .settings).name == "bedside_entered")
        #expect(AnalyticsEvent.settingsOpened.name == "settings_opened")
        #expect(AnalyticsEvent.supportContactOpened(method: .mail, diagnosticsAttached: true).name == "support_contact_opened")
        #expect(AnalyticsEvent.reviewLinkOpened.name == "review_link_opened")
        #expect(AnalyticsEvent.bedsideExited(durationBucket: "over_2h", exitMethod: "long_press").name == "bedside_exited")
        #expect(AnalyticsEvent.bedsideSettingChanged(setting: .layout, value: .string("minimal")).name == "bedside_setting_changed")
        // #71: バックグラウンド退出も同じイベント名
        #expect(AnalyticsEvent.bedsideExited(durationBucket: "under_1min", exitMethod: "backgrounded").name == "bedside_exited")
        // #109: 試しに鳴らす
        #expect(AnalyticsEvent.testRingScheduled(kind: .own).name == "test_ring_scheduled")
        #expect(AnalyticsEvent.testRingScheduled(kind: .backup).name == "test_ring_scheduled")
        #expect(AnalyticsEvent.testRingStopped(hour: 8).name == "test_ring_stopped")
        #expect(AnalyticsEvent.testRingAlerted(
            kind: .own,
            waitBucket: .twoToFour,
            rendered: true
        ).name == "test_ring_alerted")
        // #150: 今すぐ鳴らすの失敗
        #expect(AnalyticsEvent.testRingFailed(reason: .notAuthorized, kind: .own).name == "test_ring_failed")
        #expect(AnalyticsEvent.testRingFailed(reason: .denied, kind: .backup).name == "test_ring_failed")
        #expect(AnalyticsEvent.testRingFailed(reason: .scheduleError, kind: .own).name == "test_ring_failed")
        #expect(AnalyticsEvent.testRingFailed(reason: .simulator, kind: .own).name == "test_ring_failed")
        // #110: 最終アラーム
        #expect(AnalyticsEvent.backupAlarmEnabled(minutes: 15).name == "backup_alarm_enabled")
        #expect(AnalyticsEvent.backupAlarmDisabled(minutes: 20).name == "backup_alarm_disabled")
        #expect(AnalyticsEvent.backupAlarmFired(snoozesBefore: 2).name == "backup_alarm_fired")
        #expect(AnalyticsEvent.backupAlarmCancelledByStop.name == "backup_alarm_cancelled_by_stop")
        // #119: 大きくした版
        #expect(AnalyticsEvent.backupLoudVariantGenerated(
            gainDbBucket: "12~20",
            durationBucket: "60s",
            source: .imported,
            durationMsBucket: "3_10s"
        ).name == "backup_loud_variant_generated")
        #expect(AnalyticsEvent.backupLoudVariantFailed(reason: .silentSource).name == "backup_loud_variant_failed")
        // #121: 音量案内
        #expect(AnalyticsEvent.volumeGuideOpened(from: .testRing).name == "volume_guide_opened")
        // #116: アップデート案内
        #expect(AnalyticsEvent.updatePromptShown(
            kind: .required, currentBuild: 9, targetBuild: 10
        ).name == "update_prompt_shown")
        #expect(AnalyticsEvent.updatePromptTapped(kind: .recommended).name == "update_prompt_tapped")
        #expect(AnalyticsEvent.updatePromptDismissed(kind: .recommended).name == "update_prompt_dismissed")
        // #111: 広告枠の機会
        #expect(AnalyticsEvent.adSlotEligible(
            slot: .bannerSounds, allowed: true, reason: .eligible, region: .standard
        ).name == "ad_slot_eligible")
        // #151: プレイリスト
        #expect(AnalyticsEvent.playlistCreated(
            trackCount: 3, totalSecondsBucket: "5_10min"
        ).name == "playlist_created")
        #expect(AnalyticsEvent.playlistSuggestionShown.name == "playlist_suggestion_shown")
        #expect(AnalyticsEvent.featureUnlockShown(
            feature: .playlist, trigger: .secondImport, firedBefore: true
        ).name == "feature_unlock_shown")
        #expect(AnalyticsEvent.featureUnlockAction(
            feature: .playlist, action: .later, trigger: .existingUser
        ).name == "feature_unlock_action")
        #expect(AnalyticsEvent.playlistApplyShown(
            source: .unlock, alarmCountBucket: .twoToThree
        ).name == "playlist_apply_shown")
        #expect(AnalyticsEvent.playlistApplyAction(
            action: .apply, selectedCount: 2
        ).name == "playlist_apply_action")
        #expect(AnalyticsEvent.playlistEmptyViewed(
            source: .library,
            hasOwnSounds: false
        ).name == "playlist_empty_viewed")
        #expect(AnalyticsEvent.playlistEdited().name == "playlist_edited")
        #expect(AnalyticsEvent.playlistRenderFailed(reason: .tooLong, isPlaylist: false, soundKind: .default).name == "playlist_render_failed")
        #expect(AnalyticsEvent.playlistRenderFallback.name == "playlist_render_fallback")
        #expect(AnalyticsEvent.playlistRescheduleFailed(
            reason: "schedule_failed"
        ).name == "playlist_reschedule_failed")
        // #163: 同期の作り直し
        #expect(AnalyticsEvent.alarmSyncRescheduled(
            trigger: .launch, changed: 2, missing: 1, forced: 0
        ).name == "alarm_sync_rescheduled")
        #expect(AnalyticsEvent.alarmSyncDeferred(
            trigger: .intent, count: 1
        ).name == "alarm_sync_deferred")
    }

    // MARK: alarm_created

    @Test
    func alarmCreatedProperties_whenCustomAndRepeating() {
        let props = AnalyticsEvent.alarmCreated(hasCustomSound: true, isRepeating: true, snoozeMinutes: 9).properties

        #expect(props.count == 8)
        #expect(props["has_custom_sound"] as? Bool == true)
        #expect(props["is_repeating"] as? Bool == true)
        #expect(props["snooze_minutes"] as? Int == 9)
        #expect(props["backup_minutes"] as? Int == 0)
        #expect(props["sound_mode"] as? String == "single")
        #expect(props["fade_in"] as? String == "off")
        #expect(props["time_suggestion_used"] as? Bool == false)
        #expect(props["carried_over"] as? Bool == false)
    }

    @Test
    func alarmCreatedProperties_withCarryOverAndSuggestion() {
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: false,
            isRepeating: false,
            snoozeMinutes: 9,
            timeSuggestionUsed: true,
            carriedOver: true
        ).properties
        #expect(props["time_suggestion_used"] as? Bool == true)
        #expect(props["carried_over"] as? Bool == true)
    }

    @Test
    func alarmCreatedProperties_withBackupMinutes() {
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: true,
            isRepeating: false,
            snoozeMinutes: 9,
            backupMinutes: 20
        ).properties

        #expect(props["backup_minutes"] as? Int == 20)
    }

    @Test
    func alarmCreatedProperties_whenPresetAndOneShot() {
        let props = AnalyticsEvent.alarmCreated(hasCustomSound: false, isRepeating: false, snoozeMinutes: 0).properties

        #expect(props["has_custom_sound"] as? Bool == false)
        #expect(props["is_repeating"] as? Bool == false)
        #expect(props["snooze_minutes"] as? Int == 0)
        #expect(props["backup_minutes"] as? Int == 0)
    }

    // MARK: custom_sound_imported

    @Test
    func customSoundImportedProperties_videoSource() {
        let props = AnalyticsEvent.customSoundImported(source: .video).properties

        #expect(props.count == 2)
        #expect(props["source"] as? String == "video")
        #expect(props["volume_notice_shown"] as? Bool == false)
    }

    @Test
    func customSoundImportedProperties_audioSource() {
        let props = AnalyticsEvent.customSoundImported(source: .audio).properties

        #expect(props.count == 2)
        #expect(props["source"] as? String == "audio")
        #expect(props["volume_notice_shown"] as? Bool == false)
    }

    @Test
    func soundAnalyzedProperties_areTyped() {
        let props = AnalyticsEvent.soundAnalyzed(
            contentKind: .cat,
            bpmBucket: "none",
            trigger: .backfill
        ).properties

        #expect(props.count == 3)
        #expect(props["content_kind"] as? String == "cat")
        #expect(props["bpm_bucket"] as? String == "none")
        #expect(props["trigger"] as? String == "backfill")
    }

    @Test
    func soundAnalyzedProperties_importIncludesSource() {
        let props = AnalyticsEvent.soundAnalyzed(
            contentKind: .singing,
            bpmBucket: "100-120",
            trigger: .imported,
            source: .audio
        ).properties

        #expect(props.count == 4)
        #expect(props["content_kind"] as? String == "singing")
        #expect(props["bpm_bucket"] as? String == "100-120")
        #expect(props["trigger"] as? String == "import")
        #expect(props["source"] as? String == "audio")
    }

    @Test
    func customSoundImportedProperties_shareMedia() {
        let props = AnalyticsEvent.customSoundImported(
            source: .share,
            shareMedia: .video
        ).properties
        #expect(props["source"] as? String == "share")
        #expect(props["share_media"] as? String == "video")
    }

    @Test
    func soundSourceRawValuesAreStable() {
        // PostHog 側のダッシュボード定義と一致することが前提
        #expect(SoundImportSource.video.rawValue == "video")
        #expect(SoundImportSource.audio.rawValue == "audio")
        #expect(SoundImportSource.share.rawValue == "share")
        #expect(SoundImportSource.existing.rawValue == "existing")
        #expect(SoundImportSource.musicLibrary.rawValue == "music_library")
    }

    // MARK: feature_unlock (#216)

    @Test
    func featureUnlockProperties_areTyped() {
        let shown = AnalyticsEvent.featureUnlockShown(
            feature: .playlist, trigger: .existingUser, firedBefore: true
        ).properties
        #expect(shown.count == 3)
        #expect(shown["feature"] as? String == "playlist")
        #expect(shown["trigger"] as? String == "existing_user")
        #expect(shown["fired_before"] as? Bool == true)

        let created = AnalyticsEvent.featureUnlockAction(
            feature: .playlist, action: .create, trigger: .secondImport
        ).properties
        #expect(created.count == 3)
        #expect(created["feature"] as? String == "playlist")
        #expect(created["action"] as? String == "create")
        #expect(created["trigger"] as? String == "second_import")

        let later = AnalyticsEvent.featureUnlockAction(
            feature: .playlist, action: .later, trigger: .existingUser
        ).properties
        #expect(later["action"] as? String == "later")
        #expect(later["trigger"] as? String == "existing_user")
    }

    @Test
    func playlistApplyProperties_areTyped() {
        let shown = AnalyticsEvent.playlistApplyShown(
            source: .suggestion,
            alarmCountBucket: .fourToNine
        ).properties
        #expect(shown.count == 2)
        #expect(shown["source"] as? String == "suggestion")
        #expect(shown["alarm_count_bucket"] as? String == "4-9")

        let applied = AnalyticsEvent.playlistApplyAction(
            action: .apply,
            selectedCount: 3
        ).properties
        #expect(applied.count == 2)
        #expect(applied["action"] as? String == "apply")
        #expect(applied["selected_count"] as? Int == 3)
    }

    @Test
    func playlistCreatedSourceIncludesUnlock() {
        #expect(PlaylistSource.unlock.rawValue == "unlock")
        #expect(PlaylistSource.allCases.contains(.unlock))
    }

    // MARK: permission_banner (#230)

    @Test
    func permissionBannerProperties_areTyped() {
        let shown = AnalyticsEvent.permissionBannerShown(status: .denied).properties
        #expect(shown.count == 1)
        #expect(shown["status"] as? String == "denied")

        let tapped = AnalyticsEvent.permissionBannerTapped(
            status: .notDetermined
        ).properties
        #expect(tapped["status"] as? String == "not_determined")
        #expect(tapped["step"] == nil)
        // 一覧の1行からの操作が既定（#383）
        #expect(tapped["origin"] as? String == "list_banner")

        let sheet = AnalyticsEvent.permissionBannerTapped(
            status: .denied,
            step: .sheetShown
        ).properties
        #expect(sheet["step"] as? String == "sheet_shown")
        #expect(sheet["origin"] as? String == "list_banner")

        let settings = AnalyticsEvent.permissionBannerTapped(
            status: .denied,
            step: .settingsOpened,
            origin: .afterSave
        ).properties
        #expect(settings["step"] as? String == "settings_opened")
        #expect(settings["origin"] as? String == "after_save")

        let afterSaveSheet = AnalyticsEvent.permissionBannerTapped(
            status: .denied,
            step: .sheetShown,
            origin: .afterSave
        ).properties
        #expect(afterSaveSheet["step"] as? String == "sheet_shown")
        #expect(afterSaveSheet["origin"] as? String == "after_save")
    }

    // MARK: sound import landing (#246 / #392)

    @Test
    func soundImportLandedProperties() {
        let props = AnalyticsEvent.soundImportLanded(
            source: .share,
            destination: .addAlarm
        ).properties
        #expect(props.count == 2)
        #expect(props["source"] as? String == "share")
        #expect(props["destination"] as? String == "add_alarm")

        let library = AnalyticsEvent.soundImportLanded(
            source: .video,
            destination: .library
        ).properties
        #expect(library["source"] as? String == "video")
        #expect(library["destination"] as? String == "library")

        for source in [
            SoundImportSource.audio,
            .musicLibrary
        ] {
            let value = AnalyticsEvent.soundImportLanded(
                source: source,
                destination: .addAlarm
            ).properties["source"] as? String
            #expect(value == source.rawValue)
        }
    }

    @Test
    func soundThumbnailChangedProperties() {
        let event = AnalyticsEvent.soundThumbnailChanged(
            source: .frame,
            soundKind: .video
        )
        #expect(event.name == "sound_thumbnail_changed")
        #expect(event.properties.count == 2)
        #expect(event.properties["source"] as? String == "frame")
        #expect(event.properties["sound_kind"] as? String == "video")

        for source in ThumbnailChangeSource.allCases {
            for kind in ThumbnailSoundKind.allCases {
                let value = AnalyticsEvent.soundThumbnailChanged(
                    source: source,
                    soundKind: kind
                )
                #expect(value.properties["source"] as? String == source.rawValue)
                #expect(value.properties["sound_kind"] as? String == kind.rawValue)
            }
        }
    }

    // MARK: alarm history (#241)

    @Test
    func alarmToggledMergesCommonHistory() {
        let context = AlarmEventContext(
            alarmUID: "uid",
            alarmTime: "07:30",
            repeatDays: "1,2",
            localTime: "10:05",
            localWeekday: 4,
            tzOffsetMin: 540,
            list: AlarmListSnapshot(onTimes: ["07:30"], offTimes: [])
        )
        let props = AnalyticsEvent.alarmToggled(
            enabled: true,
            daysSinceCreated: 3,
            context: context
        ).properties
        #expect(props["enabled"] as? Bool == true)
        #expect(props["days_since_created"] as? Int == 3)
        #expect(props["alarm_uid"] as? String == "uid")
        #expect(props["list_on_count"] as? Int == 1)
        #expect(props["history_schema"] as? Int == 1)
    }

    @Test
    func alarmCreatedMergesSuggestionAndSaveTime() {
        var context = AlarmEventContext(
            alarmUID: "uid",
            alarmTime: "07:30",
            repeatDays: "",
            localTime: "10:05",
            localWeekday: 4,
            tzOffsetMin: 540
        )
        context.suggestionIndex = 1
        context.secondsToSave = 12
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: false,
            isRepeating: false,
            snoozeMinutes: 9,
            context: context
        ).properties
        #expect(props["suggestion_index"] as? Int == 1)
        #expect(props["seconds_to_save"] as? Int == 12)
        #expect(props["alarm_uid"] as? String == "uid")
    }

    // MARK: empty quick alarm (#231)

    @Test
    func emptyQuickAlarmSourceIsStable() {
        #expect(AlarmCreatedSource.emptyQuick.rawValue == "empty_quick")
        #expect(AlarmCreatedSource.shareCard.rawValue == "share_card")
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: false,
            isRepeating: false,
            snoozeMinutes: 9,
            source: .emptyQuick
        ).properties
        #expect(props["source"] as? String == "empty_quick")
    }

    @Test
    func stackOfferAlarmCreatedCarriesBatch() {
        let batchID = UUID()
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: false,
            isRepeating: false,
            snoozeMinutes: 9,
            source: .stackOffer,
            batchID: batchID,
            batchIndex: 2
        ).properties
        #expect(props["source"] as? String == "stack_offer")
        #expect(props["batch_id"] as? String == batchID.uuidString)
        #expect(props["batch_index"] as? Int == 2)
    }

    @Test
    func stackOfferEventsCarryIntervalAndCount() {
        let shown = AnalyticsEvent.stackOfferShown(interval: 5, count: 2).properties
        #expect(shown["interval"] as? Int == 5)
        #expect(shown["count"] as? Int == 2)
        #expect(AnalyticsEvent.stackOfferAccepted(interval: 5, count: 2).properties["interval"] as? Int == 5)
        #expect(AnalyticsEvent.stackOfferUndone(interval: 5, count: 2).properties["count"] as? Int == 2)
    }

    // MARK: test_ring_scheduled / test_ring_stopped (#109)

    @Test
    func testRingScheduledProperties_kindOwn() {
        let props = AnalyticsEvent.testRingScheduled(kind: .own).properties

        #expect(props.count == 2)
        #expect(props["kind"] as? String == "own")
        #expect(props["has_backup"] as? Bool == false)
    }

    @Test
    func testRingScheduledProperties_kindBackup() {
        let props = AnalyticsEvent.testRingScheduled(kind: .backup, hasBackup: true).properties

        #expect(props["kind"] as? String == "backup")
        #expect(props["has_backup"] as? Bool == true)
    }

    @Test
    func testRingStoppedProperties_hour() {
        let props = AnalyticsEvent.testRingStopped(hour: 6).properties

        #expect(props.count == 1)
        #expect(props["hour"] as? Int == 6)
    }

    // MARK: test_ring_alerted (#310)

    @Test
    func testRingAlertedProperties_kindWaitAndRendered() {
        let props = AnalyticsEvent.testRingAlerted(
            kind: .backup,
            waitBucket: .sevenToFifteen,
            rendered: true
        ).properties

        #expect(props.count == 3)
        #expect(props["kind"] as? String == "backup")
        #expect(props["wait_bucket"] as? String == "7-15")
        #expect(props["rendered"] as? Bool == true)
    }

    // MARK: test_ring_failed (#150)

    @Test
    func testRingFailedProperties_reasonAndKind() {
        let props = AnalyticsEvent.testRingFailed(reason: .denied, kind: .backup).properties

        #expect(props.count == 2)
        #expect(props["reason"] as? String == "denied")
        #expect(props["kind"] as? String == "backup")
    }

    @Test
    func testRingFailedProperties_allReasonIdentifiers() {
        #expect(AnalyticsEvent.testRingFailed(reason: .notAuthorized, kind: .own).properties["reason"] as? String == "not_authorized")
        #expect(AnalyticsEvent.testRingFailed(reason: .scheduleError, kind: .own).properties["reason"] as? String == "schedule_error")
        #expect(AnalyticsEvent.testRingFailed(reason: .simulator, kind: .own).properties["reason"] as? String == "simulator")
    }

    // MARK: 最終アラーム (#110)

    @Test
    func backupAlarmEnabledProperties_minutes() {
        let props = AnalyticsEvent.backupAlarmEnabled(minutes: 15).properties
        #expect(props.count == 1)
        #expect(props["minutes"] as? Int == 15)
    }

    @Test
    func backupAlarmDisabledProperties_minutes() {
        let props = AnalyticsEvent.backupAlarmDisabled(minutes: 30).properties
        #expect(props["minutes"] as? Int == 30)
    }

    @Test
    func backupAlarmFiredProperties_snoozesBefore() {
        let props = AnalyticsEvent.backupAlarmFired(snoozesBefore: 2).properties
        #expect(props.count == 1)
        #expect(props["snoozes_before"] as? Int == 2)
    }

    @Test
    func backupAlarmFiredProperties_nilSnoozesIsOmitted() {
        let props = AnalyticsEvent.backupAlarmFired(snoozesBefore: nil).properties
        #expect(props.isEmpty)
    }

    @Test
    func backupAlarmCancelledProperties_areEmpty() {
        #expect(AnalyticsEvent.backupAlarmCancelledByStop.properties.isEmpty)
    }

    // MARK: update_prompt (#116)

    @Test
    func updatePromptShownProperties() {
        let props = AnalyticsEvent.updatePromptShown(
            kind: .required,
            currentBuild: 9,
            targetBuild: 10
        ).properties

        #expect(props.count == 3)
        #expect(props["kind"] as? String == "required")
        #expect(props["current_build"] as? Int == 9)
        #expect(props["target_build"] as? Int == 10)
    }

    @Test
    func updatePromptTappedProperties() {
        let props = AnalyticsEvent.updatePromptTapped(kind: .recommended).properties
        #expect(props.count == 1)
        #expect(props["kind"] as? String == "recommended")
    }

    @Test
    func updatePromptDismissedProperties() {
        let props = AnalyticsEvent.updatePromptDismissed(kind: .recommended).properties
        #expect(props.count == 1)
        #expect(props["kind"] as? String == "recommended")
    }

    // MARK: backup_loud_variant (#119)

    @Test
    func backupLoudVariantGeneratedProperties() {
        let props = AnalyticsEvent.backupLoudVariantGenerated(
            gainDbBucket: "12~20",
            durationBucket: "60s",
            source: .imported,
            durationMsBucket: "1_3s"
        ).properties

        #expect(props.count == 4)
        #expect(props["gain_db_bucket"] as? String == "12~20")
        #expect(props["duration_bucket"] as? String == "60s")
        #expect(props["source"] as? String == "imported")
        #expect(props["duration_ms_bucket"] as? String == "1_3s")
    }

    @Test
    func backupLoudVariantGeneratedProperties_outputLufsBucket() {
        let props = AnalyticsEvent.backupLoudVariantGenerated(
            gainDbBucket: "12~20",
            durationBucket: "60s",
            source: .imported,
            outputLufsBucket: ">=-9",
            durationMsBucket: "under_500ms"
        ).properties

        #expect(props.count == 5)
        #expect(props["output_lufs_bucket"] as? String == ">=-9")
        #expect(props["duration_ms_bucket"] as? String == "under_500ms")
    }

    @Test
    func customSoundImportedProperties_volumeNotice() {
        let props = AnalyticsEvent.customSoundImported(
            source: .audio,
            volumeNoticeShown: true
        ).properties
        #expect(props["volume_notice_shown"] as? Bool == true)
    }

    @Test
    func shareCardIngestedProperties() {
        let props = AnalyticsEvent.shareCardIngested(delayBucket: "1_5min").properties
        #expect(props.count == 1)
        #expect(props["delay_bucket"] as? String == "1_5min")
    }

    @Test
    func customSoundImportedProperties_processingMillisecondsBucket() {
        let props = AnalyticsEvent.customSoundImported(
            source: .video,
            processingMsBucket: "1_3s"
        ).properties

        #expect(props["processing_ms_bucket"] as? String == "1_3s")
    }

    @Test
    func customSoundImportedProperties_lufsBucket() {
        let props = AnalyticsEvent.customSoundImported(
            source: .audio,
            lufsBucket: "-14~-20"
        ).properties

        #expect(props["lufs_bucket"] as? String == "-14~-20")
    }

    @Test
    func backupLoudVariantFailedProperties() {
        let props = AnalyticsEvent.backupLoudVariantFailed(reason: .silentSource).properties
        #expect(props.count == 1)
        #expect(props["reason"] as? String == "silent_source")
    }

    // MARK: volume_guide_opened (#121)

    @Test
    func volumeGuideOpenedProperties() {
        let props = AnalyticsEvent.volumeGuideOpened(from: .testRing).properties
        #expect(props.count == 1)
        #expect(props["from"] as? String == "test_ring")
    }

    // MARK: backup_alarm_stopped / sound_selected (#124)

    @Test
    func backupAlarmStoppedProperties() {
        let props = AnalyticsEvent.backupAlarmStopped(
            minutes: 15,
            snoozesBefore: 2,
            hour: 7
        ).properties

        #expect(props.count == 3)
        #expect(props["minutes"] as? Int == 15)
        #expect(props["snoozes_before"] as? Int == 2)
        #expect(props["hour"] as? Int == 7)
    }

    @Test
    func backupAlarmStoppedProperties_nilSnoozesIsOmitted() {
        let props = AnalyticsEvent.backupAlarmStopped(
            minutes: 30,
            snoozesBefore: nil,
            hour: 6
        ).properties

        #expect(props["minutes"] as? Int == 30)
        #expect(props["hour"] as? Int == 6)
        #expect(props["snoozes_before"] == nil)
    }

    @Test
    func soundSelectedProperties() {
        let props = AnalyticsEvent.soundSelected(kind: .preset, rankBucket: "4-10").properties
        #expect(props.count == 2)
        #expect(props["kind"] as? String == "preset")
        #expect(props["rank_bucket"] as? String == "4-10")
    }

    @Test
    func controlOpenedProperties_includeKind() {
        let list = AnalyticsEvent.controlOpened(kind: .list).properties
        let add = AnalyticsEvent.controlOpened(kind: .add).properties
        #expect(list["kind"] as? String == "list")
        #expect(add["kind"] as? String == "add")
    }

    // MARK: ad_slot_eligible (#111)

    @Test
    func adSlotEligibleProperties() {
        let props = AnalyticsEvent.adSlotEligible(
            slot: .bannerImport,
            allowed: false,
            reason: .quietHours,
            region: .limitedOnly
        ).properties

        #expect(props.count == 4)
        #expect(props["slot"] as? String == "banner_import")
        #expect(props["allowed"] as? Bool == false)
        #expect(props["reason"] as? String == "quiet_hours")
        #expect(props["region"] as? String == "limited")
    }

    @Test
    func adSlotEligibleProperties_interstitial() {
        let props = AnalyticsEvent.adSlotEligible(
            slot: .interstitialImportSaved,
            allowed: true,
            reason: .eligible,
            region: .standard
        ).properties

        #expect(props["slot"] as? String == "interstitial_import_saved")
        #expect(props["allowed"] as? Bool == true)
        #expect(props["reason"] as? String == "eligible")
        #expect(props["region"] as? String == "standard")
    }

    // MARK: sound_preview_played

    @Test
    func soundPreviewPlayedProperties_includeSource() {
        for source in SoundPreviewSource.allCases {
            let props = AnalyticsEvent.soundPreviewPlayed(source: source).properties
            #expect(props["source"] as? String == source.rawValue)
        }
    }

    @Test
    func alarmSkipSetProperties_includeScopeDaysAlarmCount() {
        let props = AnalyticsEvent.alarmSkipSet(scope: .range, days: 3, alarmCount: 2).properties
        #expect(props["scope"] as? String == "range")
        #expect(props["days"] as? Int == 3)
        #expect(props["alarm_count"] as? Int == 2)
    }

    @Test
    func holidaySkipToggledProperties_includeEnabled() {
        #expect(AnalyticsEvent.holidaySkipToggled(enabled: true).properties["enabled"] as? Bool == true)
    }

    @Test
    func alarmSkipUndoneAndHolidayOverride_haveNoProperties() {
        #expect(AnalyticsEvent.alarmSkipUndone.properties.isEmpty)
        #expect(AnalyticsEvent.holidayRingOverride.properties.isEmpty)
    }

    // MARK: 全ケース網羅 (コンパイル時の網羅性も兼ねる)

    @Test
    func everyEventProducesNonEmptyName() {
        let events: [AnalyticsEvent] = [
            .alarmCreated(hasCustomSound: true, isRepeating: true, snoozeMinutes: 0),
            .customSoundImported(source: .video),
            .customSoundImported(source: .audio),
            .soundAnalyzed(contentKind: .cat, bpmBucket: "none", trigger: .backfill),
            .stackOfferShown(interval: 5, count: 2),
            .stackOfferAccepted(interval: 5, count: 2),
            .stackOfferUndone(interval: 5, count: 2),
            .soundPreviewPlayed(source: .selectTap),
            .alarmSkipSet(scope: .day, days: 1, alarmCount: 1),
            .alarmSkipUndone,
            .skipAllSet(preset: "7d", alarmCount: 2),
            .skipAllSheetOpened,
            .skipAllUndone,
            .holidaySkipToggled(enabled: false),
            .holidayRingOverride,
            .alarmEdited(hasCustomSound: true, isRepeating: true, snoozeMinutes: 0),
            .alarmDeleted,
            .alarmPermission(status: .authorized),
            .videoImportStarted(source: .photoLibrary),
            .videoImportFailed(reason: .unknown),
            .alarmDuplicated,
            .soundPickerRecentUsed,
            .adSlotEligible(slot: .bannerSounds, allowed: true, reason: .eligible, region: .standard),
            .playlistCreated(trackCount: 2, totalSecondsBucket: "1_5min"),
            .playlistSuggestionShown,
            .playlistEmptyViewed(source: .library, hasOwnSounds: false),
            .playlistEdited(),
            .playlistRenderFailed(reason: .renderFailed, isPlaylist: true, soundKind: .custom),
            .playlistRenderFallback,
            .playlistRescheduleFailed(reason: "schedule_failed"),
            .alarmSyncRescheduled(trigger: .foreground, changed: 1, missing: 0, forced: 0),
            .alarmSyncDeferred(trigger: .foreground, count: 1),
            .alarmOrphanCancelled(trigger: .launch, count: 1),
            .alarmFired(wasAppForeground: true, hour: 8, isRepeating: false, detection: "observer"),
            .alarmStopped(hour: 8),
            .alarmSnoozed(from: "observer"),
            .bedsideEntered(layout: "digital_large", theme: "white", hour: 23, entry: .settings),
            .settingsOpened,
            .supportContactOpened(method: .web, diagnosticsAttached: false),
            .musicLibraryUnavailable,
            .alarmEditorMoreOpened,
            .controlOpened(kind: .list),
            .reviewLinkOpened,
            .bedsideExited(durationBucket: "1_5min", exitMethod: "exit_button"),
            .bedsideSettingChanged(setting: .layout, value: .string("minimal")),
            .bedsideSettingChanged(setting: .brightness, value: .number(0.8)),
            .bedsideSettingChanged(setting: .seconds, value: .bool(true)),
        ]

        for event in events {
            #expect(!event.name.isEmpty, "Event name should not be empty for \(event)")
        }
    }

    // MARK: alarm_edited

    @Test
    func alarmEditedProperties_matchAlarmCreatedShape() {
        // alarm_created と共通の props + was_enabled（#124）。
        // 時刻の候補と引き継ぎは新規作成だけの計測（#206）。
        let edited = AnalyticsEvent.alarmEdited(hasCustomSound: true, isRepeating: false, snoozeMinutes: 9).properties
        let created = AnalyticsEvent.alarmCreated(hasCustomSound: true, isRepeating: false, snoozeMinutes: 9).properties

        #expect(edited.count == 9)
        #expect(
            Set(edited.keys).subtracting(["was_enabled", "sound_changed", "via"])
                == Set(created.keys).subtracting(["time_suggestion_used", "carried_over"])
        )
        #expect(edited["has_custom_sound"] as? Bool == true)
        #expect(edited["is_repeating"] as? Bool == false)
        #expect(edited["snooze_minutes"] as? Int == 9)
        #expect(edited["backup_minutes"] as? Int == 0)
        #expect(edited["was_enabled"] as? Bool == true)
        #expect(edited["sound_changed"] as? Bool == false)
        #expect(edited["via"] as? String == "editor")
    }

    @Test
    func alarmEditedProperties_soundChanged() {
        let props = AnalyticsEvent.alarmEdited(
            hasCustomSound: true,
            isRepeating: false,
            snoozeMinutes: 9,
            soundChanged: true,
            via: .playlistApply
        ).properties

        #expect(props["sound_changed"] as? Bool == true)
        #expect(props["via"] as? String == "playlist_apply")
    }

    @Test
    func alarmEditedProperties_wasDisabledBeforeEdit() {
        let props = AnalyticsEvent.alarmEdited(
            hasCustomSound: false,
            isRepeating: false,
            snoozeMinutes: 9,
            backupMinutes: 15,
            wasEnabled: false
        ).properties

        #expect(props["was_enabled"] as? Bool == false)
        #expect(props["backup_minutes"] as? Int == 15)
    }

    @Test
    func alarmEditedProperties_presetOneShot() {
        let props = AnalyticsEvent.alarmEdited(hasCustomSound: false, isRepeating: false, snoozeMinutes: 0).properties
        #expect(props["has_custom_sound"] as? Bool == false)
        #expect(props["is_repeating"] as? Bool == false)
    }

    // MARK: alarm_deleted

    @Test
    func alarmDeletedProperties_areEmpty() {
        #expect(AnalyticsEvent.alarmDeleted.properties.isEmpty)
    }

    // MARK: alarm_permission

    @Test
    func alarmPermissionProperties_carryStableStatus() {
        #expect(AnalyticsEvent.alarmPermission(status: .authorized).properties["status"] as? String == "authorized")
        #expect(AnalyticsEvent.alarmPermission(status: .denied).properties["status"] as? String == "denied")
        #expect(AnalyticsEvent.alarmPermission(status: .notDetermined).properties["status"] as? String == "not_determined")
        #expect(AnalyticsEvent.alarmPermission(status: .requestFailed).properties["status"] as? String == "request_failed")
        #expect(AnalyticsEvent.alarmPermission(status: .unknown).properties["status"] as? String == "unknown")
    }

    @Test
    func alarmPermissionStatusRawValuesAreStable() {
        // PostHog ダッシュボード定義と一致すること
        #expect(AlarmPermissionStatus.authorized.rawValue == "authorized")
        #expect(AlarmPermissionStatus.denied.rawValue == "denied")
        #expect(AlarmPermissionStatus.notDetermined.rawValue == "not_determined")
        #expect(AlarmPermissionStatus.requestFailed.rawValue == "request_failed")
        #expect(AlarmPermissionStatus.unknown.rawValue == "unknown")
    }

    // MARK: video_import_started

    @Test
    func videoImportStartedProperties_containsSource() {
        let photoProps = AnalyticsEvent.videoImportStarted(source: .photoLibrary).properties
        #expect(photoProps["source"] as? String == "photo_library")

        let fileProps = AnalyticsEvent.videoImportStarted(source: .file).properties
        #expect(fileProps["source"] as? String == "file")
    }

    // MARK: video_import_failed

    @Test
    func videoImportFailedProperties_carryStableReason() {
        let props = AnalyticsEvent.videoImportFailed(reason: .exportFailed).properties
        #expect(props.count == 1)
        #expect(props["reason"] as? String == "export_failed")
    }

    // MARK: alarm_duplicated

    @Test
    func alarmDuplicatedProperties_areEmpty() {
        #expect(AnalyticsEvent.alarmDuplicated.properties.isEmpty)
    }

    // MARK: sound_picker_recent_used

    @Test
    func soundPickerRecentUsedProperties_areEmpty() {
        #expect(AnalyticsEvent.soundPickerRecentUsed.properties.isEmpty)
    }

    @Test
    func videoImportFailureReasonRawValuesAreStable() {
        #expect(VideoImportFailureReason.noAudioTrack.rawValue == "no_audio_track")
        #expect(VideoImportFailureReason.exportSessionFailed.rawValue == "export_session_failed")
        #expect(VideoImportFailureReason.exportFailed.rawValue == "export_failed")
        #expect(VideoImportFailureReason.converterSetupFailed.rawValue == "converter_setup_failed")
        #expect(VideoImportFailureReason.conversionFailed.rawValue == "conversion_failed")
        #expect(VideoImportFailureReason.unknown.rawValue == "unknown")
    }

    // MARK: bedside_entered

    @Test
    func bedsideEnteredProperties_carryLayoutThemeHour() {
        let props = AnalyticsEvent.bedsideEntered(layout: "digital_large", theme: "amber", hour: 23, entry: .settings).properties

        #expect(props.count == 4)
        #expect(props["layout"] as? String == "digital_large")
        #expect(props["theme"] as? String == "amber")
        #expect(props["hour"] as? Int == 23)
        #expect(props["entry"] as? String == "settings")
    }

    @Test
    func bedsideEnteredProperties_midnightHour() {
        let props = AnalyticsEvent.bedsideEntered(layout: "minimal", theme: "white", hour: 0, entry: .settings).properties
        #expect(props["hour"] as? Int == 0)
    }

    // MARK: bedside_exited

    @Test
    func bedsideExitedProperties_carryBucketAndMethod() {
        let props = AnalyticsEvent.bedsideExited(durationBucket: "under_1min", exitMethod: "exit_button").properties

        #expect(props.count == 2)
        #expect(props["duration_bucket"] as? String == "under_1min")
        #expect(props["exit_method"] as? String == "exit_button")
    }

    @Test
    func bedsideExitedProperties_longPressMethod() {
        let props = AnalyticsEvent.bedsideExited(durationBucket: "over_2h", exitMethod: "long_press").properties
        #expect(props["exit_method"] as? String == "long_press")
    }

    @Test
    func bedsideExitedProperties_backgroundedMethod() {
        // #71: バックグラウンド化による退出（exit_button / long_press と区別）
        let props = AnalyticsEvent.bedsideExited(durationBucket: "under_1min", exitMethod: "backgrounded").properties
        #expect(props["exit_method"] as? String == "backgrounded")
    }

    @Test
    func bedsideExitMethodRawValuesAreStable() {
        #expect(BedsideExitMethod.exitButton.rawValue == "exit_button")
        #expect(BedsideExitMethod.longPress.rawValue == "long_press")
        #expect(BedsideExitMethod.backgrounded.rawValue == "backgrounded")
    }

    // MARK: bedside_setting_changed

    @Test
    func bedsideSettingChangedProperties_stringValue() {
        let props = AnalyticsEvent.bedsideSettingChanged(setting: .layout, value: .string("flip_clock")).properties

        #expect(props.count == 2)
        #expect(props["setting"] as? String == "layout")
        #expect(props["value"] as? String == "flip_clock")
    }

    @Test
    func bedsideSettingChangedProperties_numberValue() {
        let props = AnalyticsEvent.bedsideSettingChanged(setting: .brightness, value: .number(0.6)).properties

        #expect(props["setting"] as? String == "brightness")
        let value = props["value"] as? Double
        #expect(value != nil)
        // 浮動小数点は許容誤差で比較（#61）
        if let value {
            #expect(abs(value - 0.6) < 0.0001)
        }
    }

    @Test
    func bedsideSettingChangedProperties_boolValue() {
        let props = AnalyticsEvent.bedsideSettingChanged(setting: .seconds, value: .bool(true)).properties
        #expect(props["setting"] as? String == "seconds")
        #expect(props["value"] as? Bool == true)
    }

    @Test
    func bedsideSettingRawValuesAreStable() {
        // PostHog ダッシュボード定義と一致すること
        #expect(BedsideSetting.layout.rawValue == "layout")
        #expect(BedsideSetting.theme.rawValue == "theme")
        #expect(BedsideSetting.brightness.rawValue == "brightness")
        #expect(BedsideSetting.fontScale.rawValue == "font_scale")
        #expect(BedsideSetting.elements.rawValue == "elements")
        #expect(BedsideSetting.seconds.rawValue == "seconds")
    }
}

    // MARK: alarm_fired

    @Test
    func alarmFiredProperties_foregroundRepeatingObserver() {
        let props = AnalyticsEvent.alarmFired(wasAppForeground: true, hour: 14, isRepeating: true, detection: "observer").properties
        #expect(props.count == 5)
        #expect(props["was_app_foreground"] as? Bool == true)
        #expect(props["hour"] as? Int == 14)
        #expect(props["is_repeating"] as? Bool == true)
        #expect(props["detection"] as? String == "observer")
        #expect(props["sound_mode"] as? String == "single")
    }

    @Test
    func alarmFiredProperties_backgroundOneShotReconcile() {
        let props = AnalyticsEvent.alarmFired(wasAppForeground: false, hour: 7, isRepeating: false, detection: "reconcile").properties
        #expect(props["was_app_foreground"] as? Bool == false)
        #expect(props["hour"] as? Int == 7)
        #expect(props["is_repeating"] as? Bool == false)
        #expect(props["detection"] as? String == "reconcile")
    }

    // MARK: alarm_stopped

    @Test
    func alarmStoppedProperties_hasHour() {
        let props = AnalyticsEvent.alarmStopped(hour: 7).properties
        #expect(props.count == 2)
        #expect(props["hour"] as? Int == 7)
        #expect(props["sound_mode"] as? String == "single")
    }

    @Test
    func alarmStoppedProperties_midnight() {
        let props = AnalyticsEvent.alarmStopped(hour: 0).properties
        #expect(props["hour"] as? Int == 0)
    }

    // MARK: playlist (#151)

    @Test
    func skipAllSheetOpenedProperties() {
        #expect(AnalyticsEvent.skipAllSheetOpened.properties.isEmpty)
    }

    @Test
    func skipAllSetProperties() {
        let props = AnalyticsEvent.skipAllSet(preset: "custom", alarmCount: 4).properties
        #expect(props["preset"] as? String == "custom")
        #expect(props["alarm_count"] as? Int == 4)
    }

    @Test
    func playlistCreatedProperties() {
        let props = AnalyticsEvent.playlistCreated(
            trackCount: 4,
            totalSecondsBucket: "5_10min",
            playOrder: .shuffle,
            transition: .crossfade,
            source: .soundChoice
        ).properties
        #expect(props.count == 5)
        #expect(props["track_count"] as? Int == 4)
        #expect(props["total_seconds_bucket"] as? String == "5_10min")
        #expect(props["play_order"] as? String == "shuffle")
        #expect(props["transition"] as? String == "crossfade")
        #expect(props["source"] as? String == "sound_choice")
    }

    @Test
    func playlistCreatedFromSuggestionHasSource() {
        let props = AnalyticsEvent.playlistCreated(
            trackCount: 3,
            totalSecondsBucket: "1_5min",
            playOrder: .oneRandom,
            source: .suggestion
        ).properties
        #expect(props["source"] as? String == "suggestion")
    }

    @Test
    func playlistEmptyViewedProperties() {
        let props = AnalyticsEvent.playlistEmptyViewed(
            source: .library,
            hasOwnSounds: false
        ).properties
        #expect(props.count == 2)
        #expect(props["source"] as? String == "library")
        #expect(props["has_own_sounds"] as? Bool == false)
    }

    @Test
    func playlistEditedProperties() {
        let props = AnalyticsEvent.playlistEdited(
            playOrder: .oneRandom,
            transition: .long
        ).properties
        #expect(props.count == 2)
        #expect(props["play_order"] as? String == "one_random")
        #expect(props["transition"] as? String == "long")
    }

    @Test
    func playlistRenderFailedProperties() {
        let props = AnalyticsEvent.playlistRenderFailed(
            reason: .tooLong,
            isPlaylist: false,
            soundKind: .custom
        ).properties
        #expect(props.count == 3)
        #expect(props["reason"] as? String == "too_long")
        #expect(props["is_playlist"] as? Bool == false)
        #expect(props["sound_kind"] as? String == "custom")
    }

    @Test
    func alarmSyncRescheduledProperties_includeTriggerAndReasonCounts() {
        let props = AnalyticsEvent.alarmSyncRescheduled(
            trigger: .playlist,
            changed: 3,
            missing: 2,
            forced: 1
        ).properties
        #expect(props.count == 4)
        #expect(props["trigger"] as? String == "playlist")
        #expect(props["changed_count"] as? Int == 3)
        #expect(props["missing_count"] as? Int == 2)
        #expect(props["forced_count"] as? Int == 1)
    }

    @Test
    func alarmSyncDeferredProperties_includeTriggerAndCount() {
        let props = AnalyticsEvent.alarmSyncDeferred(
            trigger: .intent,
            count: 2
        ).properties
        #expect(props.count == 2)
        #expect(props["trigger"] as? String == "intent")
        #expect(props["count"] as? Int == 2)
    }

    @Test
    func alarmOrphanCancelled_nameAndProperties() {
        let event = AnalyticsEvent.alarmOrphanCancelled(trigger: .launch, count: 3)
        #expect(event.name == "alarm_orphan_cancelled")
        #expect(event.properties.count == 2)
        #expect(event.properties["trigger"] as? String == "launch")
        #expect(event.properties["count"] as? Int == 3)
    }

    @Test
    func libraryOpened_nameAndProperties() {
        let event = AnalyticsEvent.libraryOpened(
            via: .tab,
            ownSoundsBucket: "2-4",
            hasPlaylists: true
        )
        #expect(event.name == "library_opened")
        #expect(event.properties.count == 3)
        #expect(event.properties["via"] as? String == "tab")
        #expect(event.properties["own_sounds_bucket"] as? String == "2-4")
        #expect(event.properties["has_playlists"] as? Bool == true)

        let auto = AnalyticsEvent.libraryOpened(
            via: .auto,
            ownSoundsBucket: "0",
            hasPlaylists: false
        )
        #expect(auto.properties["via"] as? String == "auto")
        #expect(auto.properties["own_sounds_bucket"] as? String == "0")
        #expect(auto.properties["has_playlists"] as? Bool == false)
    }

    @Test
    func playlistRescheduleFailedProperties() {
        let props = AnalyticsEvent.playlistRescheduleFailed(
            reason: "schedule_failed"
        ).properties
        #expect(props.count == 1)
        #expect(props["reason"] as? String == "schedule_failed")
    }

    @Test
    func alarmCreatedProperties_playlist() {
        let props = AnalyticsEvent.alarmCreated(
            hasCustomSound: false,
            isRepeating: true,
            snoozeMinutes: 9,
            soundMode: .playlistShuffle,
            fadeIn: .thirty
        ).properties
        #expect(props["sound_mode"] as? String == "playlist_shuffle")
        #expect(props["fade_in"] as? String == "30")
    }

    // MARK: alarm_snoozed

    @Test
    func alarmSnoozedProperties_fromObserver() {
        let props = AnalyticsEvent.alarmSnoozed(from: "observer").properties
        #expect(props.count == 1)
        #expect(props["from"] as? String == "observer")
    }

    @Test
    func alarmSnoozedProperties_fromReconcile() {
        let props = AnalyticsEvent.alarmSnoozed(from: "reconcile").properties
        #expect(props["from"] as? String == "reconcile")
    }

// MARK: - AnalyticsServiceCaptureTests

/// AnalyticsService.capture がバックエンドに正しいイベント名・プロパティを渡すことを検証する。
/// モックバックエンドを注入し、PostHog SDK には一切依存しない。
struct AnalyticsServiceCaptureTests {

    @Test
    func captureForwardsEventNameAndStructuredProperties() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmCreated(hasCustomSound: true, isRepeating: false, snoozeMinutes: 0))

        #expect(mock.captureCount == 1)
        let captured = mock.captures[0]
        #expect(captured.event == "alarm_created")
        #expect(captured.properties?["has_custom_sound"] as? Bool == true)
        #expect(captured.properties?["is_repeating"] as? Bool == false)
    }

    @Test
    func captureForwardsExplicitTimestamp() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)

        service.capture(.alarmDeleted, timestamp: timestamp)

        #expect(mock.captures[0].timestamp == timestamp)
    }

    @Test
    @MainActor
    func adReporting_bannerSoundsSendsAdSlotEligible() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)
        let decision = AdDecision(
            allowed: false,
            reason: .versionUnavailable,
            region: .limitedOnly
        )

        AdReporting.report(slot: .bannerSounds, decision: decision, analytics: service)

        #expect(mock.captures.count == 1)
        #expect(mock.captures[0].event == "ad_slot_eligible")
        #expect(mock.captures[0].properties?["slot"] as? String == "banner_sounds")
        #expect(mock.captures[0].properties?["allowed"] as? Bool == false)
        #expect(mock.captures[0].properties?["reason"] as? String == "version_unavailable")
        #expect(mock.captures[0].properties?["region"] as? String == "limited")
    }

    @Test
    func captureMergesExtraPropertiesOverridingExistingKeys() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        // 同名キーは追加プロパティ側で上書きされるべき
        service.capture(
            .alarmCreated(hasCustomSound: false, isRepeating: false, snoozeMinutes: 0),
            properties: ["has_custom_sound": true, "extra": 42]
        )

        let captured = mock.captures[0]
        #expect(captured.event == "alarm_created")
        #expect(captured.properties?["has_custom_sound"] as? Bool == true)
        #expect(captured.properties?["is_repeating"] as? Bool == false)
        #expect(captured.properties?["extra"] as? Int == 42)
    }

    @Test
    func captureSendsNilPropertiesWhenEventHasNone() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmDeleted)

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_deleted")
        // 空プロパティは nil として送信されるべき（無駄な JSON を送らない）
        #expect(mock.captures[0].properties == nil)
    }

    @Test
    func captureWithoutBackendIsNoOp() {
        // backend = nil の場合、クラッシュせずドロップされる
        let service = AnalyticsService(backend: nil)

        service.capture(.soundPreviewPlayed(source: .playButton))
        service.capture(.alarmCreated(hasCustomSound: true, isRepeating: true, snoozeMinutes: 0))

        // クラッシュしないこと自体が検証基準
        #expect(Bool(true))
    }

    @Test
    func multipleCapturesAreAllForwardedInOrder() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.customSoundImported(source: .video))
        service.capture(.customSoundImported(source: .audio))
        service.capture(.soundPreviewPlayed(source: .library))

        #expect(mock.captureCount == 3)
        #expect(mock.captures[0].event == "custom_sound_imported")
        #expect(mock.captures[0].properties?["source"] as? String == "video")
        #expect(mock.captures[1].properties?["source"] as? String == "audio")
        #expect(mock.captures[2].properties?["source"] as? String == "library")
    }

    // MARK: Phase 2 events

    @Test
    func captureForwardsAlarmEdited() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmEdited(hasCustomSound: true, isRepeating: true, snoozeMinutes: 0))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_edited")
        #expect(mock.captures[0].properties?["has_custom_sound"] as? Bool == true)
        #expect(mock.captures[0].properties?["is_repeating"] as? Bool == true)
    }

    @Test
    func captureForwardsAlarmDeletedWithNilProperties() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmDeleted)

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_deleted")
        #expect(mock.captures[0].properties == nil)
    }

    @Test
    func captureForwardsAlarmPermissionStatus() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmPermission(status: .denied))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_permission")
        #expect(mock.captures[0].properties?["status"] as? String == "denied")
    }

    @Test
    func captureForwardsVideoImportStartedWithSource() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.videoImportStarted(source: .file))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "video_import_started")
        #expect(mock.captures[0].properties?["source"] as? String == "file")
    }

    @Test
    func captureForwardsVideoImportFailedWithMappedReason() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.videoImportFailed(reason: .noAudioTrack))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "video_import_failed")
        #expect(mock.captures[0].properties?["reason"] as? String == "no_audio_track")
    }

    @Test
    func captureForwardsAlarmDuplicatedWithNilProperties() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmDuplicated)

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_duplicated")
        #expect(mock.captures[0].properties == nil)
    }

    @Test
    func captureForwardsSoundPickerRecentUsedWithNilProperties() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.soundPickerRecentUsed)

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "sound_picker_recent_used")
        #expect(mock.captures[0].properties == nil)
    }

    // MARK: Phase 3 events

    @Test
    func captureForwardsAlarmFired() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmFired(wasAppForeground: true, hour: 10, isRepeating: false, detection: "observer"))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_fired")
        #expect(mock.captures[0].properties?["was_app_foreground"] as? Bool == true)
        #expect(mock.captures[0].properties?["hour"] as? Int == 10)
        #expect(mock.captures[0].properties?["detection"] as? String == "observer")
    }

    @Test
    func captureForwardsAlarmStoppedWithSeconds() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmStopped(hour: 14))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_stopped")
        #expect(mock.captures[0].properties?["hour"] as? Int == 14)
    }

    @Test
    func captureForwardsAlarmStoppedWithoutSeconds() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmStopped(hour: 6))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_stopped")
        #expect(mock.captures[0].properties?["hour"] as? Int == 6)
    }

    @Test
    func captureForwardsAlarmSnoozed() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.alarmSnoozed(from: "observer"))

        #expect(mock.captureCount == 1)
        #expect(mock.captures[0].event == "alarm_snoozed")
        #expect(mock.captures[0].properties?["from"] as? String == "observer")
    }

    // MARK: bedside events (Phase 4・#68)

    @Test
    func captureForwardsBedsideEntered() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.bedsideEntered(layout: "minimal", theme: "amber", hour: 22, entry: .settings))

        #expect(mock.captureCount == 1)
        let captured = mock.captures[0]
        #expect(captured.event == "bedside_entered")
        #expect(captured.properties?["layout"] as? String == "minimal")
        #expect(captured.properties?["theme"] as? String == "amber")
        #expect(captured.properties?["hour"] as? Int == 22)
    }

    @Test
    func captureForwardsBedsideExited() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.bedsideExited(durationBucket: "over_2h", exitMethod: "long_press"))

        #expect(mock.captureCount == 1)
        let captured = mock.captures[0]
        #expect(captured.event == "bedside_exited")
        #expect(captured.properties?["duration_bucket"] as? String == "over_2h")
        #expect(captured.properties?["exit_method"] as? String == "long_press")
    }

    @Test
    func captureForwardsBedsideSettingChanged() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.capture(.bedsideSettingChanged(setting: .layout, value: .string("flip_clock")))

        #expect(mock.captureCount == 1)
        let captured = mock.captures[0]
        #expect(captured.event == "bedside_setting_changed")
        #expect(captured.properties?["setting"] as? String == "layout")
        #expect(captured.properties?["value"] as? String == "flip_clock")
    }

    // MARK: setUserProperties

    @Test
    func setUserPropertiesForwardsToBackend() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.setUserProperties(["alarm_count": 5, "custom_sound_count": 2])

        #expect(mock.userProperties["alarm_count"] as? Int == 5)
        #expect(mock.userProperties["custom_sound_count"] as? Int == 2)
        #expect(mock.userProperties.count == 2)
    }

    // MARK: setSuperProperties

    @Test
    func setSuperPropertiesForwardsToBackend() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.setSuperProperties(AnalyticsAppearance.dark.superProperties)

        #expect(mock.superProperties["ui_appearance"] as? String == "dark")
        #expect(mock.superProperties.count == 1)
    }

    @Test
    func setSuperPropertiesUpdatesExistingValue() {
        let mock = MockBackend()
        let service = AnalyticsService(backend: mock)

        service.setSuperProperties(AnalyticsAppearance.light.superProperties)
        service.setSuperProperties(AnalyticsAppearance.dark.superProperties)

        #expect(mock.superProperties["ui_appearance"] as? String == "dark")
    }

    @Test
    func setSuperPropertiesBeforeConfigureKeepsValue() {
        // 計測が無効な間（configure 前）でもクラッシュせず、値は保持される。
        let service = AnalyticsService(backend: nil)

        service.setSuperProperties(AnalyticsAppearance.dark.superProperties)

        #expect(service.isEnabled == false)
    }

}

// MARK: - VideoImportFailureReasonMappingTests

/// `VideoImportFailureReason.from(_:)` が、PII（ファイルパス等を含みうる
/// `localizedDescription`）を介さず、発生したエラーの case を安定識別子に
/// 正しくマップすることを検証する。未知エラーは `.unknown` に集約される。
struct VideoImportFailureReasonMappingTests {

    @Test
    func mapsNoAudioTrackError() {
        #expect(VideoImportFailureReason.from(VideoExtractionError.noAudioTrack) == .noAudioTrack)
    }

    @Test
    func mapsExportSessionFailedError() {
        #expect(VideoImportFailureReason.from(VideoExtractionError.exportSessionFailed) == .exportSessionFailed)
    }

    @Test
    func mapsExportFailedErrorIgnoringEmbeddedDescription() {
        // exportFailed は関連値に localizedDescription を保持しうるが、
        // reason はその値を使わず case のみで判定する
        let errorWithPossiblePII = VideoExtractionError.exportFailed("/Users/secret/path/file.m4a")
        #expect(VideoImportFailureReason.from(errorWithPossiblePII) == .exportFailed)
    }

    @Test
    func mapsConverterCreationErrors() {
        #expect(VideoImportFailureReason.from(AudioConverterError.converterCreationFailed) == .converterSetupFailed)
        #expect(VideoImportFailureReason.from(AudioConverterError.bufferCreationFailed) == .converterSetupFailed)
    }

    @Test
    func mapsConversionFailedErrorIgnoringEmbeddedDescription() {
        let errorWithPossiblePII = AudioConverterError.conversionFailed("/var/mobile/Containers/Data/secret.caf")
        #expect(VideoImportFailureReason.from(errorWithPossiblePII) == .conversionFailed)
    }

    @Test
    func mapsUnknownErrorToUnknown() {
        struct ArbitraryError: Error {}
        #expect(VideoImportFailureReason.from(ArbitraryError()) == .unknown)
    }

    @Test
    func mappedReasonNeverCarriesPathLikeContent() {
        // PII 安全の最終保証: どのエラーを入れても、reason の rawValue は
        // ホワイトリスト化された固定文字列のいずれかになる
        let allReasons = [
            VideoImportFailureReason.from(VideoExtractionError.noAudioTrack),
            VideoImportFailureReason.from(VideoExtractionError.exportSessionFailed),
            VideoImportFailureReason.from(VideoExtractionError.exportFailed("anything/with/slashes")),
            VideoImportFailureReason.from(AudioConverterError.bufferCreationFailed),
            VideoImportFailureReason.from(AudioConverterError.converterCreationFailed),
            VideoImportFailureReason.from(AudioConverterError.conversionFailed("C:\\Users\\secret")),
            VideoImportFailureReason.from(NSError(domain: "x", code: 42))
        ]

        let allowedReasons = Set([
            "no_audio_track", "export_session_failed", "export_failed",
            "converter_setup_failed", "conversion_failed", "unknown"
        ])
        for reason in allReasons {
            #expect(allowedReasons.contains(reason.rawValue), "Unexpected reason: \(reason.rawValue)")
            // パス区切り文字やドットを含まないこと（PII 混入のヒューリスティック）
            #expect(!reason.rawValue.contains("/"))
            #expect(!reason.rawValue.contains("\\"))
            #expect(!reason.rawValue.contains("."))
        }
    }
}

// MARK: - AnalyticsConfigTests

/// AnalyticsConfig.from(bundle:) が Info.plist 辞書を正しく読み取ることを検証する。
/// テスト用バンドルを簡単に作れないため、Bundle.main の Info.plist の構造を直接検証する。
struct AnalyticsConfigTests {

    @Test
    func configFromMainBundleHasExpectedKeys() {
        // テストホストアプリの Info.plist に PostHog キーが含まれていること
        let key = Bundle.main.object(forInfoDictionaryKey: "PostHogAPIKey") as? String
        let host = Bundle.main.object(forInfoDictionaryKey: "PostHogHost") as? String

        // xcconfig が読み込まれていれば非空の値が入るはず。
        // テスト環境次第でプレースホルダの場合もあるため、キー自体の存在を最低限担保する。
        #expect(key != nil)
        #expect(host != nil)
    }
}

// MARK: - Locking helper

private extension NSLock {
    func withLock<T>(_ block: () -> T) -> T {
        lock()
        defer { unlock() }
        return block()
    }
}

// MARK: - AnalyticsGateTests

struct AnalyticsGateTests {

    @Test
    func resolve_release_sendsAndNotInternal() {
        let gate = AnalyticsGate.resolve(isDebugBuild: false, debugOptIn: false)
        #expect(gate.shouldSend == true)
        #expect(gate.isInternal == false)
    }

    @Test
    func resolve_release_sendsEvenIfOptInTrue() {
        // opt-in フラグは Release では無視される
        let gate = AnalyticsGate.resolve(isDebugBuild: false, debugOptIn: true)
        #expect(gate.shouldSend == true)
        #expect(gate.isInternal == false)
    }

    @Test
    func resolve_debugNoOptIn_doesNotSend() {
        let gate = AnalyticsGate.resolve(isDebugBuild: true, debugOptIn: false)
        #expect(gate.shouldSend == false)
        #expect(gate.isInternal == true)
    }

    @Test
    func resolve_debugWithOptIn_sendsAsInternal() {
        let gate = AnalyticsGate.resolve(isDebugBuild: true, debugOptIn: true)
        #expect(gate.shouldSend == true)
        #expect(gate.isInternal == true)
    }
}

// MARK: - AnalyticsThrottleTests（#91-2: 診断イベントの送信抑制）

struct AnalyticsThrottleTests {

    // MARK: - review_request_blocked（1セッション1回まで）

    @Test
    func reviewBlocked_firstInSession_sends() {
        #expect(AnalyticsThrottle.shouldSendReviewBlocked(sessionSentCount: 0) == true)
    }

    @Test
    func reviewBlocked_alreadySentInSession_suppressed() {
        // 同一セッションの2回目以降は送らない（scenePhase active のたびの連続送信を抑制）
        #expect(AnalyticsThrottle.shouldSendReviewBlocked(sessionSentCount: 1) == false)
        #expect(AnalyticsThrottle.shouldSendReviewBlocked(sessionSentCount: 5) == false)
    }

    // MARK: - alarm_permission（状態変化時のみ）

    @Test
    func permissionStatus_firstEver_sends() {
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .authorized, lastSent: nil) == true)
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .notDetermined, lastSent: nil) == true)
    }

    @Test
    func permissionStatus_sameAsLastSent_suppressed() {
        // 前回送信時と状態が同じなら送らない（セッションをまたいだ永続比較）
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .authorized, lastSent: .authorized) == false)
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .denied, lastSent: .denied) == false)
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: nil, lastSent: nil) == false)
    }

    @Test
    func permissionStatus_changed_sends() {
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .denied, lastSent: .authorized) == true)
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: .authorized, lastSent: .notDetermined) == true)
        #expect(AnalyticsThrottle.shouldSendPermissionStatus(current: nil, lastSent: .authorized) == true)
    }
}


// MARK: - alarm_edited from the apply sheet (#324)

@MainActor
struct AlarmSaveAnalyticsTests {
    @Test
    func playlistApplyEditedEventUsesPlaylistModeAndVia() {
        let entry = AlarmEntry(
            hour: 7,
            minute: 0,
            isEnabled: false,
            soundFileName: "",
            playlistID: UUID()
        )
        let context = AlarmEventContext(
            alarmUID: "uid-1",
            alarmTime: "07:00",
            repeatDays: "",
            localTime: "12:00",
            localWeekday: 1,
            tzOffsetMin: 540,
            list: nil,
            suggestionIndex: nil,
            secondsToSave: nil,
            prevAlarmTime: nil
        )

        let event = AlarmSaveAnalytics.editedEvent(
            entry: entry,
            wasEnabled: false,
            soundChanged: true,
            via: .playlistApply,
            context: context
        )
        let props = event.properties

        #expect(event.name == "alarm_edited")
        #expect((props["sound_mode"] as? String)?.hasPrefix("playlist_") == true)
        #expect(props["sound_changed"] as? Bool == true)
        #expect(props["via"] as? String == "playlist_apply")
        #expect(props["was_enabled"] as? Bool == false)
        #expect(props["has_custom_sound"] as? Bool == false)
    }
}


// MARK: - Playlist empty state (#183)

@Suite(.serialized)
@MainActor
struct PlaylistEmptyAnalyticsTests {
    @Test
    func emptyViewed_sendsOncePerSourcePerLaunch() {
        let mock = MockBackend()
        let analytics = AnalyticsService(backend: mock)
        let tracker = PlaylistEmptyViewTracker(analytics: analytics)

        tracker.recordViewed(source: .library, hasOwnSounds: true)
        tracker.recordViewed(source: .library, hasOwnSounds: false)
        tracker.recordViewed(source: .soundChoice, hasOwnSounds: false)
        tracker.recordViewed(source: .soundChoice, hasOwnSounds: true)

        let events = mock.captures.filter {
            $0.event == "playlist_empty_viewed"
        }
        #expect(events.count == 2)
        #expect(events[0].properties?["source"] as? String == "library")
        #expect(events[0].properties?["has_own_sounds"] as? Bool == true)
        #expect(events[1].properties?["source"] as? String == "sound_choice")
        #expect(events[1].properties?["has_own_sounds"] as? Bool == false)
    }
}
