# 計測イベント仕様（1.8.0）

このアプリが PostHog に送るイベントとユーザープロパティの仕様です。
**イベント名は過去データと続けて比較するため変更しません。** PII（氏名・メール・ファイル名・アラームのラベル文字列など）は送りません。

- `App closed?` = **届く** は、アプリが閉じていても `AlarmEventBuffer`（App Group）に積まれ、次回起動時に送信されるもの。
- `アプリ動作中のみ` は、画面操作・状態監視（`AlarmKit` の `alarmUpdates`）で送られるもの。
- `起動時にも補完` は、監視に加えて `reconcileOnLaunch` でも検出するもの。
- バッファ経由のイベントは、PostHog のイベント時刻にも保存した `timestamp`（実際の発生時刻）を使います（1.8.4・#263）。`properties.timestamp` は互換のため残します。

## イベント

| イベント名 | プロパティ（型） | 送るタイミング | 答えたい問い | App closed? | 追加版 |
| --- | --- | --- | --- | --- | --- |
| `alarm_created` | `has_custom_sound` bool, `is_repeating` bool, `snooze_minutes` int, `backup_minutes` int（オフは0）, `sound_mode` string（single/playlist_order/playlist_shuffle/playlist_random）, `fade_in` string（off/5/15/30）, `time_suggestion_used` bool, `carried_over` bool, `source` string（empty_quick/stack_offer/stack_menu/share_card・任意。`share_card` はカードで作成し、本体の取り込み時に送信）, `batch_id` string（任意）, `batch_index` int（任意）, `hours_until` int（任意） | アラーム新規作成時 | 作成行動・寝過ごし防止・プレイリストの利用率・連続アラーム | アプリ動作中のみ | 既存（`sound_mode` は1.8.2、`time_suggestion_used`/`carried_over` は1.8.3、`source` は1.8.4、`source=stack_offer`/`batch_id`/`batch_index` は1.8.6、`source=stack_menu` は1.8.7） |
| `stack_offer_shown` | `interval` int（分）, `count` int | 2本目の保存直後に連続アラームの提案を出した | 提案の到達と間隔 | アプリ動作中のみ | 1.8.6 |
| `stack_offer_accepted` | `interval` int（分）, `count` int | 連続アラームの提案を押して足した | 提案からの作成率 | アプリ動作中のみ | 1.8.6 |
| `stack_offer_undone` | `interval` int（分）, `count` int | 足した連続アラームを取り消した | 取り消し率 | アプリ動作中のみ | 1.8.6 |
| `stack_menu_added` | `interval` int（分）, `count` int, `chained` bool, `option_index` int（0〜2） | 長押しメニューの「あと2本」から足した | 複製からの移行・選ばれる間隔・並びの続きか | アプリ動作中のみ | 1.8.7 |
| `stack_menu_undone` | `interval` int（分）, `count` int | 長押しメニューから足した「あと2本」を取り消した | 取り消し率 | アプリ動作中のみ | 1.8.7 |
| `alarm_edited` | `has_custom_sound` bool, `is_repeating` bool, `snooze_minutes` int, `backup_minutes` int（オフは0）, `was_enabled` bool, `sound_mode` string, `fade_in` string, `sound_changed` bool（音またはプレイリストが変わった）, `via` string（editor/playlist_apply）, `hours_until` int（任意） | アラーム編集保存時 | 編集で自動オンにした割合・プレイリスト設定・音の変更・設定した入口 | アプリ動作中のみ | 既存（`sound_mode` は1.8.2、`sound_changed` は1.8.6、`via` は1.8.6） |
| `alarm_deleted` | — | アラーム削除時 | 離脱・整理行動 | アプリ動作中のみ | 既存 |
| `alarm_duplicated` | — | アラーム複製時 | 複製の利用 | アプリ動作中のみ | 既存 |
| `alarm_permission` | `status` string（authorized/denied/not_determined/request_failed/unknown） | 権限状態が変わったとき（永続化比較） | 許可率・拒否の影響 | アプリ動作中のみ | 既存 |
| `permission_banner_shown` | `status` string（denied/not_determined） | アラーム一覧の許可バナーを出した | 拒否済みユーザーへの気づき | アプリ動作中のみ | 1.8.3 |
| `permission_banner_tapped` | `status` string（denied/not_determined）, `step` string（sheet_shown/settings_opened・denied のみ）, `origin` string（list_banner/after_save） | 許可バナーのボタンを押した（`after_save` は保存後に自動で出したシート） | 許可への転換・入口別の効果 | アプリ動作中のみ | 1.8.3（`step` は1.8.3、`origin` は1.8.8） |
| `sound_thumbnail_changed` | `source` string（frame/photo/artwork）, `sound_kind` string（video/audio/music） | 音の画像を変えた | 自動の1枚をどれくらいの人が変えるか | アプリ動作中のみ | 1.8.9 |
| `share_card_shown` | `media` string（video/audio）, `duration_bucket` string, `auth_state` string（authorized/denied/not_determined/unknown）, `authorized` bool | 共有カードが開いた | 共有の入口 | 次回起動時に送信 | 1.8.9 |
| `share_alarm_created` | `seconds_from_open` int, `range_moved` bool, `range_length_bucket` string, `details_opened` bool, `repeat_kind` string | 共有カードでアラームを作った | カードの使われ方 | 次回起動時に送信 | 1.8.9 |
| `share_card_dismissed` | `seconds_from_open` int, `reason` string（later/swipe/permission/open_app）, `schedule_error` string（登録失敗時だけ・NSError.code） | 共有カードを閉じた | 離脱・アプリへ渡した | 次回起動時に送信 | 1.8.9 |
| `share_card_ingested` | `delay_bucket` string（under_1min/1_5min/5_30min/30min_1day/over_1day） | 本体が受け取り箱を取り込んだ | 受け渡しの遅れ | アプリ動作中のみ | 1.8.9 |
| `sound_import_landed` | `source` string（share/video/audio/music_library）, `destination` string（add_alarm/library） | 取り込みを保存したあとの着地先 | 取り込み後の導線 | アプリ動作中のみ | 1.8.3（`sound_import_landed` は1.8.9） |
| `silent_sound_blocked` | `level` string（silent/very_quiet）, `source` string（video/audio/share/existing/music_library）, `action` string（reselect/other_sound/use_anyway/fixed_existing） | 無音・ほぼ無音で保存を止めた／既存アラームを直した | 無音の取り込み | アプリ動作中のみ | 1.8.4（`source=music_library` は1.8.4） |
| `alarm_fired` | `was_app_foreground` bool, `hour` int, `is_repeating` bool, `detection` string（observer/reconcile/stopped）, `sound_mode` string | アラーム発火検知 | 実際に鳴ったか・プレイリストで鳴ったか・止めた記録から補った分 | アプリ動作中／起動時にも補完／停止時に補完 | 既存（`sound_mode` は1.8.2、`detection=stopped` と時刻は1.8.4） |
| `alarm_stopped` | `hour` int, `sound_mode` string | 本体アラームの停止（Intent） | 停止行動・プレイリストの継続 | **届く** | 既存（`sound_mode` は1.8.2、バッファ送信の時刻は1.8.4） |
| `alarm_snoozed` | `from` string（observer/reconcile） | スヌーズ待機への遷移 | スヌーズ行動 | アプリ動作中／起動時にも補完 | 既存 |
| `alarm_toggled` | `enabled` bool, `days_since_created` int + 共通プロパティ + 一覧の要約 | 一覧でオン・オフを切り替えた | オンオフの使われ方 | アプリ動作中のみ | 1.8.3 |
| `time_suggestion_shown` | `suggestions` string（HH:mm カンマ区切り） | 追加画面で時刻の候補を出した（1画面1回） | 候補の効果 | アプリ動作中のみ | 1.8.3 |
| `test_ring_scheduled` | `kind` string（own/backup）, `has_backup` bool | 「今すぐ鳴らす」「寝過ごし防止の音を試す」の登録成功時 | 試し鳴らしの利用率 | アプリ動作中のみ | 1.8.0（`has_backup` も1.8.0） |
| `test_ring_stopped` | `hour` int | 試し鳴らしの停止（Intent） | 試し鳴らしの完了率 | **届く** | 1.8.0 |
| `test_ring_alerted` | `kind` string（own/backup）, `wait_bucket` string（<2/2-4/4-7/7-15/15+）, `rendered` bool | 試しのアラームが実際に鳴り始めた（`alarmUpdates` の `.alerting`） | 押してから鳴るまでの時間・音作りの有無 | アプリ動作中のみ | 1.8.5 |
| `test_ring_failed` | `reason` string（not_authorized/denied/schedule_error/simulator）, `kind` string（own/backup） | 「今すぐ鳴らす」「寝過ごし防止の音を試す」の失敗時 | 鳴らせない理由（許可・拒否・登録失敗・シミュレータ） | アプリ動作中のみ | 1.8.1 |
| `backup_alarm_enabled` | `minutes` int | 寝過ごし防止をオンにして保存 | 寝過ごし防止の採用率 | アプリ動作中のみ | 1.8.0 |
| `backup_alarm_disabled` | `minutes` int（オフにする前の値） | 寝過ごし防止をオフにして保存 | 解除率 | アプリ動作中のみ | 1.8.0 |
| `backup_alarm_fired` | `snoozes_before` int（不明なら省略） | 寝過ごし防止の鳴動を監視で検知 | **補助指標**（アプリが開いていた場合のみ） | アプリ動作中のみ | 1.8.0 |
| `backup_alarm_stopped` | `minutes` int, `snoozes_before` int（不明なら省略）, `hour` int | 寝過ごし防止が鳴って停止された（Intent） | **主指標**: 実際に人を起こした回数・人数、スヌーズ回数 | **届く** | 1.8.0 |
| `backup_alarm_cancelled_by_stop` | — | 本体停止で寝過ごし防止が取り消された（Intent） | 締め切り前に止められた割合 | **届く** | 1.8.0 |
| `backup_loud_variant_generated` | `gain_db_bucket` string, `duration_bucket` string, `source` string（imported/preset）, `output_lufs_bucket` string, `duration_ms_bucket` string（under_500ms/500ms_1s/1_3s/3_10s/10_30s/over_30s） | 大きくした版の生成成功 | 生成品質・音源種別・出力音量・生成にかかる時間 | アプリ動作中のみ | 1.8.0（`output_lufs_bucket` は1.8.0、`duration_ms_bucket` は1.8.5） |
| `backup_loud_variant_failed` | `reason` string（unreadable_source/silent_source/render_failed/write_failed/source_missing） | 生成失敗（予備音を使用） | 生成失敗率 | アプリ動作中のみ | 1.8.0 |
| `volume_guide_opened` | `from` string（test_ring） | 音量案内を開いた | 案内の利用率 | アプリ動作中のみ | 1.8.0 |
| `update_prompt_shown` | `kind` string（required/recommended）, `current_build` int, `target_build` int | アップデート案内の表示 | 案内の到達 | アプリ動作中のみ | 1.8.0 |
| `update_prompt_tapped` | `kind` string | 「App Store で更新」タップ | 更新への遷移 | アプリ動作中のみ | 1.8.0 |
| `update_prompt_dismissed` | `kind` string（recommended） | おすすめを「あとで」/スワイプで閉じた | おすすめの受容 | アプリ動作中のみ | 1.8.0 |
| `sound_selected` | `kind` string（imported/preset/default）, `rank_bucket` string（1/2-3/4-10/11+） | サウンド選択で音を選んだ | 音の種類・並び順の影響 | アプリ動作中のみ | 1.8.0 |
| `playlist_created` | `track_count` int, `total_seconds_bucket` string（under_1min/1_5min/5_10min/10min）, `play_order` string（in_order/shuffle/one_random）, `transition` string（off/short/long/crossfade）, `source` string（library/sound_choice/suggestion/unlock） | プレイリストを新規作成 | プレイリスト作成者の割合・規模・再生設定・作成導線 | アプリ動作中のみ | 1.8.2（`play_order`/`transition` は1.8.1、`source` は1.8.1） |
| `playlist_suggestion_shown` | — | プレイリストの「作る1行」を出した | 提案の表示回数 | アプリ動作中のみ | 1.8.2 |
| `feature_unlock_shown` | `feature` string（playlist）, `trigger` string（second_import/existing_user）, `fired_before` bool | 機能の解放シートを出した | 解放の表示回数・きっかけ別の到達 | アプリ動作中のみ | 1.8.3（`trigger` は1.8.5、`fired_before` は1.8.6） |
| `feature_unlock_action` | `feature` string（playlist）, `action` string（create/later）, `trigger` string（second_import/existing_user） | 解放シートで選んだ行動 | 解放からの作成率・きっかけ別の成果 | アプリ動作中のみ | 1.8.3（`trigger` は1.8.5） |
| `playlist_apply_shown` | `source` string（unlock/suggestion）, `alarm_count_bucket` string（0/1/2-3/4-9/10+） | プレイリストを作ったあとの「使うアラームを選ぶ」を出した（0本で追加画面へ進むときも含む） | 作成後の設定導線の到達 | アプリ動作中のみ | 1.8.6 |
| `playlist_apply_action` | `action` string（apply/later/dismissed）, `selected_count` int | 「使うアラームを選ぶ」で選んだ行動 | 作成後の設定率・選んだ本数 | アプリ動作中のみ | 1.8.6 |
| `playlist_empty_viewed` | `source` string（library/sound_choice/suggestion）, `has_own_sounds` bool | 空のプレイリスト状態が表示されたとき（起動ごと・source ごと1回） | 空状態の到達と作成転換 | アプリ動作中のみ | 1.8.1 |
| `library_opened` | `via` string（tab/auto）, `own_sounds_bucket` string（0/1/2-4/5+）, `has_playlists` bool | ライブラリを前面にいる間に1回開いたとき | ライブラリを開いた人のうち取り込む人の割合・上の取り込みボタンの使われ方 | アプリ動作中のみ | 1.8.7 |
| `playlist_edited` | `play_order` string, `transition` string | プレイリストを編集 | 編集の利用・再生設定 | アプリ動作中のみ | 1.8.2（`play_order`/`transition` は1.8.1） |
| `playlist_render_failed` | `reason` string（no_tracks/too_long/render_failed/write_failed/missing_playlist） | プレイリストの書き出し失敗 | 失敗原因 | アプリ動作中のみ | 1.8.2 |
| `playlist_render_fallback` | — | 書き出し失敗時に1曲目／既定音で鳴らした | フォールバックの頻度 | アプリ動作中のみ | 1.8.2 |
| `playlist_reschedule_failed` | `reason` string（schedule_failed） | 次回分の再登録に失敗し、前のアラームを残した | 差し替え失敗の頻度 | アプリ動作中のみ | 1.8.2 |
| `alarm_sync_rescheduled` | `trigger` string（launch/foreground/edit/playlist/intent/deferred_retry）, `changed_count` int, `missing_count` int, `forced_count` int | 同期でアラームを作り直したとき（1回の同期につき1イベント） | 鳴り直しの原因（変更・未登録・強制）の切り分け | アプリ動作中／起動時にも送る | 1.8.1 |
| `alarm_orphan_cancelled` | `trigger` string, `count` int | 対応表に無いのに AlarmKit に残っていたアラーム（アプリに出ない・削除できない）を取り消したとき。停止直後と `intent` の同期では行わない | 「設定していないのに鳴る」不具合の影響と、修正の効果の確認 | アプリ動作中／起動時にも送る | 1.8.1 |
| `alarm_sync_deferred` | `trigger` string, `count` int | 発火した分の中なので次の同期まで延期したとき | 安全柵が効いた回数の確認 | アプリ動作中／起動時にも送る | 1.8.1 |
| `settings_opened` | — | 設定画面を開いた | 設定の利用 | アプリ動作中のみ | 1.8.2 |
| `support_contact_opened` | `method` string（mail/share/web）, `diagnostics_attached` bool | 問い合わせを開いた | 連絡手段の使われ方 | アプリ動作中のみ | 1.8.2 |
| `review_link_opened` | — | レビューを書くリンクを開いた | レビュー導線の利用 | アプリ動作中のみ | 1.8.2 |
| `first_alarm_followup_shown` | — | **1.8.6 で廃止**（過去データのみ）。初めての1回きりアラームのあとの提案を表示した | 提案の利用率 | — | 1.8.4（1.8.6 で廃止） |
| `first_alarm_followup_action` | `action` string（tomorrow/weekdays/everyday/ignored） | **1.8.6 で廃止**（過去データのみ）。提案を押した／無視した | 提案の効果測定 | — | 1.8.4（1.8.6 で廃止） |
| `ad_slot_eligible` | `slot` string（banner_sounds/banner_import/banner_alarm_list/interstitial_import_saved）, `allowed` bool, `reason` string（eligible/existing_user/version_unavailable/pro/first_week/quiet_hours/frequency_cap/forbidden_context/wrong_context）, `region` string（standard/limited） | 広告枠の判定時（`AdsConfig.isEnabled = false` でも送る） | 1.9.0 前に実際の表示機会を測る | アプリ動作中のみ | 1.9.0 |
| `sound_preview_played` | `source` string（select_tap/play_button/library） | サウンドの試聴（行タップ・再生ボタン・ライブラリ） | 試聴の入口ごとの使われ方 | アプリ動作中のみ | 既存（`source` は1.8.2） |
| `music_library_unavailable` | — | ミュージックライブラリで曲を選んだが取り込めなかった | 取り込めない曲の頻度 | アプリ動作中のみ | 1.8.4 |
| `control_opened` | `kind` string（list/add） | コントロールセンターのボタンから起動した | コントロール経由の利用 | アプリ動作中のみ | 1.8.4 |
| `alarm_editor_more_opened` | — | アラーム編集画面の「その他」を開いた | まとめた設定（スヌーズ・ラベル・やさしく鳴り始める）の利用 | アプリ動作中のみ | 1.8.4 |
| `alarm_skip_set` | `scope` string（day/selected/range）, `days` int, `alarm_count` int | 日付でアラームを休んだ（休みを付けたアラーム数） | 休みの使われ方（日・選択・期間） | アプリ動作中のみ | 1.8.2 |
| `alarm_skip_undone` | — | 休みを取り消した | 取り消しの頻度 | アプリ動作中のみ | 1.8.2 |
| `skip_all_set` | `preset` string（24h/7d/custom）, `alarm_count` int | すべてのアラームを休んだ（3d は 1.8.6 で廃止・#332） | 全体の休みの使われ方 | アプリ動作中のみ | 1.8.2 |
| `skip_all_sheet_opened` | — | 「しばらく鳴らさない」のシートを開いた（#332） | 開いた人のうち設定した割合 | アプリ動作中のみ | 1.8.6 |
| `skip_all_undone` | — | 全体の休みを取り消した | 取り消しの頻度 | アプリ動作中のみ | 1.8.2 |
| `holiday_skip_toggled` | `enabled` bool | 「祝日は鳴らさない」を切り替えた | 祝日スキップの利用率 | アプリ動作中のみ | 1.8.2 |
| `holiday_ring_override` | — | 「この祝日は鳴らす」を切り替えた | 祝日に出勤する人の利用 | アプリ動作中のみ | 1.8.2 |
| `custom_sound_imported` | `source` string（video/audio/share/music_library）, `peak_db_bucket` string, `gain_db_bucket` string, `lufs_bucket` string（取り込み前のLUFS区分）, `share_media` string（audio/video・共有経路のみ）, `volume_notice_shown` bool（+3dB以上上げたか）, `processing_ms_bucket` string（under_300ms/300_1000ms/1_3s/3_10s/over_10s・#399） | カスタムサウンド取り込み成功 | 取り込み経路・音量・待ち時間 | アプリ動作中のみ | 既存（`lufs_bucket` は1.8.0、`volume_notice_shown` は1.8.3、`source=share` と `share_media` は1.8.3、`processing_ms_bucket` は1.8.9） |
| `sound_analyzed` | `content_kind` string（singing/instrumental/voice/cat/dog/bird/nature/other/unknown）, `bpm_bucket` string（<80/80-100/100-120/120-140/140+/none）, `trigger` string（import/backfill）, `source` string（video/audio/share/music_library・import のみ） | 取り込んだ音を端末内で判定した（既存の音は後から） | 音の種類・テンポ・取り込み経路 | アプリ動作中のみ | 1.8.6 |
| `video_import_started` | `source` string（photo_library/file） | 動画取り込み開始 | 動画経路 | アプリ動作中のみ | 既存 |
| `video_import_failed` | `reason` string（安定識別子） | 動画取り込み失敗 | 失敗原因 | アプリ動作中のみ | 既存 |
| `sound_picker_recent_used` | — | **送られなくなった**（#123 で「最近使った」を削除） | （過去データのみ） | — | 既存・1.8.0で停止 |
| `bedside_entered` | `layout` string, `theme` string, `hour` int, `entry` string（settings） | ベッドサイドモード開始 | ナイトモード利用 | アプリ動作中のみ | 既存（`entry` は1.8.2） |
| `bedside_exited` | `duration_bucket` string, `exit_method` string | ベッドサイドモード終了 | 滞在・退出導線 | アプリ動作中のみ | 既存 |
| `bedside_setting_changed` | `setting` string, `value` string/number/bool | ベッドサイド設定変更 | 設定の好み | アプリ動作中のみ | 既存 |
| `onboarding_step_viewed` | `step` string（intro/loop/permission/source） | オンボ各場面の表示 | 離脱位置 | アプリ動作中のみ | 既存 |
| `onboarding_source_selected` | `source` string（video/audio/preset/later） | 音の取得元を選択 | 入口の選択 | アプリ動作中のみ | 既存 |
| `onboarding_completed` | `source` string, `permission_granted` bool | オンボ完了 | 完了率 | アプリ動作中のみ | 既存 |
| `review_requested` | — | OS のレビュー依頼を実行 | レビュー依頼の効果 | アプリ動作中のみ | 既存 |
| `review_request_blocked` | `reason` string（below_threshold/already_requested_version/post_fire） | 依頼が抑制された | 抑制理由 | アプリ動作中のみ | 既存 |

