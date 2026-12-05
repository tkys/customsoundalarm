import Foundation
import os
import PostHog

// MARK: - PlaylistSource

/// プレイリストの画面・導線（#183）。
enum PlaylistSource: String, Sendable, CaseIterable, Hashable {
    case library
    case soundChoice = "sound_choice"
    /// 「作る1行」から作成（#207）
    case suggestion
    /// プレイリストの解放シートから作成（#216）
    case unlock
}

/// 解放シートで知らせる機能（#216）
enum UnlockFeature: String, Sendable, CaseIterable {
    case playlist
}

/// 解放シートの行動（#216）
enum UnlockAction: String, Sendable, CaseIterable {
    case create
    case later
}

/// alarm_edited を保存した入口（#324）。
enum AlarmEditedVia: String, Sendable, CaseIterable {
    case editor
    case playlistApply = "playlist_apply"
}

/// ライブラリを開いた入口（#339）
enum LibraryOpenVia: String, Sendable, CaseIterable {
    /// ユーザーがタブを押した
    case tab
    /// アプリが切り替えた
    case auto
}

/// アラーム作成の入口（#231）
enum AlarmCreatedSource: String, Sendable, CaseIterable {
    case emptyQuick = "empty_quick"
    case stackOffer = "stack_offer"
    case stackMenu = "stack_menu"
    case shareCard = "share_card"
}

/// 許可バナーの行動の段階（#239）
enum PermissionBannerStep: String, Sendable, CaseIterable {
    case sheetShown = "sheet_shown"
    case settingsOpened = "settings_opened"
}

/// 画像の変更元（#391）。
enum ThumbnailChangeSource: String, Sendable, CaseIterable {
    case frame
    case photo
    case artwork
}

/// 画像を変えた音の種類（#391）。
enum ThumbnailSoundKind: String, Sendable, CaseIterable {
    case video
    case audio
    case music
}

/// 許可バナーの入口（#383）。
enum PermissionBannerOrigin: String, Sendable, CaseIterable {
    /// 一覧の1行（#230）
    case listBanner = "list_banner"
    /// アラームの保存後（#383）
    case afterSave = "after_save"
}

// MARK: - AnalyticsEvent

/// 型安全なアナリティクスイベント定義。
/// 新規イベントはこの enum に case を追加し、`name` / `properties` を実装すること。
/// 呼び出し側が文字列でイベント名やプロパティキーを指定する必要がない（typo 防止）。
enum AnalyticsEvent: Sendable {
    // MARK: Phase 1（中核3イベント）

    /// アラーム新規作成（編集は除く）
    /// - has_custom_sound: カスタムサウンドを割り当てたか（プリセット/空は false）
    /// - is_repeating: 繰り返し曜日が設定されたか
    /// - snooze_minutes: スヌーズ時間（分）
    case alarmCreated(
        hasCustomSound: Bool,
        isRepeating: Bool,
        snoozeMinutes: Int,
        backupMinutes: Int = 0,
        soundMode: PlaylistSoundMode = .single,
        fadeIn: PlaylistFadeIn = .off,
        timeSuggestionUsed: Bool = false,
        carriedOver: Bool = false,
        context: AlarmEventContext? = nil,
        source: AlarmCreatedSource? = nil,
        batchID: UUID? = nil,
        batchIndex: Int? = nil
    )

    /// 連続アラームの提案を出した（#198）
    case stackOfferShown(interval: Int, count: Int)

    /// 連続アラームの提案を押して足した（#198）
    case stackOfferAccepted(interval: Int, count: Int)

    /// 足した連続アラームを取り消した（#198）
    case stackOfferUndone(interval: Int, count: Int)

    /// 長押しメニューから「あと2本」を足した（#349）
    case stackMenuAdded(interval: Int, count: Int, chained: Bool, optionIndex: Int)

    /// 長押しメニューから足した「あと2本」を取り消した（#349）
    case stackMenuUndone(interval: Int, count: Int)

    /// ライブラリを開いた（前面にいる間に1回・#339）
    case libraryOpened(
        via: LibraryOpenVia,
        ownSoundsBucket: String,
        hasPlaylists: Bool
    )

    /// カスタムサウンドのインポート成功
    /// - source: "video" または "audio"
    /// - peakDbBucket / gainDbBucket: #106 ピークノーマライズ計測（生値は送らない）
    case customSoundImported(
        source: SoundImportSource,
        peakDbBucket: String? = nil,
        gainDbBucket: String? = nil,
        lufsBucket: String? = nil,
        shareMedia: ShareImportMedia? = nil,
        volumeNoticeShown: Bool = false,
        processingMsBucket: String? = nil
    )

    /// 取り込んだ音を端末内で判定した（#202）
    case soundAnalyzed(
        contentKind: SoundContentKind,
        bpmBucket: String,
        trigger: SoundAnalysisTrigger,
        source: SoundImportSource? = nil
    )

    /// サウンドプレビュー再生
    /// - source: 鳴らした入口（#196）
    case soundPreviewPlayed(source: SoundPreviewSource)

    /// ミュージックライブラリで曲を選んだが、取り込めなかった（#245）
    case musicLibraryUnavailable

    /// アラーム編集画面の「その他」を開いた（#211）
    case alarmEditorMoreOpened

    /// コントロールセンターから起動した（#272）
    /// - kind: list（アラーム一覧）/ add（アラームを追加）
    case controlOpened(kind: ControlOpenKind)

    // MARK: Phase 2（リテンション/運用拡張）

    /// アラーム編集（既存アラームの更新）
    /// - props は alarm_created と揃える
    case alarmEdited(
        hasCustomSound: Bool,
        isRepeating: Bool,
        snoozeMinutes: Int,
        backupMinutes: Int = 0,
        wasEnabled: Bool = true,
        soundMode: PlaylistSoundMode = .single,
        fadeIn: PlaylistFadeIn = .off,
        soundChanged: Bool = false,
        via: AlarmEditedVia = .editor,
        context: AlarmEventContext? = nil
    )

    /// アラーム削除
    case alarmDeleted

    /// アラーム削除（履歴付き・#241）
    case alarmDeletedWithContext(context: AlarmEventContext)

    /// AlarmKit 権限要求の結果
    /// - status: 安定識別子（authorized / denied / notDetermined / requestFailed / unknown）
    case alarmPermission(status: AlarmPermissionStatus)

    /// アラーム一覧の許可バナーを出した（#230）
    case permissionBannerShown(status: AlarmPermissionStatus)

    /// アラーム一覧の許可バナーのボタンを押した（#230 / #239）
    case permissionBannerTapped(
        status: AlarmPermissionStatus,
        step: PermissionBannerStep? = nil,
        origin: PermissionBannerOrigin = .listBanner
    )

    /// 取り込みを保存したあとの着地先（#246 / #392）
    case soundImportLanded(source: SoundImportSource, destination: ShareImportDestination)

    /// 音の画像を変えた（#391）
    case soundThumbnailChanged(
        source: ThumbnailChangeSource,
        soundKind: ThumbnailSoundKind
    )

    /// 共有カードの受け取り箱を本体が取り込んだ（#393）
    case shareCardIngested(delayBucket: String)

    /// 無音・ほぼ無音のため保存を止めた／選び直した（#256）
    case silentSoundBlocked(
        level: SilentSoundLevel,
        source: SoundImportSource,
        action: SilentSoundAction
    )

