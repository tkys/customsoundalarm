import Testing
import Foundation
@testable import CustomSoundAlarm

/// 画面に出る文言の回帰（#119）。
struct LocalizationCopyTests {

    @Test
    func noFinalAlarmCopyRemainsInLocalizableStrings() throws {
        for language in ["en", "ja"] {
            let path = try #require(
                Bundle.main.path(
                    forResource: "Localizable",
                    ofType: "strings",
                    inDirectory: nil,
                    forLocalization: language
                ),
                "Localizable.strings for \(language)"
            )
            let strings = try #require(
                NSDictionary(contentsOfFile: path) as? [String: String]
            )
            for (key, value) in strings {
                #expect(!value.contains("最終アラーム"), "\(language) \(key): \(value)")
                #expect(!value.lowercased().contains("final alarm"), "\(language) \(key): \(value)")
            }
        }
    }

    @Test
    func oversleepGuardCopyExists() throws {
        let path = try #require(
            Bundle.main.path(
                forResource: "Localizable",
                ofType: "strings",
                inDirectory: nil,
                forLocalization: "ja"
            )
        )
        let strings = try #require(NSDictionary(contentsOfFile: path) as? [String: String])
        #expect(strings["backup_alarm_toggle"] == "寝過ごし防止")
        #expect(strings["backup_alarm_row_badge"] == "寝過ごし防止あり")
        #expect(strings["backup_alarm_title_fmt"] == "寝過ごし防止：%@")
    }

    // MARK: - #197 休みの回数表記

    private static let languages = [
        "en", "ja", "fr", "de", "es", "pt-BR", "it", "nl", "ko", "zh-Hans", "ar", "pl", "cs", "tr"
    ]

    private func strings(for language: String) throws -> [String: String] {
        let path = try #require(
            Bundle.main.path(
                forResource: "Localizable",
                ofType: "strings",
                inDirectory: nil,
                forLocalization: language
            ),
            "Localizable.strings for \(language)"
        )
        return try #require(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    private func stringsDict(for language: String) throws -> [String: Any] {
        let path = try #require(
            Bundle.main.path(
                forResource: "Localizable",
                ofType: "stringsdict",
                inDirectory: nil,
                forLocalization: language
            ),
            "Localizable.stringsdict for \(language)"
        )
        return try #require(NSDictionary(contentsOfFile: path) as? [String: Any])
    }

    @Test
    func skipAllEndTimeUsesOneArgumentInEveryLanguage() throws {
        let expected = [
            "en": "until %@",
            "ja": "%@ まで",
            "fr": "jusqu’à %@",
            "de": "bis %@",
            "es": "hasta el %@",
            "pt-BR": "até %@",
            "it": "fino a %@",
            "nl": "tot %@",
            "ko": "%@ 까지",
            "zh-Hans": "至 %@",
            "ar": "حتى %@",
            "pl": "do %@",
            "cs": "do %@",
            "tr": "%@ tarihine kadar",
        ]
        for language in Self.languages {
            let strings = try strings(for: language)
            #expect(
                strings["skip_all_row_fmt"] == expected[language],
                "\(language): \(strings["skip_all_row_fmt"] ?? "nil")"
            )
        }
    }

    @Test
    func skipAllButtonsSayWhatHappensInEveryLanguage() throws {
        // 押すと何が起きるかを言う（#332）。長さだけの名前に戻さない。
        let expected = [
            "en": ("Rest for 24 hours", "Rest for 7 days"),
            "ja": ("24時間 鳴らさない", "7日間 鳴らさない"),
            "fr": ("Suspendre 24 h", "Suspendre 7 jours"),
            "de": ("24 Stunden pausieren", "7 Tage pausieren"),
            "es": ("Pausar 24 horas", "Pausar 7 días"),
            "pt-BR": ("Pausar 24 horas", "Pausar 7 dias"),
            "it": ("Sospendi 24 ore", "Sospendi 7 giorni"),
            "nl": ("24 uur pauzeren", "7 dagen pauzeren"),
            "ko": ("24시간 울리지 않기", "7일 울리지 않기"),
            "zh-Hans": ("24小时不响", "7天不响"),
            "ar": ("إيقاف 24 ساعة", "إيقاف 7 أيام"),
            "pl": ("Wstrzymaj na 24 godziny", "Wstrzymaj na 7 dni"),
            "cs": ("Pozastavit na 24 hodin", "Pozastavit na 7 dní"),
            "tr": ("24 saat ara ver", "7 gün ara ver"),
        ]
        let until = [
            "en": "no alarms until then",
            "ja": "まで鳴りません",
            "fr": "aucune alarme d’ici là",
            "de": "bis dahin kein Alarm",
            "es": "sin alarmas hasta entonces",
            "pt-BR": "sem alarmes até lá",
            "it": "nessuna sveglia fino ad allora",
            "nl": "geen alarm tot dan",
            "ko": "그때까지 울리지 않습니다",
            "zh-Hans": "在此之前不会响",
            "ar": "لا منبهات حتى ذلك الحين",
            "pl": "bez alarmów do tego czasu",
            "cs": "žádný budík do té doby",
            "tr": "o zamana kadar alarm yok",
        ]
        for language in Self.languages {
            let strings = try strings(for: language)
            let expectedButtons = try #require(expected[language])
            #expect(
                strings["skip_all_24h"] == expectedButtons.0,
                "\(language): \(strings["skip_all_24h"] ?? "nil")"
            )
            #expect(
                strings["skip_all_7d"] == expectedButtons.1,
                "\(language): \(strings["skip_all_7d"] ?? "nil")"
            )
            #expect(
                strings["skip_all_until"] == until[language],
                "\(language): \(strings["skip_all_until"] ?? "nil")"
            )
            #expect(strings["skip_all_3d"] == nil, "\(language): 3日間は廃止（#332）")
            #expect(strings["skip_all_active_fmt"] == nil, "\(language): 本数付きの帯は廃止（#332）")
        }
    }

    @Test
    func englishPlaylistApplyConfirmChangesForOneAndTwoAlarms() throws {
        let enPath = try #require(
            Bundle.main.path(forResource: "en", ofType: "lproj")
        )
        let enBundle = try #require(Bundle(path: enPath))
        let format = enBundle.localizedString(
            forKey: "playlist_apply_confirm_fmt",
            value: nil,
            table: nil
        )
        let one = String(
            format: format,
            locale: Locale(identifier: "en"),
            arguments: [1]
        )
        let two = String(
            format: format,
            locale: Locale(identifier: "en"),
            arguments: [2]
        )
        #expect(one == "Ring on 1 alarm")
        #expect(two == "Ring on 2 alarms")
        #expect(one != two)
    }

    @Test
    func playlistApplyConfirmHasThePluralCategoriesOfEachLanguage() throws {
        let required: [String: [String]] = [
            "en": ["one", "other"],
            "ja": ["other"],
            "fr": ["one", "other"],
            "de": ["one", "other"],
            "es": ["one", "other"],
            "pt-BR": ["one", "other"],
            "it": ["one", "other"],
            "nl": ["one", "other"],
            "ko": ["other"],
            "zh-Hans": ["other"],
            "ar": ["zero", "one", "two", "few", "many", "other"],
            "pl": ["one", "few", "many", "other"],
            "cs": ["one", "few", "many", "other"],
            "tr": ["one", "other"],
        ]
        for language in Self.languages {
            let dict = try stringsDict(for: language)
            let entry = try #require(
                dict["playlist_apply_confirm_fmt"] as? [String: Any],
                "\(language): missing playlist_apply_confirm_fmt"
            )
            #expect(
                entry["NSStringLocalizedFormatKey"] as? String == "%#@alarms@",
                "\(language)"
            )
            let variants = try #require(entry["alarms"] as? [String: Any], "\(language): alarms")
            #expect(
                variants["NSStringFormatSpecTypeKey"] as? String == "NSStringPluralRuleType",
                "\(language)"
            )
            #expect(variants["NSStringFormatValueTypeKey"] as? String == "d", "\(language)")
            for category in required[language] ?? ["other"] {
                #expect(
                    variants[category] is String,
                    "\(language): missing \(category)"
                )
            }
        }
    }

    @Test
    func playlistUnlockSummaryHasCountAndDurationInEveryLanguage() throws {
        let expected = [
            "en": "%1$d tracks · %2$@",
            "ja": "%1$d曲 %2$@",
            "fr": "%1$d pistes · %2$@",
            "de": "%1$d Titel · %2$@",
            "es": "%1$d pistas · %2$@",
            "pt-BR": "%1$d faixas · %2$@",
            "it": "%1$d brani · %2$@",
            "nl": "%1$d nummers · %2$@",
            "ko": "%1$d곡 · %2$@",
            "zh-Hans": "%1$d 首 · %2$@",
            "ar": "%1$d مقاطع · %2$@",
            "pl": "%1$d utworów · %2$@",
            "cs": "%1$d skladeb · %2$@",
            "tr": "%1$d parça · %2$@",
        ]
        for language in Self.languages {
            let strings = try strings(for: language)
            #expect(
                strings["playlist_unlock_summary_fmt"] == expected[language],
                "\(language): \(strings["playlist_unlock_summary_fmt"] ?? "nil")"
            )
        }
    }

    @Test
    func pausedRowCopyExistsInEveryLanguage() throws {
        for language in Self.languages {
            let strings = try strings(for: language)
            #expect(
                strings["skip_resume"]?.isEmpty == false,
                "\(language): missing skip_resume"
            )
            let a11y = try #require(
                strings["skip_row_paused_a11y_fmt"],
                "\(language): missing skip_row_paused_a11y_fmt"
            )
            #expect(a11y.contains("%@"), "\(language): \(a11y)")
        }
    }

    @Test
    func repeatSummarySkipsUseEveryLanguage() throws {
        let holiday = [
            "en": "holidays excluded",
            "ja": "祝日を除く",
            "fr": "jours fériés exclus",
            "de": "Feiertage ausgenommen",
            "es": "festivos excluidos",
            "pt-BR": "feriados excluídos",
            "it": "festività escluse",
            "nl": "feestdagen uitgesloten",
            "ko": "공휴일 제외",
            "zh-Hans": "不含节假日",
            "ar": "بدون العطلات",
            "pl": "bez świąt",
            "cs": "bez svátků",
            "tr": "tatiller hariç",
        ]
        let skipDays = [
            "en": "%d days off",
            "ja": "%d日休み",
            "fr": "%d jours de pause",
            "de": "%d Tage Pause",
            "es": "%d días de pausa",
            "pt-BR": "%d dias de pausa",
            "it": "%d giorni di pausa",
            "nl": "%d dagen pauze",
            "ko": "%d일 쉼",
            "zh-Hans": "休%d天",
            "ar": "%d أيام راحة",
            "pl": "%d dni przerwy",
            "cs": "%d dní pauzy",
            "tr": "%d gün ara",
        ]
        for language in Self.languages {
            let strings = try strings(for: language)
            #expect(
                strings["repeat_summary_holiday_suffix"] == holiday[language],
                "\(language): \(strings["repeat_summary_holiday_suffix"] ?? "nil")"
            )
            #expect(
                strings["repeat_summary_skip_days_fmt"] == skipDays[language],
                "\(language): \(strings["repeat_summary_skip_days_fmt"] ?? "nil")"
            )
        }
    }

    @Test
    func japaneseSkipCopyMatchesTheReviewedWording() throws {
        let strings = try strings(for: "ja")
        #expect(strings["skip_all_button"] == "しばらく鳴らさない")
        #expect(strings["skip_all_title"] == "しばらく鳴らさない")
        #expect(strings["skip_alarms_intent"] == "しばらく鳴らさない")
        #expect(strings["skip_apply"] == "鳴らさない")
        #expect(strings["skip_all_24h"] == "24時間 鳴らさない")
        #expect(strings["skip_all_7d"] == "7日間 鳴らさない")
        #expect(strings["skip_all_row_fmt"] == "%@ まで")
        #expect(strings["skip_all_until"] == "まで鳴りません")
        #expect(strings["skip_all_more_fmt"] == "ほか%d本")
        #expect(strings["skip_resume"] == "再開")
        #expect(strings["skip_row_paused_a11y_fmt"] == "鳴りません、%@ まで。")
        #expect(strings["skip_row_skip_fmt"] == "%@ は鳴らさない")
        #expect(strings["skip_row_undo"] == "元に戻す")
        #expect(strings["skip_row_summary_fmt"] == "%@ は鳴らさない・次は %@")
        #expect(strings["skip_row_summary_no_next_fmt"] == "%@ は鳴らさない")
        #expect(strings["holiday_next_skipped"] == "%@ は鳴らさない")
        #expect(strings["holiday_skip_section_title"] == "鳴らさない日")
        #expect(strings["skip_dates_title"] == "日付を選ぶ")
        #expect(strings["skip_dates_selected"] == "鳴らさない日")
        #expect(strings["skip_dates_empty"] == "鳴らさない日はありません")
        #expect(strings["skip_result_section_title"] == "この先、鳴らない日")
        #expect(strings["skip_result_off"] == "鳴らない")
        #expect(strings["skip_result_on"] == "鳴る")
        #expect(strings["skip_result_picked"] == "選んだ日")
        #expect(strings["skip_result_more"] == "もっと見る")
        #expect(strings["skip_result_remove"] == "外す")
        #expect(strings["repeat_summary_holiday_and_days_fmt"] == "祝日と%d日を除く")
        #expect(strings["repeat_summary_days_only_fmt"] == "%d日を除く")
        #expect(strings["skip_result_footer"] == "鳴る曜日に当たる祝日だけを出しています")
        #expect(strings["skip_row_toast_skipped_fmt"] == "%@ は鳴らしません")
        #expect(strings["skip_row_toast_undone_fmt"] == "%@ は鳴らします")
    }

    @Test
    func nextRingAnnouncementExistsInEveryLanguage() throws {
        for language in Self.languages {
            let strings = try strings(for: language)
            let format = try #require(
                strings["alarm_will_ring_on_weekday_fmt"],
                "\(language): missing alarm_will_ring_on_weekday_fmt"
            )
            #expect(format.contains("%1$@"), "\(language): \(format)")
            #expect(format.contains("%2$@"), "\(language): \(format)")
        }
    }
}