## アラーム履歴（#241）

`alarm_created` / `alarm_edited` / `alarm_deleted` / `alarm_duplicated` / `alarm_fired` / `alarm_stopped` / `alarm_snoozed` / `alarm_toggled` には、分かる経路で次の共通プロパティを付けます。

| プロパティ | 型 | 中身 |
|---|---|---|
| `alarm_uid` | string | アラームごとのランダム UUID（端末内で発行、ユーザー・端末 ID とは無関係） |
| `alarm_time` | string | アラームの時刻（HH:mm・24時間） |
| `repeat_days` | string | 繰り返し曜日（例 `1,2,3,4,5`、一回きりは空） |
| `local_time` | string | 出来事の現地時刻（HH:mm・5分切り捨て） |
| `local_weekday` | int | 出来事の曜日（1=日〜7=土） |
| `tz_offset_min` | int | タイムゾーンオフセット（分） |
| `history_schema` | int | 形式の版（今回は1） |

`alarm_created` / `alarm_edited` / `alarm_toggled` には、操作前の一覧要約（`list_on_count` / `list_off_count` / `list_on_times` / `list_off_times`、時刻は整列済み・最大20件）も付けます。`alarm_created` は `suggestion_index` / `seconds_to_save`、`alarm_edited` は `prev_alarm_time` も付けます。ラベル・音の名前・プレイリスト名は送りません。

