import Foundation

/// Core runtime assets shared across all language packs.
public enum CoreAsset: String, CaseIterable, Identifiable, Sendable {
    case sileroVAD
    case tinyLID
    case tinyPar

    public var id: String { rawValue }

    /// Filename stored compressed on Hugging Face / GitHub.
    public var remoteFile: String {
        switch self {
        case .sileroVAD: return "silero_vad.onnx.gz"
        case .tinyLID: return "tinylid.bin.gz"
        case .tinyPar: return "tinypar.tpar.gz"
        }
    }

    /// Uncompressed local filename inside the Models directory.
    public var localFile: String {
        switch self {
        case .sileroVAD: return "silero_vad.onnx"
        case .tinyLID: return "tinylid.bin"
        case .tinyPar: return "tinypar.tpar"
        }
    }

    public var displayName: String {
        switch self {
        case .sileroVAD: return "Silero VAD"
        case .tinyLID: return "TinyLID Language ID"
        case .tinyPar: return "TinyPar Paragrapher"
        }
    }

    public var subtitle: String {
        switch self {
        case .sileroVAD: return "Voice activity & pause detection (v5/v6)"
        case .tinyLID: return "78-language automatic speech identification"
        case .tinyPar: return "Automatic paragraph & line-break formatting"
        }
    }

    public var sizeMB: Double {
        switch self {
        case .sileroVAD: return 1.94
        case .tinyLID: return 3.88
        case .tinyPar: return 0.71
        }
    }

    public var isRequired: Bool {
        switch self {
        case .sileroVAD: return true
        case .tinyLID, .tinyPar: return false
        }
    }

    public var primaryURL: URL {
        ModelCatalog.huggingFaceURL(for: remoteFile)
    }

    public var fallbackURL: URL {
        ModelCatalog.githubRawURL(for: remoteFile)
    }
}

/// A downloadable regional INT4 TinyASR model pack.
public struct LanguagePack: Identifiable, Hashable, Sendable {
    /// Local uncompressed filename (e.g. `"en-ru-uk.tzf"`).
    public let id: String
    /// Local uncompressed filename (same as `id`).
    public let file: String
    /// Remote gzipped filename (e.g. `"en-ru-uk.tzf.gz"`).
    public let remoteFile: String
    /// Human-readable pack title.
    public let displayName: String
    /// Exact language codes supported by this model file.
    public let languages: [String]
    /// Approximate download size in decimal megabytes (MB).
    public let sizeMB: Double
    /// Broad geographic/linguistic group for UI browsing.
    public let region: String
    /// Whether to highlight as the default starter pack in onboarding.
    public let isRecommendedStarter: Bool

    public init(
        file: String,
        displayName: String,
        languages: [String],
        sizeMB: Double,
        region: String,
        isRecommendedStarter: Bool = false
    ) {
        self.id = file
        self.file = file
        self.remoteFile = "\(file).gz"
        self.displayName = displayName
        self.languages = languages
        self.sizeMB = sizeMB
        self.region = region
        self.isRecommendedStarter = isRecommendedStarter
    }

    public var primaryURL: URL {
        ModelCatalog.huggingFaceURL(for: remoteFile)
    }

    public var fallbackURL: URL {
        ModelCatalog.githubRawURL(for: remoteFile)
    }
}

/// Canonical catalog of all 37 TinyASR regional packs (75 languages & script variants)
/// and helper utilities for display names and TinyLID-to-pack resolution.
public enum ModelCatalog {
    public static let huggingFaceBase = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models"
    public static let githubRawBase = "https://github.com/dkaraush/tinyasr/raw/main/models"
    public static let defaultStarterPackID = "en-ru-uk.tzf"

    public static func huggingFaceURL(for remoteFile: String) -> URL {
        URL(string: "\(huggingFaceBase)/\(remoteFile)")!
    }

    public static func githubRawURL(for remoteFile: String) -> URL {
        URL(string: "\(githubRawBase)/\(remoteFile)")!
    }