    /// 動画からの音声抽出・変換フローの開始
    /// - source: 取得元（photo_library / file）
    case videoImportStarted(source: VideoImportSource)

    /// 動画からの音声抽出・変換フローの失敗
    /// - reason: 安定識別子。`error.localizedDescription` は絶対に含めない（PII/パス混入リスク）
    case videoImportFailed(reason: VideoImportFailureReason)

    /// アラーム複製
    case alarmDuplicated

    /// アラーム複製（履歴付き・#241）
    case alarmDuplicatedWithContext(context: AlarmEventContext)

    /// サウンドピッカーの「最近使った」セクションから音を選択した
    case soundPickerRecentUsed

    // MARK: Phase 3（中核指標）

    /// アラーム発火（起動中の observer または起動時の reconcile で検知）
    /// - was_app_foreground: 発火時にアプリがフォアグラウンドだったか
    /// - hour: 発火時刻の時（PII なし・時刻帯のみ）
    /// - is_repeating: 繰り返しアラームか
    /// - detection: "observer" または "reconcile"
    case alarmFired(
        wasAppForeground: Bool,
        hour: Int,
        isRepeating: Bool,
        detection: String,
        soundMode: PlaylistSoundMode = .single,
        context: AlarmEventContext? = nil
    )

    /// アラーム停止（DismissAlarmIntent の buffer 経由）
    /// - hour: 停止時刻の「時」（PII なし・時刻帯のみ）。アプリ起動時にフラッシュされるため
    ///   PostHog のイベント時刻は信頼できない、明示的に送出する
    case alarmStopped(
        hour: Int,
        soundMode: PlaylistSoundMode = .single,
        context: AlarmEventContext? = nil
    )

    /// アラームスヌーズ（状態遷移 .alerting → .countdown を検知）
    /// - from: "observer" または "reconcile"
    case alarmSnoozed(from: String, context: AlarmEventContext? = nil)

    /// 一覧でアラームのオン・オフを切り替えた（#241）
    case alarmToggled(
        enabled: Bool,
        daysSinceCreated: Int,
        context: AlarmEventContext? = nil
    )

    /// 追加画面で時刻の候補を出した（#241・1画面1回）
    case timeSuggestionShown(suggestions: String)

    /// 試しに鳴らすアラームを登録した（#109）
    /// - kind: own（選択中の音）/ backup（最終アラーム用の音）
    case testRingScheduled(kind: TestRingKind, hasBackup: Bool = false)

    /// 試しに鳴らしたアラームを停止した（#109）
    /// 本番の alarm_stopped と区別するため、Intent 側で testAlarmIDs を照合して送る
    case testRingStopped(hour: Int)

    /// 試しのアラームが実際に鳴り始めた（#310）。
    /// - kind: own（選択中の音）/ backup（寝過ごし防止の音）
    /// - waitBucket: 押してから鳴るまでの秒数（音を作る時間も含む）
    /// - rendered: この試し鳴らしで音を作ったか
    case testRingAlerted(
        kind: TestRingKind,
        waitBucket: TestRingLogic.WaitBucket,
        rendered: Bool
    )

    /// 試しに鳴らすの登録に失敗した（#150）
    /// - reason: not_authorized / denied / schedule_error / simulator
    /// - kind: own（選択中の音）/ backup（寝過ごし防止の音）
    case testRingFailed(reason: TestRingFailureReason, kind: TestRingKind)

    // MARK: 最終アラーム・#110

    /// 最終アラームをオンにした
    case backupAlarmEnabled(minutes: Int)

    /// 最終アラームをオフにした
    case backupAlarmDisabled(minutes: Int)

    /// 最終アラームが実際に鳴った
    /// - snoozesBefore: 最終アラームまでに本体をスヌーズした回数（不明なら nil）
    case backupAlarmFired(snoozesBefore: Int?)

    /// 本体を停止したため最終アラームが取り消された
    case backupAlarmCancelledByStop

    /// 寝過ごし防止が鳴って止められた（主指標・Intent から記録・#124）
    case backupAlarmStopped(minutes: Int, snoozesBefore: Int?, hour: Int)

    /// サウンド選択で音を選んだ（#124）
    case soundSelected(kind: SoundSelectionKind, rankBucket: String)

    // MARK: 休み・祝日（#197）

    /// 日付でアラームを休む
    /// - scope: day / selected / range
    /// - days: 休む日数
    /// - alarmCount: 対象のアラーム数
    case alarmSkipSet(scope: AlarmSkipScope, days: Int, alarmCount: Int)
    case alarmSkipUndone
    /// すべてのアラームを休んだ（#197 画面作り直し）
    /// - preset: 24h / 7d / custom（3d は 1.8.6 で廃止・#332）
    case skipAllSet(preset: String, alarmCount: Int)
    /// 「しばらく鳴らさない」のシートを開いた（#332）
    case skipAllSheetOpened
    case skipAllUndone
    case holidaySkipToggled(enabled: Bool)
    case holidayRingOverride

    // MARK: プレイリスト・#151

    /// プレイリストを作成した
    case playlistCreated(
        trackCount: Int,
        totalSecondsBucket: String,
        playOrder: PlaylistPlayOrder = .inOrder,
        transition: PlaylistTransition = .off,
        source: PlaylistSource = .library
    )

    /// プレイリストの「作る1行」を出した（#207）
    case playlistSuggestionShown

    /// 機能の解放シートを出した（#216 / #280 / #324）
    case featureUnlockShown(
        feature: UnlockFeature,
        trigger: PlaylistUnlockTrigger,
        firedBefore: Bool
    )

    /// 機能の解放シートで選んだ行動（#216 / #280）
    case featureUnlockAction(
        feature: UnlockFeature,
        action: UnlockAction,
        trigger: PlaylistUnlockTrigger
    )

    /// プレイリストを作ったあとの「使うアラームを選ぶ」を出した（#324）
    case playlistApplyShown(
        source: PlaylistApplySource,
        alarmCountBucket: PlaylistApplyAlarmCountBucket
    )

    /// 「使うアラームを選ぶ」で選んだ行動（#324）
    case playlistApplyAction(action: PlaylistApplyAction, selectedCount: Int)

    /// プレイリストが空の状態を見た（#183）
    /// 起動ごと・source ごとに1回だけ送る（PlaylistEmptyViewTracker が制御）。
    case playlistEmptyViewed(source: PlaylistSource, hasOwnSounds: Bool)

    /// プレイリストを編集した
    case playlistEdited(
        playOrder: PlaylistPlayOrder = .inOrder,
        transition: PlaylistTransition = .off
    )

    /// プレイリストの書き出しに失敗した（フォールバックした）
    case playlistRenderFailed(
        reason: PlaylistRenderFailureReason,
        isPlaylist: Bool,
        soundKind: PlaylistSoundKind
    )

    /// 書き出し失敗時に1曲目／既定音で鳴らした
    case playlistRenderFallback

    /// プレイリストの再登録に失敗し、前のアラームを残した
    case playlistRescheduleFailed(reason: String)

    /// 同期でアラームを作り直した（#163）。1回の同期につき1イベント。
    /// - trigger: launch / foreground / edit / playlist / intent / deferred_retry
    /// - changed / missing / forced: 理由ごとの件数
    case alarmSyncRescheduled(
        trigger: AlarmSyncTrigger,
        changed: Int,
        missing: Int,
        forced: Int
    )

