import Foundation

/// Stable codes are shared by saved preferences, the journal and the API.
public enum HeritageLanguage: String, Codable, CaseIterable, Sendable, Identifiable {
    case tamil = "ta"
    case malayalam = "ml"
    case mandarin = "zh"
    case hindi = "hi"
    case spanish = "es"
    case arabic = "ar"
    case french = "fr"

    public var id: String { rawValue }

    public var configuration: LanguageConfiguration {
        switch self {
        case .tamil:
            .init(code: rawValue, englishName: "Tamil", nativeName: "தமிழ்",
                  speechLocaleIdentifier: "ta-IN", englishLocaleIdentifier: "en-IN",
                  script: .tamil, scriptName: "Tamil script",
                  sampleGreetingNative: "வணக்கம்", sampleGreetingTransliteration: "vaṇakkam")
        case .malayalam:
            .init(code: rawValue, englishName: "Malayalam", nativeName: "മലയാളം",
                  speechLocaleIdentifier: "ml-IN", englishLocaleIdentifier: "en-IN",
                  script: .malayalam, scriptName: "Malayalam script",
                  sampleGreetingNative: "നമസ്കാരം", sampleGreetingTransliteration: "namaskāram")
        case .mandarin:
            .init(code: rawValue, englishName: "Mandarin Chinese", nativeName: "普通话",
                  speechLocaleIdentifier: "zh-CN", englishLocaleIdentifier: "en-US",
                  script: .han, scriptName: "Simplified Chinese characters",
                  sampleGreetingNative: "你好", sampleGreetingTransliteration: "nǐ hǎo")
        case .hindi:
            .init(code: rawValue, englishName: "Hindi", nativeName: "हिन्दी",
                  speechLocaleIdentifier: "hi-IN", englishLocaleIdentifier: "en-IN",
                  script: .devanagari, scriptName: "Devanagari",
                  sampleGreetingNative: "नमस्ते", sampleGreetingTransliteration: "namaste")
        case .spanish:
            .init(code: rawValue, englishName: "Spanish", nativeName: "Español",
                  speechLocaleIdentifier: "es-MX", englishLocaleIdentifier: "en-US",
                  script: .latin, scriptName: "Latin script",
                  sampleGreetingNative: "Hola", sampleGreetingTransliteration: "Hola")
        case .arabic:
            .init(code: rawValue, englishName: "Modern Standard Arabic", nativeName: "العربية الفصحى",
                  speechLocaleIdentifier: "ar-SA", englishLocaleIdentifier: "en-US",
                  script: .arabic, scriptName: "Arabic script",
                  sampleGreetingNative: "مرحبًا", sampleGreetingTransliteration: "marḥaban")
        case .french:
            .init(code: rawValue, englishName: "French", nativeName: "Français",
                  speechLocaleIdentifier: "fr-FR", englishLocaleIdentifier: "en-US",
                  script: .latin, scriptName: "Latin script",
                  sampleGreetingNative: "Bonjour", sampleGreetingTransliteration: "Bonjour")
        }
    }

    public var displayName: String { configuration.englishName }
}

/// Shared by the speech model picker, recognition, playback and response validation.
public struct LanguageConfiguration: Sendable, Hashable {
    public let code: String
    public let englishName: String
    public let nativeName: String
    public let speechLocaleIdentifier: String
    /// Optional second pass over the same audio for code-switched English.
    public let englishLocaleIdentifier: String
    public var synthesisLanguageCode: String { speechLocaleIdentifier }
    fileprivate let script: Script
    public let scriptName: String
    public let sampleGreetingNative: String
    public let sampleGreetingTransliteration: String

    public var isLatinScript: Bool { script == .latin }
    public var isRightToLeft: Bool { script == .arabic }

    /// AssetInventory may reserve a near-equivalent regional variant.
    /// Never offer the selected language, its English companion or an
    /// ongoing installation for release, even if the locale IDs differ.
    public func releasableSpeechLocales(_ reserved: [Locale], installing: Set<String>) -> [Locale] {
        let protected = installing.union([speechLocaleIdentifier, englishLocaleIdentifier])
        let codes = Set(protected.compactMap { Locale(identifier: $0).language.languageCode })
        return reserved.filter { locale in
            guard let code = locale.language.languageCode else { return false }
            return !codes.contains(code)
        }.sorted { $0.identifier < $1.identifier }
    }

    /// A script test cannot distinguish e.g. Spanish from English or identify a dialect.
    public func containsNativeScript(_ text: String) -> Bool {
        script.letters.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// English can appear in a code-switched sentence. An unrelated third
    /// script must not pass solely because the text includes one valid word.
    func isValidNativeForm(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        let expected = script.letters.numberOfMatches(in: text, range: range)
        let english = isLatinScript ? 0 : Script.latin.letters.numberOfMatches(in: text, range: range)
        return expected > 0 && expected + english == Script.allLetters.numberOfMatches(in: text, range: range)
    }

    static func isValidReading(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        let letters = Script.allLetters.numberOfMatches(in: text, range: range)
        return letters > 0 && letters == Script.latin.letters.numberOfMatches(in: text, range: range)
    }

    /// Count letters only. Punctuation, vowel marks and digits cannot validate a word.
    public func nativeScriptRatio(_ text: String) -> Double {
        let range = NSRange(text.startIndex..., in: text)
        let count = Script.allLetters.numberOfMatches(in: text, range: range)
        guard count > 0 else { return 0 }
        return Double(script.letters.numberOfMatches(in: text, range: range)) / Double(count)
    }

    /// Use ICU Script properties so noncontiguous blocks, including supplementary
    /// Han characters and accented Latin letters, are treated consistently.
    fileprivate enum Script: String, CaseIterable, Sendable {
        case tamil, malayalam, han, devanagari, latin, arabic

        // Match the server's base letters (L minus Lm). Arabic romanization
        // can contain ʿ and ʾ, and tatweel alone cannot validate Arabic text.
        private static let baseLetters = #"[\p{Lu}\p{Ll}\p{Lt}\p{Lo}]"#
        static let allLetters = try! NSRegularExpression(pattern: baseLetters)
        private static let patterns = Dictionary(uniqueKeysWithValues: allCases.map { script in
            (script, try! NSRegularExpression(pattern: #"[\#(baseLetters)&&\p{sc=\#(script.rawValue)}]"#))
        })

        var letters: NSRegularExpression { Self.patterns[self]! }
    }
}