    /// Canonical 37 packs matching `dkaraush/tinyasr/web/index.html`.
    public static let allPacks: [LanguagePack] = [
        LanguagePack(
            file: "en-ru-uk.tzf",
            displayName: "English, Russian, Ukrainian",
            languages: ["en", "ru", "uk"],
            sizeMB: 33.4,
            region: "Global & Slavic",
            isRecommendedStarter: true
        ),
        LanguagePack(
            file: "en-es-it-pt.tzf",
            displayName: "Spanish, Italian, Portuguese",
            languages: ["es", "it", "pt"],
            sizeMB: 32.2,
            region: "Western Europe"
        ),
        LanguagePack(
            file: "fr-de.tzf",
            displayName: "French, German",
            languages: ["fr", "de"],
            sizeMB: 32.3,
            region: "Western Europe"
        ),
        LanguagePack(
            file: "nl-sv-no-da-is-af.tzf",
            displayName: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
            languages: ["nl", "sv", "no-Bokmål", "no-Nynorsk", "da", "is", "af"],
            sizeMB: 36.5,
            region: "Germanic"
        ),
        LanguagePack(
            file: "pl-cs-sk.tzf",
            displayName: "Polish, Czech, Slovak",
            languages: ["pl", "cs", "sk"],
            sizeMB: 31.8,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "bg-sr-hr-bs-sl-mk.tzf",
            displayName: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
            languages: ["bg", "sr", "sr_latn", "hr", "bs", "sl", "mk"],
            sizeMB: 35.8,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "hu-fi-et.tzf",
            displayName: "Hungarian, Finnish, Estonian",
            languages: ["hu", "fi", "et"],
            sizeMB: 36.2,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "ro-sq.tzf",
            displayName: "Romanian, Albanian",
            languages: ["ro", "sq"],
            sizeMB: 35.1,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "el.tzf",
            displayName: "Greek",
            languages: ["el"],
            sizeMB: 34.2,
            region: "Western Europe"
        ),
        LanguagePack(
            file: "lt-lv.tzf",
            displayName: "Lithuanian, Latvian",
            languages: ["lt", "lv"],
            sizeMB: 35.1,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "be.tzf",
            displayName: "Belarusian",
            languages: ["be"],
            sizeMB: 35.1,
            region: "Central & Eastern Europe"
        ),
        LanguagePack(
            file: "ar.tzf",
            displayName: "Arabic (Standard + 11 dialects)",
            languages: [
                "ar", "ar-EG", "ar-Levantine", "ar-Gulf", "ar-IQ", "ar-MA",
                "ar-DZ", "ar-TN", "ar-LY", "ar-SD", "ar-YE", "ar-MR"
            ],
            sizeMB: 31.3,
            region: "Middle East & North Africa"
        ),
        LanguagePack(
            file: "he.tzf",
            displayName: "Hebrew",
            languages: ["he"],
            sizeMB: 36.1,
            region: "Middle East & North Africa"
        ),
        LanguagePack(
            file: "fa.tzf",
            displayName: "Persian",
            languages: ["fa"],
            sizeMB: 35.8,
            region: "Middle East & North Africa"
        ),
        LanguagePack(
            file: "tr-az.tzf",
            displayName: "Turkish, Azerbaijani",
            languages: ["tr", "az"],
            sizeMB: 31.3,
            region: "Middle East & North Africa"
        ),
        LanguagePack(
            file: "ku.tzf",
            displayName: "Kurdish (Kurmanji, Sorani)",
            languages: ["ku-Kurmanji", "ku-Sorani"],
            sizeMB: 35.1,
            region: "Middle East & North Africa"
        ),
        LanguagePack(
            file: "zh.tzf",
            displayName: "Chinese (Simplified, Traditional)",
            languages: ["zh-Hans", "zh-Hant"],
            sizeMB: 37.2,
            region: "East Asia"
        ),
        LanguagePack(
            file: "yue.tzf",
            displayName: "Cantonese",
            languages: ["yue"],
            sizeMB: 37.9,
            region: "East Asia"
        ),
        LanguagePack(
            file: "ja.tzf",
            displayName: "Japanese (Standard, Hiragana, Katakana)",
            languages: ["ja", "ja-Hira", "ja-Kana"],
            sizeMB: 37.0,
            region: "East Asia"
        ),
        LanguagePack(
            file: "ko.tzf",
            displayName: "Korean",
            languages: ["ko"],
            sizeMB: 36.0,
            region: "East Asia"
        ),
        LanguagePack(
            file: "hi-mr-ur.tzf",
            displayName: "Hindi, Marathi, Urdu",
            languages: ["hi", "hi-Deva", "mr", "mr-Deva", "ur"],
            sizeMB: 31.8,
            region: "South Asia"
        ),
        LanguagePack(
            file: "bn.tzf",
            displayName: "Bengali (Dedicated)",
            languages: ["bn"],
            sizeMB: 34.2,
            region: "South Asia"
        ),
        LanguagePack(
            file: "gu-bn-pa-si-or-as.tzf",
            displayName: "Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
            languages: ["gu", "bn", "pa", "si", "or", "as"],
            sizeMB: 36.5,
            region: "South Asia"
        ),
        LanguagePack(
            file: "ta-te-kn-ml.tzf",
            displayName: "Tamil, Telugu, Kannada, Malayalam",
            languages: ["ta", "te", "kn", "ml"],
            sizeMB: 37.0,
            region: "South Asia"
        ),
        LanguagePack(
            file: "id-ms.tzf",
            displayName: "Indonesian, Malay",
            languages: ["id", "ms"],
            sizeMB: 31.3,
            region: "Southeast Asia"
        ),
        LanguagePack(
            file: "vi.tzf",
            displayName: "Vietnamese",
            languages: ["vi"],
            sizeMB: 35.1,
            region: "Southeast Asia"
        ),
        LanguagePack(
            file: "th-lo.tzf",
            displayName: "Thai, Lao",
            languages: ["th", "lo"],
            sizeMB: 35.1,
            region: "Southeast Asia"
        ),
        LanguagePack(
            file: "my.tzf",
            displayName: "Burmese",
            languages: ["my"],
            sizeMB: 34.2,
            region: "Southeast Asia"
        ),
        LanguagePack(
            file: "en-km.tzf",
            displayName: "Khmer",
            languages: ["km"],
            sizeMB: 30.1,
            region: "Southeast Asia"
        ),
        LanguagePack(
            file: "uz.tzf",
            displayName: "Uzbek",
            languages: ["uz-Latn", "uz-Latin-Russian", "uz-Cyrl"],
            sizeMB: 34.2,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "kk-ky.tzf",
            displayName: "Kazakh, Kyrgyz",
            languages: ["kk", "ky"],
            sizeMB: 36.0,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "ka-hy.tzf",
            displayName: "Georgian, Armenian",
            languages: ["ka", "hy"],
            sizeMB: 35.1,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "tt-ba.tzf",
            displayName: "Tatar, Bashkir",
            languages: ["tt", "ba"],
            sizeMB: 36.0,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "mn.tzf",
            displayName: "Mongolian",
            languages: ["mn"],
            sizeMB: 35.0,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "tg.tzf",
            displayName: "Tajik",
            languages: ["tg"],
            sizeMB: 35.0,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "tk.tzf",
            displayName: "Turkmen",
            languages: ["tk"],
            sizeMB: 35.1,
            region: "Central Asia & Caucasus"
        ),
        LanguagePack(
            file: "am.tzf",
            displayName: "Amharic",
            languages: ["am"],
            sizeMB: 35.0,
            region: "Africa"
        )
    ]