同じ内容を App Group の `alarm_history.jsonl` にも残します（`local_time` は分単位、最大5,000行、古い順に削除）。このファイルは送信しません。

## 音量の基準（#134）

- 取り込み時（普段の音）: **−14 LUFS** にそろえる。上げる場合はピーク −1 dBFS を超えない範囲まで（リミッタは使わない）。下げる場合はそのまま下げる。
- 寝過ごし防止の音: **元の音 +6 LU 以上**を保証し、音をつぶさない範囲でできるだけ大きく、**上限 −8 LUFS**。ピークを −1 dBFS にそろえるゲインから +1.5 dB ずつ上げ、平均ゲイン低減が 1.5 dB を超えるか −8 LUFS に達したら手前の段を採る。+6 LU に届かない場合だけ低減上限を超えて上げる。生成方式の版（`LoudVariantGenerator.version = 3`）が古い `.loud.caf` は次の同期で作り直す。
- 元の取り込み音源は書き換えない。すでに取り込んだ音には適用しない。

## ユーザープロパティ

起動時（および音源の秒数バックフィル時）に送ります。`first_install_build` は `AppTransaction` が取れたときだけ送ります。

| プロパティ | 型 | 意味 | 追加版 |
| --- | --- | --- | --- |
| `custom_sound_count` | int | 取り込んだ音源の数 | 既存 |
| `alarm_count` | int | アラームの数 | 既存 |
| `first_install_version` | string | 初回インストール時のマーケティングバージョン | 既存 |
| `sound_total_seconds_bucket` | string | 取り込み音源の合計秒数の区分 | 既存 |
| `sound_max_seconds_bucket` | string | 最長の取り込み音源の秒数区分 | 既存 |
| `backup_alarm_count` | int | 寝過ごし防止がオンのアラーム数 | 1.8.0 |
| `backup_early_access` | bool | 先行公開の権利を持っているか | 1.8.0 |
| `playlist_count` | int | 作成したプレイリストの数 | 1.8.2 |
| `playlist_early_access` | bool | プレイリスト先行公開の権利を持っているか | 1.8.2 |
| `has_music_sound` | bool | 歌（singing）か歌の無い曲（instrumental）の音がある | 1.8.6 |
| `has_voice_sound` | bool | 声（voice）の音がある | 1.8.6 |
| `has_animal_sound` | bool | 猫・犬・鳥のいずれかの音がある | 1.8.6 |
| `first_install_build` | int（取れなければ送らない） | 最初にインストールしたビルド番号（`CFBundleVersion`） | 1.8.0 |
| `is_internal` | bool | DEBUG opt-in の内部利用（PostHog 側で除外） | 既存 |
| `build_type` | string（debug） | DEBUG ビルドの super property | 既存 |

