import Testing
import Foundation
@testable import CustomSoundAlarm

/// 11 言語の追加（#149）で、キーの欠け・空文字・書式指定子の取り違え・
/// 「無料」等の断定表現が混ざらないようにする回帰テスト。
struct LocalizationCompletenessTests {

    private static let languages = [
        "en", "ja", "fr", "de", "es", "pt-BR", "it", "nl", "ko", "zh-Hans", "ar", "pl", "cs", "tr"
    ]

    private static let addedLanguages = [
        "fr", "de", "es", "pt-BR", "it", "nl", "ko", "zh-Hans", "ar", "pl", "cs"
    ]

    /// 音量ガイドの設定名は scripts/site/i18n_pages.py の用語集に合わせる。
    private static let volumeGuideTerms: [String: [String]] = [
        "fr": ["Réglages", "Sons et vibrations", "Sonnerie et alertes"],
        "de": ["Einstellungen", "Töne & Haptik", "Klingel- und Hinweistöne"],
        "es": ["Ajustes", "Sonidos y vibraciones", "Tonos y avisos"],
        "pt-BR": ["Ajustes", "Sons e Tátil", "Toques e Alertas"],
        "it": ["Impostazioni", "Suoni e feedback aptico", "Suoneria e avvisi"],
        "nl": ["Instellingen", "Geluiden en voelbare feedback", "Beltoon en meldingen"],
        "ko": ["설정", "사운드 및 햅틱", "벨소리 및 알림"],
        "zh-Hans": ["设置", "声音与触感", "铃声和提醒"],
        "ar": ["الإعدادات", "الأصوات والحس اللمسي", "النغمات والتنبيهات"],
        "pl": ["Ustawienia", "Dźwięki i haptyka", "Dzwonek i alerty"],
        "cs": ["Nastavení", "Zvuky a haptika", "Vyzvánění a upozornění"],
    ]