    /// 発火した分の中なので、作り直しを次の同期まで延期した（#163）
    case alarmSyncDeferred(trigger: AlarmSyncTrigger, count: Int)

    /// 対応表に無いのに AlarmKit に残っていたアラーム（取り残し）を取り消した
    case alarmOrphanCancelled(trigger: AlarmSyncTrigger, count: Int)

    /// 大きくした版を生成した（#119 / 生成時間は#297）
    case backupLoudVariantGenerated(
        gainDbBucket: String,
        durationBucket: String,
        source: LoudVariantGenerator.Source,
        outputLufsBucket: String? = nil,
        durationMsBucket: String
    )

    /// 大きくした版の生成に失敗した（予備音を使う・#119）
    case backupLoudVariantFailed(reason: LoudVariantGenerator.GenerateError)

    // MARK: 音量案内・#121

    /// アラームの音量案内を開いた
    /// - from: test_ring / loudness
    case volumeGuideOpened(from: VolumeGuideSource)

    // MARK: アップデート案内・#116

    /// アップデート案内を表示した
    case updatePromptShown(kind: UpdatePromptKind, currentBuild: Int, targetBuild: Int)

    /// 「App Store で更新」をタップした
    case updatePromptTapped(kind: UpdatePromptKind)

    /// おすすめを「あとで」で閉じた
    case updatePromptDismissed(kind: UpdatePromptKind)

    // MARK: 広告・#111

    /// 広告枠の表示機会（SDK 導入前に機会を測る）
    /// - slot: banner_sounds / banner_import / interstitial_import_saved
    /// - allowed: 表示条件を満たすか（AdsConfig.isEnabled は含まない）
    /// - reason: eligible / existing_user / version_unavailable / pro /
    ///   first_week / quiet_hours / frequency_cap / forbidden_context / wrong_context
    /// - region: standard / limited
    case adSlotEligible(slot: AdSlotKind, allowed: Bool, reason: AdDecisionReason, region: AdRegion)

    // MARK: Phase 4（ベッドサイドモード・#68）

    /// ベッドサイドモードに入った
    /// - layout: 選択中レイアウトの安定識別子（digital_large 等）
    /// - theme: 配色テーマの安定識別子（white / amber）
    /// - hour: 入った時刻の「時」（PII なし・時刻帯のみ）
    /// - entry: 入口（#204 で settings に移動）
    case bedsideEntered(layout: String, theme: String, hour: Int, entry: BedsideEntry)

    /// ベッドサイドモードを抜けた
    /// - durationBucket: 滞在時間の区分（under_1min 等・生の秒数は送らない）
    /// - exitMethod: exit_button / long_press（#62 で両導線を用意したため区別する）
    case bedsideExited(durationBucket: String, exitMethod: String)

    /// ベッドサイドモードの設定変更
    /// - setting: layout / theme / brightness / font_scale / elements / seconds
    /// - value: 変更後の値（PII なし）
    case bedsideSettingChanged(setting: BedsideSetting, value: BedsideSettingValue)

    // MARK: 設定（#204）

    /// 設定画面を開いた
    case settingsOpened
    /// 問い合わせを開いた
    /// - method: mail（メール作成）/ share（共有シート）/ web（サポートページ）
    /// - diagnosticsAttached: 診断ファイルを添付したか（#255）
    case supportContactOpened(method: SupportContactMethod, diagnosticsAttached: Bool)
    /// レビューを書くリンクを開いた
    case reviewLinkOpened

    // MARK: オンボーディング（#98）

    /// オンボの場面が表示された
    /// - step: intro / loop / permission / source
    case onboardingStepViewed(step: OnboardingStep)

    /// オンボ場面4で音の取得元を選択した
    /// - source: video / audio / preset / later
    case onboardingSourceSelected(source: OnboardingSource)

    /// オンボを完了した（どの選択でも完了時に送る）
    /// - source: 選択した取得元
    /// - permissionGranted: 場面3の許可要求の結果
    case onboardingCompleted(source: OnboardingSource, permissionGranted: Bool)

    // MARK: レビュー依頼（#84）

    /// レビュー依頼を実際に実行した（OS の requestReview を呼んだ）。
    /// OS 側がダイアログを表示したかはアプリから分からない点に注意
    case reviewRequested

    /// レビュー依頼がブロックされた
    /// - reason: below_threshold / already_requested_version / post_fire
    case reviewRequestBlocked(reason: ReviewRequestBlockedReason)

    /// PostHog に送信するイベント名
    var name: String {
        switch self {
        case .alarmCreated: return "alarm_created"
        case .stackOfferShown: return "stack_offer_shown"
        case .stackOfferAccepted: return "stack_offer_accepted"
        case .stackOfferUndone: return "stack_offer_undone"
        case .stackMenuAdded: return "stack_menu_added"
        case .stackMenuUndone: return "stack_menu_undone"
        case .libraryOpened: return "library_opened"
        case .customSoundImported: return "custom_sound_imported"
        case .soundAnalyzed: return "sound_analyzed"
        case .soundPreviewPlayed: return "sound_preview_played"
        case .musicLibraryUnavailable: return "music_library_unavailable"
        case .alarmEditorMoreOpened: return "alarm_editor_more_opened"
        case .controlOpened: return "control_opened"
        case .alarmEdited: return "alarm_edited"
        case .alarmDeleted: return "alarm_deleted"
        case .alarmDeletedWithContext: return "alarm_deleted"
        case .alarmPermission: return "alarm_permission"
        case .permissionBannerShown: return "permission_banner_shown"
        case .permissionBannerTapped: return "permission_banner_tapped"
        case .soundImportLanded: return "sound_import_landed"
        case .soundThumbnailChanged: return "sound_thumbnail_changed"
        case .shareCardIngested: return "share_card_ingested"
        case .silentSoundBlocked: return "silent_sound_blocked"
        case .videoImportStarted: return "video_import_started"
        case .videoImportFailed: return "video_import_failed"
        case .alarmDuplicated: return "alarm_duplicated"
        case .alarmDuplicatedWithContext: return "alarm_duplicated"
        case .soundPickerRecentUsed: return "sound_picker_recent_used"
        case .alarmFired: return "alarm_fired"
        case .alarmStopped: return "alarm_stopped"
        case .alarmSnoozed: return "alarm_snoozed"
        case .alarmToggled: return "alarm_toggled"
        case .timeSuggestionShown: return "time_suggestion_shown"
        case .testRingScheduled: return "test_ring_scheduled"
        case .testRingStopped: return "test_ring_stopped"
        case .testRingAlerted: return "test_ring_alerted"
        case .testRingFailed: return "test_ring_failed"
        case .backupAlarmEnabled: return "backup_alarm_enabled"
        case .backupAlarmDisabled: return "backup_alarm_disabled"
        case .backupAlarmFired: return "backup_alarm_fired"
        case .backupAlarmCancelledByStop: return "backup_alarm_cancelled_by_stop"
        case .backupAlarmStopped: return "backup_alarm_stopped"
        case .soundSelected: return "sound_selected"
        case .alarmSkipSet: return "alarm_skip_set"
        case .alarmSkipUndone: return "alarm_skip_undone"
        case .skipAllSet: return "skip_all_set"
        case .skipAllSheetOpened: return "skip_all_sheet_opened"
        case .skipAllUndone: return "skip_all_undone"
        case .holidaySkipToggled: return "holiday_skip_toggled"
        case .holidayRingOverride: return "holiday_ring_override"
        case .playlistCreated: return "playlist_created"
        case .playlistSuggestionShown: return "playlist_suggestion_shown"
        case .featureUnlockShown: return "feature_unlock_shown"
        case .featureUnlockAction: return "feature_unlock_action"
        case .playlistApplyShown: return "playlist_apply_shown"
        case .playlistApplyAction: return "playlist_apply_action"
        case .playlistEmptyViewed: return "playlist_empty_viewed"
        case .playlistEdited: return "playlist_edited"
        case .playlistRenderFailed: return "playlist_render_failed"
        case .playlistRenderFallback: return "playlist_render_fallback"
        case .playlistRescheduleFailed: return "playlist_reschedule_failed"
        case .alarmSyncRescheduled: return "alarm_sync_rescheduled"
        case .alarmSyncDeferred: return "alarm_sync_deferred"
        case .alarmOrphanCancelled: return "alarm_orphan_cancelled"
        case .backupLoudVariantGenerated: return "backup_loud_variant_generated"
        case .backupLoudVariantFailed: return "backup_loud_variant_failed"
        case .volumeGuideOpened: return "volume_guide_opened"
        case .updatePromptShown: return "update_prompt_shown"
        case .updatePromptTapped: return "update_prompt_tapped"
        case .updatePromptDismissed: return "update_prompt_dismissed"
        case .adSlotEligible: return "ad_slot_eligible"
        case .bedsideEntered: return "bedside_entered"
        case .settingsOpened: return "settings_opened"
        case .supportContactOpened: return "support_contact_opened"
        case .reviewLinkOpened: return "review_link_opened"
        case .bedsideExited: return "bedside_exited"
        case .bedsideSettingChanged: return "bedside_setting_changed"
        case .onboardingStepViewed: return "onboarding_step_viewed"
        case .onboardingSourceSelected: return "onboarding_source_selected"
        case .onboardingCompleted: return "onboarding_completed"
        case .reviewRequested: return "review_requested"
        case .reviewRequestBlocked: return "review_request_blocked"
        }
    }