## 全イベント共通のプロパティ（super property・#291）

イベントごとではなく、すべてのイベントに自動で付く値です。`register` で登録し、起動時と外観が変わったとき（`colorScheme` の変化）に更新します。

| プロパティ | 型 | 意味 | 追加版 |
| --- | --- | --- | --- |
| `ui_appearance` | string（light / dark） | 端末の外観。個人を特定しない | 1.8.5 |

## OOUI 再設計（#160 / 1.8.1）

- `alarm_created` / `alarm_edited` の `sound_mode` は、アラームの `playlistID` とプレイリストの `playOrder` から導出します（`single` / `playlist_order` / `playlist_shuffle` / `playlist_random`）。
- `fade_in` はアラームの「やさしく鳴り始める」です（off/5/15/30）。旧バージョンの 10/60 は読み込み時に 15/30 へ移行し、未知の値は off になります（#181）。
- `gap_fade` / `end_fade` は削除しました。曲のつなぎ方はプレイリストの `transition`、末尾フェードは書き出し時に常に 0.5 秒です。
- `playlist_created` / `playlist_edited` の `play_order` / `transition` で、プレイリスト側の再生設定を測ります。

## プレイリスト空状態（#183 / 1.8.1）

- `playlist_empty_viewed` は、プレイリストが0件のときに説明・作成ボタン・（自分の音が0件なら）取り込み案内を表示した時点で送ります。再描画やタブ切り替えでは増やさず、**起動ごと・source ごとに1回**です。
- 「空の状態を見た人のうち作った人の割合」は、`playlist_empty_viewed.source` と `playlist_created.source` を同じ source で絞り、**ユニークユーザー（またはセッション）**で割ります。
  - 1回の起動で複数のプレイリストを作ると `playlist_created` は複数回送られるため、イベント数の単純な割り算ではなく、ユニーク数で見ます。
  - `has_own_sounds` で「自分の音がある人／ない人」に層別できます。