    public static func pack(withID id: String) -> LanguagePack? {
        allPacks.first { $0.id == id }
    }

    /// Alias normalization from TinyLID codes to exact TinyASR pack language codes.
    private static let lidAliasMap: [String: String] = [
        "nn": "no-Nynorsk",
        "nb": "no-Bokmål",
        "no": "no-Bokmål",
        "kmr": "ku-Kurmanji",
        "ckb": "ku-Sorani"
    ]

    /// Extracts the base ISO language subtag (e.g. `"zh-Hans"` -> `"zh"`, `"sr_latn"` -> `"sr"`).
    public static func baseLanguage(of code: String) -> String {
        let normalized = code.replacingOccurrences(of: "_", with: "-")
        return normalized.split(separator: "-", maxSplits: 1).first.map { String($0).lowercased() } ?? code.lowercased()
    }

    /// Resolves a language or TinyLID code to a `(pack, exactLanguageCode)` pair.
    ///
    /// Priority rules:
    /// 1. Alias normalization (`nn -> no-Nynorsk`, `kmr -> ku-Kurmanji`, `ckb -> ku-Sorani`, etc.).
    /// 2. For a bare language (`"zh"`, `"sr"`, `"no"`), the user's variant in `preferredVariants`.
    /// 3. Exact language match (case-insensitive).
    /// 4. The preferred variant, then the first variant, of the same base language.
    ///
    /// Installed packs win over the others; among equals, catalog order decides.
    public static func resolvePack(
        forLanguageCode rawCode: String,
        installedPackIDs: Set<String> = [],
        preferredVariants: [String: String] = [:]
    ) -> (pack: LanguagePack, languageCode: String)? {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let aliased = lidAliasMap[trimmed.lowercased()] ?? trimmed
        let lowerAliased = aliased.lowercased()
        let base = baseLanguage(of: aliased)

        // Check if the user has a preferred variant for this base code.
        let preferredCode = preferredVariants[base]?.lowercased()

        // Order candidate packs: installed first.
        let orderedPacks = allPacks.sorted { lhs, rhs in
            let lhsInstalled = installedPackIDs.contains(lhs.id)
            let rhsInstalled = installedPackIDs.contains(rhs.id)
            return lhsInstalled && !rhsInstalled
        }

        // A bare language takes the user's variant before the exact match.
        let isBareLanguage = trimmed.lowercased() == base
        let codesInOrder = isBareLanguage ? [preferredCode, lowerAliased] : [lowerAliased, preferredCode]
        for code in codesInOrder.compactMap({ $0 }) {
            for pack in orderedPacks {
                if let match = pack.languages.first(where: { $0.lowercased() == code }) {
                    return (pack, match)
                }
            }
        }

        // First language in a pack matching the base language code.
        for pack in orderedPacks {
            if let match = pack.languages.first(where: { baseLanguage(of: $0) == base }) {
                return (pack, match)
            }
        }

        return nil
    }