    /// 端末内のアラーム履歴にも残すイベントか（#241）。
    var recordsAlarmHistory: Bool {
        switch self {
        case .alarmCreated, .alarmEdited, .alarmDeleted, .alarmDeletedWithContext,
             .alarmDuplicated, .alarmDuplicatedWithContext, .alarmFired, .alarmStopped,
             .alarmSnoozed, .alarmToggled, .timeSuggestionShown:
            true
        default:
            false
        }
    }

    /// イベントに付与する構造化プロパティ。
    /// ここを単一情報源とすることで、送信内容のテストが SDK 非依存で可能。
    var properties: [String: Any] {
        switch self {
        case let .alarmCreated(
            hasCustomSound,
            isRepeating,
            snoozeMinutes,
            backupMinutes,
            soundMode,
            fadeIn,
            timeSuggestionUsed,
            carriedOver,
            context,
            source,
            batchID,
            batchIndex
        ):
            var d: [String: Any] = [
                "has_custom_sound": hasCustomSound,
                "is_repeating": isRepeating,
                "snooze_minutes": snoozeMinutes,
                "backup_minutes": backupMinutes,
                "sound_mode": soundMode.analyticsValue,
                "fade_in": fadeIn.analyticsValue,
                "time_suggestion_used": timeSuggestionUsed,
                "carried_over": carriedOver
            ]
            if let context { d.merge(context.properties) { _, new in new } }
            if let source { d["source"] = source.rawValue }
            if let batchID { d["batch_id"] = batchID.uuidString }
            if let batchIndex { d["batch_index"] = batchIndex }
            return d
        case let .stackOfferShown(interval, count),
             let .stackOfferAccepted(interval, count),
             let .stackOfferUndone(interval, count):
            return ["interval": interval, "count": count]
        case let .stackMenuAdded(interval, count, chained, optionIndex):
            return [
                "interval": interval,
                "count": count,
                "chained": chained,
                "option_index": optionIndex
            ]
        case let .stackMenuUndone(interval, count):
            return ["interval": interval, "count": count]
        case let .libraryOpened(via, ownSoundsBucket, hasPlaylists):
            return [
                "via": via.rawValue,
                "own_sounds_bucket": ownSoundsBucket,
                "has_playlists": hasPlaylists
            ]
        case let .customSoundImported(
            source,
            peakDbBucket,
            gainDbBucket,
            lufsBucket,
            shareMedia,
            volumeNoticeShown,
            processingMsBucket
        ):
            var d: [String: Any] = [
                "source": source.rawValue,
                "volume_notice_shown": volumeNoticeShown
            ]
            if let peakDbBucket { d["peak_db_bucket"] = peakDbBucket }
            if let gainDbBucket { d["gain_db_bucket"] = gainDbBucket }
            if let lufsBucket { d["lufs_bucket"] = lufsBucket }
            if let shareMedia { d["share_media"] = shareMedia.rawValue }
            if let processingMsBucket {
                d["processing_ms_bucket"] = processingMsBucket
            }
            return d
        case let .soundAnalyzed(contentKind, bpmBucket, trigger, source):
            var d: [String: Any] = [
                "content_kind": contentKind.rawValue,
                "bpm_bucket": bpmBucket,
                "trigger": trigger.rawValue
            ]
            if let source { d["source"] = source.rawValue }
            return d
        case let .soundPreviewPlayed(source):
            return ["source": source.rawValue]
        case .musicLibraryUnavailable:
            return [:]
        case .alarmEditorMoreOpened:
            return [:]
        case let .controlOpened(kind):
            return ["kind": kind.rawValue]
        case let .alarmEdited(
            hasCustomSound,
            isRepeating,
            snoozeMinutes,
            backupMinutes,
            wasEnabled,
            soundMode,
            fadeIn,
            soundChanged,
            via,
            context
        ):
            var d: [String: Any] = [
                "has_custom_sound": hasCustomSound,
                "is_repeating": isRepeating,
                "snooze_minutes": snoozeMinutes,
                "backup_minutes": backupMinutes,
                "was_enabled": wasEnabled,
                "sound_mode": soundMode.analyticsValue,
                "fade_in": fadeIn.analyticsValue,
                "sound_changed": soundChanged,
                "via": via.rawValue
            ]
            if let context { d.merge(context.properties) { _, new in new } }
            return d
        case .alarmDeleted:
            return [:]
        case let .alarmDeletedWithContext(context):
            return context.properties
        case let .alarmPermission(status):
            return ["status": status.rawValue]
        case let .permissionBannerShown(status):
            return ["status": status.rawValue]
        case let .permissionBannerTapped(status, step, origin):
            var d: [String: Any] = [
                "status": status.rawValue,
                "origin": origin.rawValue
            ]
            if let step { d["step"] = step.rawValue }
            return d
        case let .soundImportLanded(source, destination):
            return [
                "source": source.rawValue,
                "destination": destination.rawValue
            ]
        case let .soundThumbnailChanged(source, soundKind):
            return [
                "source": source.rawValue,
                "sound_kind": soundKind.rawValue
            ]
        case let .shareCardIngested(delayBucket):
            return ["delay_bucket": delayBucket]
        case let .silentSoundBlocked(level, source, action):
            return [
                "level": level.rawValue,
                "source": source.rawValue,
                "action": action.rawValue
            ]
        case let .videoImportStarted(source):
            return ["source": source.rawValue]
        case let .videoImportFailed(reason):
            return ["reason": reason.rawValue]
        case .alarmDuplicated:
            return [:]
        case let .alarmDuplicatedWithContext(context):
            return context.properties
        case .soundPickerRecentUsed:
            return [:]
        case let .alarmFired(wasAppForeground, hour, isRepeating, detection, soundMode, context):
            var d: [String: Any] = [
                "was_app_foreground": wasAppForeground,
                "hour": hour,
                "is_repeating": isRepeating,
                "detection": detection,
                "sound_mode": soundMode.analyticsValue
            ]
            if let context { d.merge(context.properties) { _, new in new } }
            return d
        case let .alarmStopped(hour, soundMode, context):
            var d: [String: Any] = [
                "hour": hour,
                "sound_mode": soundMode.analyticsValue
            ]
            if let context { d.merge(context.properties) { _, new in new } }
            return d
        case let .alarmSnoozed(from, context):
            var d: [String: Any] = ["from": from]
            if let context { d.merge(context.properties) { _, new in new } }
            return d
        case let .alarmToggled(enabled, daysSinceCreated, context):
            var d: [String: Any] = [
                "enabled": enabled,
                "days_since_created": daysSinceCreated
            ]
            if let context { d.merge(context.properties) { _, new in new } }
            return d
        case let .timeSuggestionShown(suggestions):
            return ["suggestions": suggestions]
        case let .testRingScheduled(kind, hasBackup):
            return [
                "kind": kind.rawValue,
                "has_backup": hasBackup
            ]
        case let .testRingStopped(hour):
            return ["hour": hour]
        case let .testRingAlerted(kind, waitBucket, rendered):
            return [
                "kind": kind.rawValue,
                "wait_bucket": waitBucket.rawValue,
                "rendered": rendered
            ]
        case let .testRingFailed(reason, kind):
            return [
                "reason": reason.rawValue,
                "kind": kind.rawValue
            ]
        case let .backupAlarmEnabled(minutes):
            return ["minutes": minutes]
        case let .backupAlarmDisabled(minutes):
            return ["minutes": minutes]
        case let .backupAlarmFired(snoozesBefore):
            if let snoozesBefore {
                return ["snoozes_before": snoozesBefore]
            }
            return [:]
        case .backupAlarmCancelledByStop:
            return [:]
        case let .backupAlarmStopped(minutes, snoozesBefore, hour):
            var props: [String: Any] = [
                "minutes": minutes,
                "hour": hour
            ]
            if let snoozesBefore {
                props["snoozes_before"] = snoozesBefore
            }
            return props
        case let .soundSelected(kind, rankBucket):
            return [
                "kind": kind.rawValue,
                "rank_bucket": rankBucket
            ]
        case .playlistSuggestionShown:
            return [:]
        case let .featureUnlockShown(feature, trigger, firedBefore):
            return [
                "feature": feature.rawValue,
                "trigger": trigger.rawValue,
                "fired_before": firedBefore
            ]
        case let .featureUnlockAction(feature, action, trigger):
            return [
                "feature": feature.rawValue,
                "action": action.rawValue,
                "trigger": trigger.rawValue
            ]
        case let .playlistApplyShown(source, alarmCountBucket):
            return [
                "source": source.rawValue,
                "alarm_count_bucket": alarmCountBucket.rawValue
            ]
        case let .playlistApplyAction(action, selectedCount):
            return [
                "action": action.rawValue,
                "selected_count": selectedCount
            ]
        case let .alarmSkipSet(scope, days, alarmCount):
            return [
                "scope": scope.rawValue,
                "days": days,
                "alarm_count": alarmCount
            ]
        case let .skipAllSet(preset, alarmCount):
            return [
                "preset": preset,
                "alarm_count": alarmCount
            ]
        case .alarmSkipUndone, .skipAllSheetOpened, .skipAllUndone, .holidayRingOverride:
            return [:]
        case let .holidaySkipToggled(enabled):
            return ["enabled": enabled]
        case let .playlistCreated(
            trackCount,
            totalSecondsBucket,
            playOrder,
            transition,
            source
        ):
            return [
                "track_count": trackCount,
                "total_seconds_bucket": totalSecondsBucket,
                "play_order": playOrder.analyticsValue,
                "transition": transition.analyticsValue,
                "source": source.rawValue
            ]
        case let .playlistEmptyViewed(source, hasOwnSounds):
            return [
                "source": source.rawValue,
                "has_own_sounds": hasOwnSounds
            ]
        case let .playlistEdited(playOrder, transition):
            return [
                "play_order": playOrder.analyticsValue,
                "transition": transition.analyticsValue
            ]
        case let .playlistRenderFailed(reason, isPlaylist, soundKind):
            return [
                "reason": reason.rawValue,
                "is_playlist": isPlaylist,
                "sound_kind": soundKind.rawValue
            ]
        case .playlistRenderFallback:
            return [:]
        case let .playlistRescheduleFailed(reason):
            return ["reason": reason]
        case let .alarmSyncRescheduled(trigger, changed, missing, forced):
            return [
                "trigger": trigger.analyticsValue,
                "changed_count": changed,
                "missing_count": missing,
                "forced_count": forced
            ]
        case let .alarmSyncDeferred(trigger, count),
             let .alarmOrphanCancelled(trigger, count):
            return [
                "trigger": trigger.analyticsValue,
                "count": count
            ]
        case let .backupLoudVariantGenerated(
            gainDbBucket,
            durationBucket,
            source,
            outputLufsBucket,
            durationMsBucket
        ):
            var props: [String: Any] = [
                "gain_db_bucket": gainDbBucket,
                "duration_bucket": durationBucket,
                "source": source.rawValue,
                "duration_ms_bucket": durationMsBucket
            ]
            if let outputLufsBucket {
                props["output_lufs_bucket"] = outputLufsBucket
            }
            return props
        case let .backupLoudVariantFailed(reason):
            return ["reason": reason.rawValue]
        case let .volumeGuideOpened(source):
            return ["from": source.rawValue]
        case let .updatePromptShown(kind, currentBuild, targetBuild):
            return [
                "kind": kind.rawValue,
                "current_build": currentBuild,
                "target_build": targetBuild
            ]
        case let .updatePromptTapped(kind):
            return ["kind": kind.rawValue]
        case let .updatePromptDismissed(kind):
            return ["kind": kind.rawValue]
        case let .adSlotEligible(slot, allowed, reason, region):
            return [
                "slot": slot.rawValue,
                "allowed": allowed,
                "reason": reason.rawValue,
                "region": region.rawValue
            ]
        case let .bedsideEntered(layout, theme, hour, entry):
            return [
                "layout": layout,
                "theme": theme,
                "hour": hour,
                "entry": entry.rawValue
            ]
        case .settingsOpened, .reviewLinkOpened:
            return [:]
        case let .supportContactOpened(method, diagnosticsAttached):
            return [
                "method": method.rawValue,
                "diagnostics_attached": diagnosticsAttached
            ]
        case let .bedsideExited(durationBucket, exitMethod):
            return [
                "duration_bucket": durationBucket,
                "exit_method": exitMethod
            ]
        case let .bedsideSettingChanged(setting, value):
            return [
                "setting": setting.rawValue,
                "value": value.asProperty
            ]
        case let .onboardingStepViewed(step):
            return ["step": step.rawValue]
        case let .onboardingSourceSelected(source):
            return ["source": source.rawValue]
        case let .onboardingCompleted(source, permissionGranted):
            return [
                "source": source.rawValue,
                "permission_granted": permissionGranted
            ]
        case .reviewRequested:
            return [:]
        case let .reviewRequestBlocked(reason):
            return ["reason": reason.rawValue]
        }
    }
}