## ライブラリを開く（#339 / 1.8.7）

- `library_opened` は、**前面にいる間に1回**だけ送ります。アプリが裏に回ったらリセットし、次に前面でライブラリを開いたらまた1回です。タブを行き来するたびには送りません。
- 見方: **ライブラリを開いた人のうち、同じ前面の間に `sound_import_landed`（source=video/audio/music_library）がある人の割合**で、上の取り込みボタンの使われ方を見ます。
- `via` は `tab`（ユーザーがタブを押した）/ `auto`（アプリが切り替えた）です。`own_sounds_bucket` は取り込んだ自分の音の数（0 / 1 / 2-4 / 5+）です。

## 保存後の許可案内（#383 / 1.8.8）

- アラームの保存後に自動で出す案内は、`permission_banner_tapped` の `origin=after_save` で見分けます（一覧の1行は `list_banner`）。
- 出すのは、denied のとき一度だけです。`authorized` になったら記録を消すので、また denied に戻ればもう一度だけ出ます。notDetermined のときはシステムの許可ダイアログを出します。
- 効果は次の3つで見ます。
  1. 最初の流れで許可しなかった人のうち、3日以内に鳴った割合（1.8.7 は29%）。
  2. `alarm_permission` が `authorized` に変わった人の数。
  3. `after_save` の `settings_opened` から、`authorized` になった割合。

