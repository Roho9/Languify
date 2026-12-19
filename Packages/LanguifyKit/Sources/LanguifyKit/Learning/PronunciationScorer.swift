import Foundation

/// Compares the recogniser's text to the matching written form. These
/// similarities describe recognition results and cannot assess phonemes.
public struct PronunciationScorer: Sendable {
    public init() {}

    public enum Verdict: String, Sendable, Equatable {
        case recognized
        case close
        case different
        case nothingHeard

        public var headline: String {
            switch self {
            case .recognized: "Clearly understood"
            case .close: "Almost there"
            case .different: "Heard something different"
            case .nothingHeard: "Didn't catch that"
            }
        }
    }

    public struct WordResult: Sendable, Equatable {
        public let target: String
        public let heard: String?
        public let matched: Bool
    }

    public struct Result: Sendable, Equatable {
        /// Normalised similarity in [0, 1] between target and heard text.
        public let similarity: Double
        public let verdict: Verdict
        public let words: [WordResult]
        public let heardText: String
    }

    public func score(
        target: String, heard: String, language: HeritageLanguage = .tamil, nativeScript: String = ""
    ) -> Result {
        let config = language.configuration
        let useNative = config.containsNativeScript(nativeScript) && config.containsNativeScript(heard)
        let reference = useNative || target.isEmpty ? nativeScript : target
        let targetWords = Self.words(reference, language: language)
        let heardWords = Self.words(heard, language: language)
        let normalizedTargets = targetWords.map { Self.normalize($0, language: language) }
        let normalizedHeard = heardWords.map { Self.normalize($0, language: language) }
        guard !normalizedHeard.joined().isEmpty else {
            return Result(similarity: 0, verdict: .nothingHeard, words: targetWords.map { WordResult(target: $0, heard: nil, matched: false) }, heardText: heard)
        }
        let similarity = Self.similarity(normalizedTargets.joined(), normalizedHeard.joined())

        // Greedy alignment: each target word takes the best unused heard word.
        var used = Set<Int>()
        let words = targetWords.enumerated().map { index, word -> WordResult in
            let n = normalizedTargets[index]
            var best: (Int, Double)?
            for (i, h) in normalizedHeard.enumerated() where !used.contains(i) && !h.isEmpty {
                let s = Self.similarity(n, h)
                if s > (best?.1 ?? 0) { best = (i, s) }
            }
            if let best, best.1 >= 0.75 {
                used.insert(best.0)
                return WordResult(target: word, heard: heardWords[best.0], matched: true)
            }
            return WordResult(target: word, heard: best.map { heardWords[$0.0] }, matched: false)
        }

        let verdict: Verdict = similarity >= 0.85 ? .recognized : similarity >= 0.6 ? .close : .different
        return Result(similarity: similarity, verdict: verdict, words: words, heardText: heard)
    }

    static func words(_ text: String, language: HeritageLanguage) -> [String] {
        // Keep comparison bounded even for a long pasted item or a dictation run.
        var clean = String(text.prefix(512)).replacingOccurrences(of: "’", with: "'")
        if language == .mandarin, language.configuration.containsNativeScript(clean) {
            // Compare traditional recognition output with the simplified lesson text.
            clean = clean.applyingTransform(StringTransform(rawValue: "Traditional-Simplified"), reverse: false) ?? clean
        }
        if language == .arabic {
            // Optional short vowels and elongation vary between ASR and learner text.
            clean.unicodeScalars.removeAll { (0x064B...0x0652).contains($0.value) || $0.value == 0x0640 }
        }
        return clean.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" })
            .filter { $0.contains { $0.isLetter || $0.isNumber } }.map(String.init)
    }

    static func normalize(_ word: String, language: HeritageLanguage) -> String {
        let clean = word.lowercased().precomposedStringWithCanonicalMapping.filter { $0.isLetter || $0.isNumber }
        // These spelling variants apply only to Latin renderings of Tamil and
        // Malayalam. Keep ñ, doubled letters, Pinyin tones and Indic vowel signs.
        guard language == .tamil || language == .malayalam,
              !language.configuration.containsNativeScript(clean) else { return clean }
        var s = clean.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
        let rules: [(String, String)] = [
            ("zh", "l"), ("ae", "e"), ("ai", "e"), ("ee", "i"), ("oo", "u"), ("oa", "o"), ("aa", "a"),
            ("th", "t"), ("dh", "d"), ("kh", "k"), ("gh", "g"), ("ph", "p"), ("bh", "b"), ("sh", "s"), ("ch", "c"),
            ("w", "v"), ("y", "i"),
        ]
        for (from, to) in rules { s = s.replacingOccurrences(of: from, with: to) }
        var collapsed = ""
        for ch in s where collapsed.last != ch { collapsed.append(ch) }
        return collapsed
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        if a.isEmpty && b.isEmpty { return 1 }
        let distance = levenshtein(Array(a), Array(b))
        return 1 - Double(distance) / Double(max(a.count, b.count))
    }

    static func levenshtein(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var previous = Array(0...b.count)
        var current = Array(repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            current[0] = i
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return previous[b.count]
    }
}

/// Normalises a word for de-duplicating vocabulary entries.
public enum VocabularyKey {
    public static func make(language: HeritageLanguage, nativeScript: String, transliteration: String) -> String {
        let native = nativeScript.trimmingCharacters(in: .whitespacesAndNewlines)
        if language.configuration.isLatinScript {
            let spelling = native.isEmpty ? transliteration : native
            let key = spelling.lowercased().precomposedStringWithCanonicalMapping
                .replacingOccurrences(of: "’", with: "'")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return "\(language.rawValue):n:\(key)"
        }
        if !native.isEmpty { return "\(language.rawValue):n:\(native)" }
        return "\(language.rawValue):t:\(PronunciationScorer.normalize(transliteration, language: language))"
    }
}