// MARK: - ReviewRequestBlockedReason

/// レビュー依頼がブロックされた理由の安定識別子（#84）。
enum ReviewRequestBlockedReason: String, Sendable {
    /// 発火日数が閾値に達していない
    case belowThreshold = "below_threshold"
    /// 同一アプリバージョンで既に依頼済み
    case alreadyRequestedVersion = "already_requested_version"
    /// アラーム発火直後（抑制期間内）
    case postFire = "post_fire"
}

// MARK: - AnalyticsThrottle（診断イベントの送信抑制・#91-2・純粋関数）

/// 診断イベントが計測対象より多くのイベントを消費しないようにする抑制ルール。
///
/// - `review_request_blocked` は scenePhase == .active のたびに呼ばれる経路にあるため、
///   **1セッション1回まで**とする（ブロック理由の分布把握にはそれで十分）
/// - `alarm_permission` は「状態変化時のみ」が設計意図。**前回送信時と状態が変わった
///   ときだけ**送る（状態は永続化して比較し、セッションをまたいでも重複しない）
/// - `review_requested`（実際に依頼した）は件数が少なく成果測定に必要なため**抑制しない**
enum AnalyticsThrottle {

    /// review_request_blocked を送信すべきか。1セッション1回のみ
    /// - Parameter sessionSentCount: このセッションで既に送信した回数
    static func shouldSendReviewBlocked(sessionSentCount: Int) -> Bool {
        sessionSentCount == 0
    }