## プレイリスト先行公開（#151 / 1.8.2）

4週間の先行公開で使われ方を測るための指標です。

- **作成者の割合**: `playlist_created` を送ったユーザー / 起動ユーザー。
- **プレイリストで鳴った回数**: `alarm_fired` / `alarm_stopped` の `sound_mode` が `playlist_*` のイベント数。
- **2週後も使っている人**: `alarm_fired` の `sound_mode` が `playlist_*` のユーザーのうち、2週間後も同じイベントを送っている人の割合。
- コホート: ユーザープロパティ `playlist_count` / `playlist_early_access`。
- 書き出し品質: `playlist_render_failed` / `playlist_render_fallback`。

## 主指標と補助指標（寝過ごし防止）

- **主指標**: `backup_alarm_stopped`（Intent 経由・アプリが閉じていても届く）。`minutes` / `snoozes_before` / `hour` で、実際に止められた回数・スヌーズ回数を測る。
- **補助指標**: `backup_alarm_fired`（監視経由・アプリが開いているときだけ）。取りこぼしがあるため、主指標には使わない。
- 採用率: `alarm_created` / `alarm_edited` の `backup_minutes`（0 = オフ）と `backup_alarm_enabled` / `backup_alarm_disabled`。
- 継続比較: ユーザープロパティ `backup_alarm_count` / `backup_early_access` でコホートを分ける。

## 同期ログ（#163 / DEBUG）

- 同期が完了するたびに、`trigger`（launch / foreground / edit / playlist / intent / deferred_retry）・時刻・作り直し件数・延期件数・理由別件数を App Group のリングバッファに最新50件残します。
- DEBUG ビルドでは「ライブラリ → 開発者向け → 同期ログ」から確認できます（本番ビルドには出ません）。
- バックグラウンド起動直後の同期は、直近30秒以内に停止 Intent が動いていれば `intent` として記録します。

## 送られなくなったもの（#122 / #123）

- `sound_picker_recent_used`: #123 で「最近使った」セクションを削除したため、**送られなくなりました**（イベント名は互換のため enum に残置）。
- 音の大きさ表示（`loudness_*`）: 専用の計測イベント・プロパティは元々ありません。画面から削除済み。
- オン/オフ切り替え（`alarm_enabled`）: 計測イベントではなく画面文言でした。編集画面から削除済み。
- `test_ring_volume_note`: 画面文言（一度だけの注記）で、計測イベントではありません。削除済み。