    private func strings(for language: String, resource: String = "Localizable") throws -> [String: String] {
        let path = try #require(
            Bundle.main.path(
                forResource: resource,
                ofType: "strings",
                inDirectory: nil,
                forLocalization: language
            ),
            "\(resource).strings for \(language)"
        )
        return try #require(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    private func stringsDictKeys(for language: String) throws -> Set<String> {
        guard let path = Bundle.main.path(
            forResource: "Localizable",
            ofType: "stringsdict",
            inDirectory: nil,
            forLocalization: language
        ) else {
            return []
        }
        let dict = try #require(
            NSDictionary(contentsOfFile: path) as? [String: Any],
            "\(language) Localizable.stringsdict should parse"
        )
        return Set(dict.keys)
    }

    private func formatSpecifiers(in value: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"%(?:\d+\$)?(?:ld|d|@|%)"#)
        let range = NSRange(value.startIndex..., in: value)
        return regex.matches(in: value, range: range).compactMap {
            Range($0.range, in: value).map { String(value[$0]) }
        }
    }

    @Test
    func everyLanguageHasTheSameNonEmptyKeysAsEnglish() throws {
        let english = try strings(for: "en")
        #expect(english.count >= 170)
        let englishKeys = Set(english.keys)
            .union(try stringsDictKeys(for: "en"))

        for language in Self.languages {
            let localized = try strings(for: language)
            let localizedKeys = Set(localized.keys)
                .union(try stringsDictKeys(for: language))
            let missing = englishKeys.subtracting(localizedKeys).sorted()
            let extra = localizedKeys.subtracting(englishKeys).sorted()
            #expect(missing.isEmpty, "\(language) に足りないキー: \(missing)")
            #expect(extra.isEmpty, "\(language) に余分なキー: \(extra)")

            for (key, value) in localized {
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "\(language) \(key) が空")
            }
        }
    }

    /// 共有の拡張とウィジェットも、全言語に en と同じキーがそろっている（#377 / #398）。
    @Test
    func extensionKeysMatchEnglishInEveryLanguage() throws {
        let plugIns = Bundle.main.bundleURL.appendingPathComponent("PlugIns")
        for name in ["ShareExtension.appex", "CustomSoundAlarmWidget.appex"] {
            let bundle = try #require(
                Bundle(url: plugIns.appendingPathComponent(name)),
                "\(name) が見つからない"
            )
            let english = try strings(in: bundle, language: "en")
            let languages = bundle.localizations.filter { $0 != "en" && $0 != "Base" }
            #expect(!languages.isEmpty, "\(name) に en 以外の言語がない")
            for language in languages {
                let translated = try strings(in: bundle, language: language)
                let missing = Set(english.keys)
                    .subtracting(translated.keys)
                    .sorted()
                #expect(
                    missing.isEmpty,
                    "\(name) \(language) に足りないキー: \(missing)"
                )
            }
        }
    }

    private func strings(in bundle: Bundle, language: String) throws -> [String: String] {
        let path = try #require(
            bundle.path(
                forResource: "Localizable",
                ofType: "strings",
                inDirectory: nil,
                forLocalization: language
            ),
            "\(bundle.bundleURL.lastPathComponent) Localizable.strings for \(language)"
        )
        return try #require(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    @Test
    func pluralDeleteMessageExistsInEveryLanguage() throws {
        for language in Self.languages {
            let keys = try stringsDictKeys(for: language)
            #expect(
                keys.contains("playlist_delete_message_count_fmt"),
                "\(language) missing playlist_delete_message_count_fmt in stringsdict"
            )
        }
    }

    @Test
    func formatSpecifiersMatchEnglish() throws {
        let english = try strings(for: "en")

        for language in Self.languages {
            let localized = try strings(for: language)
            for (key, englishValue) in english {
                guard let value = localized[key] else { continue }
                #expect(formatSpecifiers(in: value).sorted() == formatSpecifiers(in: englishValue).sorted(),
                        "\(language) \(key): 書式指定子が en と不一致（\(value)）")
            }
        }
    }

    @Test
    func addedLanguagesUseTheSiteGlossaryForTheVolumeGuide() throws {
        for language in Self.addedLanguages {
            let localized = try strings(for: language)
            let step = try #require(localized["volume_guide_step1"])
            for term in Self.volumeGuideTerms[language] ?? [] {
                #expect(step.contains(term), "\(language) volume_guide_step1 に「\(term)」がない: \(step)")
            }
        }
    }

    @Test
    func copyDoesNotClaimSomethingIsFreeOrAbsolute() throws {
        // 「無料」「絶対」等は審査・景表法の観点で避ける（#149）。
        let banned = [
            "free", "無料", "gratis", "gratuit", "kostenlos", "grátis", "gratuito",
            "免费", "免費", "무료", "مجان", "darmow", "zdarma",
            "絶対", "必ず", "perfect", "完璧"
        ]

        for language in Self.languages {
            let localized = try strings(for: language)
            for (key, value) in localized {
                let lowercased = value.lowercased()
                for word in banned {
                    #expect(!lowercased.contains(word.lowercased()),
                            "\(language) \(key) に断定・無料表現「\(word)」: \(value)")
                }
            }
        }
    }

    @Test
    func onboardingSourceLabelsSayWhereTheSoundComesFrom() throws {
        // #357: 記号を「どこから取るか」に合わせ、文言もそろえる（13言語ぶん固定）。
        let expected: [String: [String: String]] = [
            "en": ["video": "Videos in Photos", "audio": "Audio in Files", "preset": "Try an app sound"],
            "ja": ["video": "写真の動画から", "audio": "ファイルの音から", "preset": "アプリの音で試す"],
            "de": ["video": "Videos in Fotos", "audio": "Audio in Dateien", "preset": "App-Sound testen"],
            "fr": ["video": "Vidéos dans Photos", "audio": "Audio dans Fichiers", "preset": "Essayer un son de l'app"],
            "es": ["video": "Vídeos en Fotos", "audio": "Audio en Archivos", "preset": "Probar un sonido de la app"],
            "it": ["video": "Video in Foto", "audio": "Audio in File", "preset": "Prova un suono dell'app"],
            "pt-BR": ["video": "Vídeos no Fotos", "audio": "Áudio no Arquivos", "preset": "Testar um som do app"],
            "nl": ["video": "Video's in Foto's", "audio": "Audio in Bestanden", "preset": "Probeer een app-geluid"],
            "pl": ["video": "Filmy w Zdjęciach", "audio": "Audio w Plikach", "preset": "Wypróbuj dźwięk z aplikacji"],
            "cs": ["video": "Videa ve Fotkách", "audio": "Zvuk v Souborech", "preset": "Vyzkoušet zvuk z aplikace"],
            "ko": ["video": "사진 앱의 동영상", "audio": "파일 앱의 오디오", "preset": "앱 사운드로 시험하기"],
            "zh-Hans": ["video": "“照片”中的视频", "audio": "“文件”中的音频", "preset": "试试 App 内的声音"],
            "ar": ["video": "فيديوهات في الصور", "audio": "صوت في الملفات", "preset": "جرّب صوتًا من التطبيق"],
            "tr": ["video": "Fotoğraflar'daki videolar", "audio": "Dosyalar'daki sesler", "preset": "Uygulamadaki bir sesi dene"],
        ]

        for language in Self.languages {
            let localized = try strings(for: language)
            let want = try #require(expected[language], "\(language) の期待値がない")
            for (suffix, value) in want {
                let key = "onb.source.\(suffix)"
                #expect(localized[key] == value, "\(language) \(key): \(localized[key] ?? "nil")")
            }
        }
    }

    @Test
    func stackMenuCopyHasTheSameSpecifiersInEveryLanguage() throws {
        let english = try strings(for: "en")
        let keys = [
            "stack_offer_button_fmt",
            "duplicate_same_time",
            "stack_menu_item_subtitle_fmt",
            "stack_menu_times_fmt"
        ]
        let englishSpecifiers = try keys.map { key in
            formatSpecifiers(in: try #require(
                english[key],
                "en \(key)"
            )).sorted()
        }

        for language in Self.languages {
            let localized = try strings(for: language)
            for (index, key) in keys.enumerated() {
                let value = try #require(localized[key], "\(language) \(key)")
                #expect(
                    formatSpecifiers(in: value).sorted() == englishSpecifiers[index],
                    "\(language) \(key): \(value)"
                )
            }
            // 使わなくなったキーは残っていない。
            #expect(
                localized["stack_menu_section"] == nil,
                "\(language) に古い stack_menu_section が残っている"
            )
            #expect(
                localized["stack_menu_item_fmt"] == nil,
                "\(language) に古い stack_menu_item_fmt が残っている"
            )
        }
    }

    @Test
    func infoPlistStringsExistInEveryLanguage() throws {
        for language in Self.languages {
            let info = try strings(for: language, resource: "InfoPlist")
            for key in [
                "CFBundleDisplayName",
                "NSAlarmKitUsageDescription",
                "NSMicrophoneUsageDescription",
                "NSPhotoLibraryUsageDescription"
            ] {
                let value = try #require(info[key], "\(language) InfoPlist.strings に \(key) がない")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            #expect(info["CFBundleDisplayName"] == "My Sound Alarm")
        }
    }
}