    /// alarm_permission を送信すべきか。前回送信時と状態が変わったときのみ
    /// - Parameters:
    ///   - current: 今回報告しようとしている状態
    ///   - lastSent: 前回送信した状態（nil = 一度も送信していない）
    static func shouldSendPermissionStatus(
        current: AlarmPermissionStatus?,
        lastSent: AlarmPermissionStatus?
    ) -> Bool {
        current != lastSent
    }
}

// MARK: - BedsideSetting

/// ベッドサイドモードの変更対象設定（安定識別子）。
enum BedsideSetting: String, Sendable {
    case layout
    case theme
    case brightness
    case fontScale = "font_scale"
    case elements
    case seconds
}

// MARK: - BedsideSettingValue

/// 設定変更イベントの「変更後の値」。
/// PostHog プロパティは String / Double / Bool で渡す（PII は含めない）。
enum BedsideSettingValue: Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)

    /// PostHog プロパティとして渡す値
    var asProperty: Any {
        switch self {
        case let .string(s): return s
        case let .number(d): return d
        case let .bool(b): return b
        }
    }
}

// MARK: - BedsideExitMethod

/// ベッドサイドモードの退出導線（#62 / #71）。
enum BedsideExitMethod: String, Sendable {
    case exitButton = "exit_button"
    case longPress = "long_press"
    /// バックグラウンド化による退出（#71）。明示的な終了ではない
    case backgrounded
}

// MARK: - BedsideEntry

/// ベッドサイドモードの入口（#204）。
enum BedsideEntry: String, Sendable {
    case settings
}

// MARK: - SupportContactMethod

/// 問い合わせの方法（#204）。
enum SupportContactMethod: String, Sendable {
    case mail
    case share
    case web
}

// MARK: - SoundImportSource

enum SoundImportSource: String, Sendable, CaseIterable {
    case video
    case audio
    /// 共有シートから受け取った音（#222）
    case share
    /// 既存アラームの音を差し替えた（#256 レビュー）
    case existing
    /// ミュージックアプリのライブラリから（#245）
    case musicLibrary = "music_library"
}

/// 共有シートで受け取った種類（#222）
enum ShareImportMedia: String, Sendable, CaseIterable {
    case audio
    case video
}

/// 音の種類を判定したきっかけ（#202）
enum SoundAnalysisTrigger: String, Sendable, CaseIterable {
    case imported = "import"
    case backfill
}

// MARK: - SoundPreviewSource

/// サウンド試聴の入口（#196）
enum SoundPreviewSource: String, Sendable, CaseIterable {
    /// 選択画面で行をタップ
    case selectTap = "select_tap"
    /// 行の右端の再生ボタン
    case playButton = "play_button"
    /// ライブラリ画面
    case library
}

// MARK: - VideoImportSource

/// 動画インポートの取得元（計測用）
enum VideoImportSource: String, Sendable {
    case photoLibrary = "photo_library"
    case file
}

// MARK: - AlarmPermissionStatus

/// AlarmKit 権限状態の安定識別子。
/// `error.localizedDescription` 等は使わず、ダッシュボードで安定して集計できる文字列のみ。
enum AlarmPermissionStatus: String, Sendable {
    case authorized
    case denied
    case notDetermined = "not_determined"
    case requestFailed = "request_failed"
    case unknown
}

// MARK: - VideoImportFailureReason

/// 動画インポート失敗理由の安定識別子。
/// **PII 安全**: `error.localizedDescription`（ファイルパス等が混入しうる）を
/// そのまま送信せず、発生したエラーの case を固定文字列にマップする。
/// 想定外エラーは `.unknown` に集約。
enum VideoImportFailureReason: String, Sendable {
    case noAudioTrack = "no_audio_track"
    case exportSessionFailed = "export_session_failed"
    case exportFailed = "export_failed"
    case converterSetupFailed = "converter_setup_failed"
    case conversionFailed = "conversion_failed"
    case fileAccessDenied = "file_access_denied"
    case fileCopyFailed = "file_copy_failed"
    case unsupportedFormat = "unsupported_format"
    case unknown

    /// 任意の Error を安定識別子にマップする。
    /// 既知の case は個別の識別子に、それ以外は `.unknown` に集約される。
    static func from(_ error: Error) -> VideoImportFailureReason {
        switch error {
        case VideoExtractionError.noAudioTrack:
            return .noAudioTrack
        case VideoExtractionError.exportSessionFailed:
            return .exportSessionFailed
        case VideoExtractionError.exportFailed:
            return .exportFailed
        case VideoImportError.fileAccessDenied:
            return .fileAccessDenied
        case VideoImportError.fileCopyFailed:
            return .fileCopyFailed
        case VideoImportError.unsupportedFormat:
            return .unsupportedFormat
        case AudioConverterError.bufferCreationFailed,
             AudioConverterError.converterCreationFailed:
            return .converterSetupFailed
        case AudioConverterError.conversionFailed:
            return .conversionFailed
        default:
            return .unknown
        }
    }
}

// MARK: - AnalyticsBackend

/// PostHog SDK 呼び出しを抽象化するプロトコル。
/// ユニットテストではこのプロトコルをモックし、PostHog SDK に依存せずに
/// 「正しいイベント名・プロパティが渡されるか」を検証できる。
protocol AnalyticsBackend: AnyObject, Sendable {
    func capture(_ event: String, properties: [String: Any]?, timestamp: Date?)
    /// ユーザープロパティを設定する（identify）。PII は絶対に含めないこと。
    func setUserProperties(_ properties: [String: Any])
    /// 以降のすべてのイベントに付く super property を登録する。PII は絶対に含めないこと。
    func register(_ properties: [String: Any])
}