    /// The codes TinyLID may answer with. It hears one language for all script variants and then
    /// returns the first one listed, so where the user prefers a variant the others are left out.
    /// Kurdish is exempt: TinyLID tells Sorani and Kurmanji apart.
    public static func detectionCandidates(
        installedCodes: [String],
        preferredVariants: [String: String]
    ) -> [String] {
        installedCodes.filter { code in
            let base = baseLanguage(of: code)
            guard base != "ku",
                  let preferred = preferredVariants[base],
                  installedCodes.contains(preferred) else { return true }
            return code == preferred
        }
    }

    /// Returns all unique language codes available across the given installed packs.
    public static func languageCodes(forInstalledPacks installedPackIDs: Set<String>) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for pack in allPacks where installedPackIDs.contains(pack.id) {
            for code in pack.languages where seen.insert(code).inserted {
                result.append(code)
            }
        }
        return result
    }
}

/// Human-friendly English and native display names for TinyASR language and script codes.
public enum LanguageDisplayInfo {
    private static let exactEnglishNames: [String: String] = [
        "en": "English",
        "ru": "Russian",
        "uk": "Ukrainian",
        "es": "Spanish",
        "it": "Italian",
        "pt": "Portuguese",
        "uz-Latn": "Uzbek (Latin)",
        "uz-Latin-Russian": "Uzbek (Latin + Russian)",
        "uz-Cyrl": "Uzbek (Cyrillic)",
        "fa": "Persian",
        "km": "Khmer",
        "ar": "Arabic (Standard)",
        "ar-EG": "Arabic (Egyptian)",
        "ar-Levantine": "Arabic (Levantine)",
        "ar-Gulf": "Arabic (Gulf)",
        "ar-IQ": "Arabic (Iraqi)",
        "ar-MA": "Arabic (Moroccan)",
        "ar-DZ": "Arabic (Algerian)",
        "ar-TN": "Arabic (Tunisian)",
        "ar-LY": "Arabic (Libyan)",
        "ar-SD": "Arabic (Sudanese)",
        "ar-YE": "Arabic (Yemeni)",
        "ar-MR": "Arabic (Mauritanian)",
        "id": "Indonesian",
        "ms": "Malay",
        "fr": "French",
        "de": "German",
        "zh-Hans": "Chinese (Simplified)",
        "zh-Hant": "Chinese (Traditional)",
        "tr": "Turkish",
        "az": "Azerbaijani",
        "hi": "Hindi",
        "hi-Deva": "Hindi (Devanagari)",
        "mr": "Marathi",
        "mr-Deva": "Marathi (Devanagari)",
        "ur": "Urdu",
        "pl": "Polish",
        "cs": "Czech",
        "sk": "Slovak",
        "bg": "Bulgarian",
        "sr": "Serbian (Cyrillic)",
        "sr_latn": "Serbian (Latin)",
        "hr": "Croatian",
        "bs": "Bosnian",
        "sl": "Slovenian",
        "mk": "Macedonian",
        "ko": "Korean",
        "vi": "Vietnamese",
        "nl": "Dutch",
        "sv": "Swedish",
        "no-Bokmål": "Norwegian (Bokmål)",
        "no-Nynorsk": "Norwegian (Nynorsk)",
        "da": "Danish",
        "is": "Icelandic",
        "af": "Afrikaans",
        "ja": "Japanese (Standard)",
        "ja-Hira": "Japanese (Hiragana)",
        "ja-Kana": "Japanese (Katakana)",
        "he": "Hebrew",
        "kk": "Kazakh",
        "ky": "Kyrgyz",
        "th": "Thai",
        "lo": "Lao",
        "my": "Burmese",
        "gu": "Gujarati",
        "bn": "Bengali",
        "pa": "Punjabi",
        "si": "Sinhala",
        "or": "Odia",
        "as": "Assamese",
        "ta": "Tamil",
        "te": "Telugu",
        "kn": "Kannada",
        "ml": "Malayalam",
        "hu": "Hungarian",
        "fi": "Finnish",
        "et": "Estonian",
        "ro": "Romanian",
        "sq": "Albanian",
        "el": "Greek",
        "ka": "Georgian",
        "hy": "Armenian",
        "yue": "Cantonese",
        "lt": "Lithuanian",
        "lv": "Latvian",
        "ku-Kurmanji": "Kurdish (Kurmanji)",
        "ku-Sorani": "Kurdish (Sorani)",
        "tt": "Tatar",
        "ba": "Bashkir",
        "mn": "Mongolian",
        "tg": "Tajik",
        "tk": "Turkmen",
        "am": "Amharic",
        "be": "Belarusian"
    ]