// MARK: - AnalyticsConfig

/// Info.plist (経由で xcconfig) から読み込む PostHog 設定。
struct AnalyticsConfig: Equatable, Sendable {
    let apiKey: String
    let host: String
    let isDebug: Bool

    /// 与えられた Bundle から設定を読み込む（テスト用に Bundle を注入可能）。
    /// 失敗時（キー不足・空文字）は nil を返す。
    static func from(bundle: Bundle = .main) -> AnalyticsConfig? {
        guard
            let apiKey = bundle.object(forInfoDictionaryKey: "PostHogAPIKey") as? String,
            let host = bundle.object(forInfoDictionaryKey: "PostHogHost") as? String,
            !apiKey.isEmpty,
            !host.isEmpty
        else { return nil }

        let debugRaw = bundle.object(forInfoDictionaryKey: "PostHogDebug") as? String
        let isDebug = debugRaw.map { $0.lowercased() == "yes" } ?? false

        return AnalyticsConfig(apiKey: apiKey, host: host, isDebug: isDebug)
    }
}

// MARK: - AnalyticsGate（DEBUG 除外の純粋関数・#43）

/// DEBUG ビルドでの本番 PostHog 送信を制御するゲート。
///
/// 3ケース:
/// - Release（`isDebugBuild=false`）→ 送信する、内部ではない
/// - DEBUG + opt-in なし → **送信しない**、内部
/// - DEBUG + opt-in あり → 送信する、**内部**（PostHog 側でフィルタ可能）
struct AnalyticsGate: Equatable, Sendable {
    let shouldSend: Bool
    let isInternal: Bool

    /// - Parameters:
    ///   - isDebugBuild: `#if DEBUG` で与える定数
    ///   - debugOptIn: DEBUG で `-AnalyticsDebugEnabled YES` のとき true
    static func resolve(isDebugBuild: Bool, debugOptIn: Bool) -> AnalyticsGate {
        if !isDebugBuild {
            return AnalyticsGate(shouldSend: true, isInternal: false)
        }
        // DEBUG ビルド
        return AnalyticsGate(shouldSend: debugOptIn, isInternal: true)
    }

    #if DEBUG
    /// DEBUG ビルド: UserDefaults の `AnalyticsDebugEnabled` で opt-in
    static func current() -> AnalyticsGate {
        let optIn = UserDefaults.standard.bool(forKey: "AnalyticsDebugEnabled")
        return resolve(isDebugBuild: true, debugOptIn: optIn)
    }
    #else
    /// Release ビルド: 常に送信・内部ではない
    static func current() -> AnalyticsGate {
        resolve(isDebugBuild: false, debugOptIn: false)
    }
    #endif
}

// MARK: - PostHogAnalyticsBackend

/// PostHog SDK を実際に呼び出すバックエンド実装。
/// `import PostHog` を使用する唯一の実装。将来差し替え可能にするためプロトコル背後で隠す。
final class PostHogAnalyticsBackend: AnalyticsBackend {
    func capture(_ event: String, properties: [String: Any]?, timestamp: Date?) {
        PostHogSDK.shared.capture(
            event,
            distinctId: nil,
            properties: properties,
            userProperties: nil,
            userPropertiesSetOnce: nil,
            groups: nil,
            timestamp: timestamp
        )
    }

    func setUserProperties(_ properties: [String: Any]) {
        PostHogSDK.shared.identify(PostHogSDK.shared.getDistinctId(), userProperties: properties)
    }

    func register(_ properties: [String: Any]) {
        PostHogSDK.shared.register(properties)
    }
}

// MARK: - PlaylistEmptyViewTracker

/// 空のプレイリスト画面の表示を、起動ごと・source ごとに1回だけ記録する（#183）。
/// この型はプロセス内で1つだけ持ち、アプリ起動で自然にリセットされる。
@MainActor
final class PlaylistEmptyViewTracker {
    static let shared = PlaylistEmptyViewTracker(analytics: .shared)

    private let analytics: AnalyticsService
    private var sentSources: Set<PlaylistSource> = []

    init(analytics: AnalyticsService) {
        self.analytics = analytics
    }

    func recordViewed(source: PlaylistSource, hasOwnSounds: Bool) {
        guard sentSources.insert(source).inserted else { return }
        analytics.capture(.playlistEmptyViewed(
            source: source,
            hasOwnSounds: hasOwnSounds
        ))
    }

    /// テスト用。本番コードからは呼ばない。
    func resetForTesting() {
        sentSources.removeAll()
    }
}

// MARK: - AnalyticsService

/// アプリ全体のアナリティクス送信を担う薄いラッパー。
/// PostHog への直接依存をこのファイルに閉じ込め、呼び出し側は `AnalyticsEvent` enum 経由で型安全に計測する。
/// PII（メール等）は絶対に送信しない。ユーザー識別は PostHog 既定の匿名IDに任せる（identify しない）。
final class AnalyticsService: @unchecked Sendable {
    static let shared = AnalyticsService()

    private let logger = Logger(subsystem: "com.tkysdev.customsoundalarm", category: "Analytics")
    private let lock = NSLock()
    private var backend: AnalyticsBackend?
    /// SDK 初期化前に登録された super property。`configure()` でまとめて登録する。
    private var pendingSuperProperties: [String: Any] = [:]
    private(set) var isEnabled = false

    private init() {
        // デフォルトは無効。`configure()` で有効化する。
    }

    /// テスト・DI 用のコンストラクタ。本番では `.shared` と `configure()` を使用。
    init(backend: AnalyticsBackend?) {
        self.backend = backend
        self.isEnabled = backend != nil
    }

    /// Info.plist から PostHog 設定を読み込み、SDK を初期化する。
    /// アプリ起動時に1度だけ呼ぶこと（複数回呼び出しは無視される）。
    func configure(bundle: Bundle = .main) {
        lock.lock()
        defer { lock.unlock() }

        guard !isEnabled else {
            logger.info("AnalyticsService already configured — skipping")
            return
        }

        guard let config = AnalyticsConfig.from(bundle: bundle) else {
            logger.warning("PostHog config missing or empty — analytics disabled (set PostHogAPIKey/PostHogHost)")
            return
        }

        // DEBUG 除外ゲート（#43）: config が有効でも DEBUG では既定で送信しない。
        // Scheme に -AnalyticsDebugEnabled YES を追加したときだけ送信し、
        // その場合は is_internal: true を付けて PostHog 側でフィルタ可能にする。
        let gate = AnalyticsGate.current()
        guard gate.shouldSend else {
            logger.info("Analytics disabled in DEBUG build (set AnalyticsDebugEnabled YES to opt in)")
            // バッファを破棄せず溜めたまま（上限100件・古いものから自動破棄）
            return
        }

        let posthogConfig = PostHogConfig(projectToken: config.apiKey, host: config.host)
        posthogConfig.debug = config.isDebug
        // Phase 2: ライフサイクル自動計測を有効化（Application Opened 等 → PostHog 標準 Insights で
        // リテンション/DAU/MAU を取るため）。画面遷移は不要なので screen views は引き続き false。
        posthogConfig.captureScreenViews = false
        posthogConfig.captureApplicationLifecycleEvents = true
        // Feature Flags / A-B / Session Replay / Surveys は引き続き無効
        posthogConfig.preloadFeatureFlags = false
        posthogConfig.sendFeatureFlagEvent = false
        posthogConfig.sessionReplay = false
        if #available(iOS 15.0, *) {
            posthogConfig.surveys = false
        }