    private static let nativeBaseNames: [String: String] = [
        "en": "English", "ru": "Русский", "uk": "Українська", "es": "Español", "it": "Italiano",
        "pt": "Português", "uz": "Oʻzbekcha", "fa": "فارسی", "km": "ខ្មែរ", "ar": "العربية",
        "id": "Bahasa Indonesia", "ms": "Bahasa Melayu", "fr": "Français", "de": "Deutsch",
        "zh": "中文", "tr": "Türkçe", "az": "Azərbaycan dili", "hi": "हिन्दी", "mr": "मराठी",
        "ur": "اردو", "pl": "Polski", "cs": "Čeština", "sk": "Slovenčina", "bg": "Български",
        "sr": "Српски", "hr": "Hrvatski", "bs": "Bosanski", "sl": "Slovenščina", "mk": "Македонски",
        "gu": "ગુજરાતી", "bn": "বাংলা", "pa": "ਪੰਜਾਬੀ", "si": "සිංහල", "or": "ଓଡ଼ିଆ",
        "as": "অসমীয়া", "ta": "தமிழ்", "te": "తెలుగు", "kn": "ಕನ್ನಡ", "ml": "മലയാളം",
        "hu": "Magyar", "fi": "Suomi", "et": "Eesti", "ro": "Română", "sq": "Shqip",
        "el": "Ελληνικά", "ka": "ქართული", "hy": "Հայերեն", "yue": "廣東話", "lt": "Lietuvių",
        "lv": "Latviešu", "ku": "Kurdî", "tt": "Татарча", "ba": "Башҡортса", "mn": "Монгол",
        "tg": "Тоҷикӣ", "tk": "Türkmençe", "am": "አማርኛ", "be": "Беларуская", "ja": "日本語",
        "ko": "한국어", "vi": "Tiếng Việt", "th": "ไทย", "lo": "ລາວ", "my": "မြန်မာ",
        "he": "עברית", "nl": "Nederlands", "sv": "Svenska", "no": "Norsk", "da": "Dansk",
        "is": "Íslenska", "af": "Afrikaans", "kk": "Қазақша", "ky": "Кыргызча"
    ]

    public static func englishName(for code: String) -> String {
        if let name = exactEnglishNames[code] {
            return name
        }
        let base = ModelCatalog.baseLanguage(of: code)
        if let localized = Locale(identifier: "en").localizedString(forLanguageCode: base) {
            return localized.capitalized
        }
        return code
    }

    public static func nativeName(for code: String) -> String {
        let base = ModelCatalog.baseLanguage(of: code)
        return nativeBaseNames[base] ?? englishName(for: code)
    }

    public static func label(for code: String) -> String {
        let eng = englishName(for: code)
        let nat = nativeName(for: code)
        if eng.lowercased() == nat.lowercased() || eng.contains("(") {
            return eng
        }
        return "\(eng) · \(nat)"
    }
}