        PostHogSDK.shared.setup(posthogConfig)

        // デバッグ/開発ビルドを本番分析から恒久除外するための super-property（#71）。
        // 以降の全イベントに自動付与される。Release（App Store）ビルドでは付与されない。
        #if DEBUG
        PostHogSDK.shared.register(["build_type": "debug"])
        #endif

        backend = PostHogAnalyticsBackend()
        isEnabled = true
        logger.info("PostHog configured (host=\(config.host, privacy: .public), debug=\(config.isDebug))")

        // SDK 初期化前に登録された super property（端末の外観など・#291）を反映する。
        if !pendingSuperProperties.isEmpty {
            backend?.register(pendingSuperProperties)
            pendingSuperProperties.removeAll()
        }

        // DEBUG opt-in の場合は is_internal: true を付与（PostHog 側でフィルタ可能）
        if gate.isInternal {
            backend?.setUserProperties(["is_internal": true])
            logger.info("Analytics running in internal/debug mode")
        }

        // configure 後に保留中のアラームイベント（Intent 経由）をフラッシュ
        flushPendingAlarmEvents()
    }

    /// イベントを送信する。
    /// - Parameters:
    ///   - event: 型安全なイベント定義
    ///   - properties: 追加プロパティ（任意）。同名キーは追加側で上書き。
    func capture(_ event: AnalyticsEvent, properties: [String: Any]? = nil, timestamp: Date? = nil) {
        let payload: [String: Any]?
        if let extra = properties, !extra.isEmpty {
            var merged = event.properties
            for (key, value) in extra {
                merged[key] = value
            }
            payload = merged
        } else {
            payload = event.properties.isEmpty ? nil : event.properties
        }

        if event.recordsAlarmHistory {
            AlarmLocalHistoryStore.append(
                event: event.name,
                properties: payload ?? event.properties,
                now: timestamp ?? Date()
            )
        }

        lock.lock()
        let backend = self.backend
        lock.unlock()

        guard let backend else {
            // 計測無効時はサイレントにドロップ（呼び出し側で判定不要）
            return
        }

        backend.capture(event.name, properties: payload, timestamp: timestamp)
    }

    /// PostHog ユーザープロパティを設定する（identify）。
    /// PII は絶対に含めないこと。起動時に1回呼べば十分。
    func setUserProperties(_ properties: [String: Any]) {
        lock.lock()
        let backend = self.backend
        lock.unlock()

        guard let backend else { return }
        backend.setUserProperties(properties)
    }

    /// 以降のすべてのイベントに付く super property を登録する（#291）。
    /// SDK 初期化前に呼ばれた場合は、`configure()` でまとめて登録する。
    /// PII は絶対に含めないこと。
    func setSuperProperties(_ properties: [String: Any]) {
        lock.lock()
        let backend = self.backend
        if backend == nil {
            pendingSuperProperties.merge(properties) { _, new in new }
        }
        lock.unlock()

        backend?.register(properties)
    }

    /// PendingAlarmEvent キューをフラッシュする。configure() 完了後に自動で呼ばれる。
    /// Intent 実行時にバッファされたイベント（alarm_stopped 等）を PostHog へ送信する。
    func flushPendingAlarmEvents(defaults: UserDefaults = AppGroup.userDefaults) {
        let events = AlarmEventBuffer.dequeueAll(defaults: defaults)
        guard !events.isEmpty else { return }
        for event in events {
            // 保存した発生時刻で送る（PostHog 上の時刻が「開いた時刻」にならないように・#263）
            backend?.capture(
                event.name,
                properties: event.postHogProperties,
                timestamp: event.timestamp
            )
        }
        logger.info("Flushed \(events.count) pending alarm events")
    }
}

// MARK: - alarm_edited の組み立て（#324）

/// エディタ保存と「使うアラームを選ぶ」で共通の alarm_edited を作る。
@MainActor
enum AlarmSaveAnalytics {
    static func editedEvent(
        entry: AlarmEntry,
        wasEnabled: Bool,
        soundChanged: Bool,
        via: AlarmEditedVia,
        context: AlarmEventContext
    ) -> AnalyticsEvent {
        .alarmEdited(
            hasCustomSound: hasCustomSound(entry),
            isRepeating: !entry.repeatWeekdays.isEmpty,
            snoozeMinutes: entry.snoozeMinutes,
            backupMinutes: entry.backupMinutes ?? 0,
            wasEnabled: wasEnabled,
            soundMode: AlarmSoundModeResolver.soundMode(for: entry),
            fadeIn: entry.fadeIn,
            soundChanged: soundChanged,
            via: via,
            context: context
        )
    }

    /// 連続アラームで足した1本の alarm_created を作る（#198）。
    static func createdEvent(
        entry: AlarmEntry,
        context: AlarmEventContext,
        source: AlarmCreatedSource? = nil,
        batchID: UUID? = nil,
        batchIndex: Int? = nil
    ) -> AnalyticsEvent {
        .alarmCreated(
            hasCustomSound: hasCustomSound(entry),
            isRepeating: !entry.repeatWeekdays.isEmpty,
            snoozeMinutes: entry.snoozeMinutes,
            backupMinutes: entry.backupMinutes ?? 0,
            soundMode: AlarmSoundModeResolver.soundMode(for: entry),
            fadeIn: entry.fadeIn,
            context: context,
            source: source,
            batchID: batchID,
            batchIndex: batchIndex
        )
    }

    /// 次回発火までの時間（整数時間）。無効・計算不能なら付けない。
    static func hoursUntilProperties(for entry: AlarmEntry) -> [String: Any]? {
        guard entry.isEnabled, let fire = entry.nextFireDate(from: Date()) else { return nil }
        return ["hours_until": AlarmCountdown.hoursUntil(from: Date(), to: fire)]
    }

    private static func hasCustomSound(_ entry: AlarmEntry) -> Bool {
        guard entry.playlistID == nil else { return false }
        return SoundStore.shared.sounds
            .first { $0.fileName == entry.soundFileName }?
            .isPreset == false
    }
}

// MARK: - PendingAlarmEvent from AnalyticsEvent (#263)

extension PendingAlarmEvent {
    /// Intent からバッファするとき用。Bool も型を変えずに保持する。
    init(event: AnalyticsEvent, timestamp: Date) {
        var strings: [String: String] = [:]
        var ints: [String: Int] = [:]
        var bools: [String: Bool] = [:]
        for (key, value) in event.properties {
            switch value {
            case let value as String:
                strings[key] = value
            case let value as Int:
                ints[key] = value
            case let value as Bool:
                bools[key] = value
            case let value as Double:
                ints[key] = Int(value)
            default:
                strings[key] = String(describing: value)
            }
        }
        self.init(
            name: event.name,
            properties: strings,
            intProperties: ints.isEmpty ? nil : ints,
            boolProperties: bools.isEmpty ? nil : bools,
            hour: ints["hour"],
            timestamp: timestamp
        )
    }
}
