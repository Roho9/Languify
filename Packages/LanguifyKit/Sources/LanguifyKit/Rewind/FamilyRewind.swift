import Foundation

/// Answers a narrow set of complete utterances using the same authored
/// examples as Family replies. No recording or previous answer is cached.
/// A miss means the normal contextual explanation path must handle the request.
public enum FamilyRewind {
    public static func explanation(for request: RewindExplainRequest) -> RewindExplanation? {
        let transcript = request.transcript
        guard request.detailLevel == .concise, request.clarification == nil, request.userContext == nil,
              transcript.languageCode == request.language.rawValue,
              transcript.primary.count == 1, let primary = transcript.primary.first,
              let confidence = primary.confidence, (0.90...1).contains(confidence),
              primary.start >= 0, primary.end > primary.start, primary.end <= transcript.windowSeconds,
              transcript.english.count <= 1 else { return nil }

        let key = normalized(primary.text)
        let matches = catalog[request.language]?.filter { $0.forms.contains(key) } ?? []
        guard matches.count == 1, let match = matches.first, match.example.supportsStandaloneRewind,
              primary.alternatives.allSatisfy({ match.forms.contains(normalized($0)) }),
              match.accepts(request) else { return nil }

        if let english = transcript.english.first {
            // An English model may hear low-confidence nonsense over the
            // same non-English words. Never discard an additional utterance.
            guard english.end > english.start, english.start >= 0, english.end <= transcript.windowSeconds,
                  abs(english.start - primary.start) <= 0.25, abs(english.end - primary.end) <= 0.25 else { return nil }
            let weak = english.confidence.map { (0..<0.6).contains($0) } ?? false
            guard weak || (match.forms.contains(normalized(english.text)) &&
                english.alternatives.allSatisfy { match.forms.contains(normalized($0)) }) else { return nil }
        }

        let example = match.example
        let q = example.question
        let heard = HeardUtterance(nativeScript: q.nativeScript, transliteration: q.transliteration, englishNatural: q.english)
        var answer = RewindExplanation(status: .answered, kind: request.kind, spokenSummary: "They asked, “\(q.english)”", heard: heard)
        if request.kind == .respond {
            answer.suggestedReplies = [example.reply]
            answer.spokenSummary += " One way to reply means “\(example.reply.english)”"
        } else if request.kind == .word {
            let word = example.focus
            answer.spokenSummary = "\(word.transliteration) means \(word.english)"
            answer.items = [VocabularyExplanation(
                nativeScript: word.nativeScript, transliteration: word.transliteration, englishMeaning: word.english,
                contextualMeaning: word.english, pronunciationHint: "",
                usageNote: "From the Family replies exercise. \(example.note)", example: q
            )]
        }
        return answer
    }

    private struct Entry: Sendable {
        let example: ReplyPractice
        let forms: Set<String>

        func accepts(_ request: RewindExplainRequest) -> Bool {
            let question = request.question.trimmingCharacters(in: .whitespacesAndNewlines)
            switch request.kind {
            case .sentence, .gist:
                return request.soundsLike == nil && question == request.kind.defaultQuestion
            case .respond:
                return request.soundsLike == nil &&
                    (question == request.kind.defaultQuestion || question == "How would I respond in \(request.language.displayName)?")
            case .word:
                if let hint = request.soundsLike {
                    let term = normalized(hint)
                    guard term == normalized(example.focus.nativeScript) || term == normalized(example.focus.transliteration) else {
                        return false
                    }
                    if question == "What does that word mean?" ||
                        question == "What does the word that sounded like “\(hint)” mean?" { return true }
                }
                // “That word” asks about the final word. A lesson's focus
                // might occur earlier or span several words. Pinyin gives
                // us the authored word boundaries even for unspaced Han.
                var reading = normalized(example.question.transliteration)
                if reading.hasSuffix("?") { reading.removeLast() }
                guard let last = reading.split(separator: " ").last else { return false }
                return question == request.kind.defaultQuestion && String(last) == normalized(example.focus.transliteration)
            default:
                return false
            }
        }
    }

    private static let catalog: [HeritageLanguage: [Entry]] = Dictionary(uniqueKeysWithValues: HeritageLanguage.allCases.map { language in
        let entries = ReplyPractice.examples(in: language).map { example in
            var forms = Set<String>()
            for source in [example.question.nativeScript, example.question.transliteration] {
                let form = normalized(source)
                forms.insert(form)
                // Some recognizers omit punctuation. Only admit an unmarked
                // question when its words also signal the interrogative.
                if form.hasSuffix("?") {
                    let plain = String(form.dropLast())
                    if hasQuestionMarker(plain, language: language) { forms.insert(plain) }
                }
            }
            return Entry(example: example, forms: forms)
        }
        return (language, entries)
    })

    private static func hasQuestionMarker(_ plain: String, language: HeritageLanguage) -> Bool {
        let markers: Set<String>
        switch language {
        case .tamil: markers = ["என்ன", "எப்போ", "எங்கே", "எப்படி", "enna", "eppo", "enge", "eppadi"]
        case .malayalam: markers = ["എന്ത്", "എപ്പോൾ", "എവിടെയാണ്", "എങ്ങനെയായിരുന്നു", "enthu", "eppol", "evideyaanu", "enganeyaayirunnu"]
        case .hindi: markers = ["क्या", "कब", "कहाँ", "कैसा", "kya", "kab", "kahaan", "kaisa"]
        case .mandarin:
            return ["什么", "哪儿", "怎么样", "吗", "shénme", "nǎr", "zěnmeyàng", " ma"].contains { plain.contains($0) }
        case .spanish: markers = ["qué", "cuándo", "dónde", "cómo"]
        case .french: markers = ["quoi", "quand", "où"]
        case .arabic: markers = ["ماذا", "متى", "أين", "كيف", "هل", "mādhā", "matā", "ayna", "kayfa", "hal"]
        }
        return plain.split(separator: " ").contains { markers.contains(String($0)) }
    }

    /// Only typography varies. Keep letters, diacritics, tones and internal
    /// punctuation intact, including signs of a second sentence.
    private static func normalized(_ text: String) -> String {
        var s = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: "’", with: "'")
        if s.first == "¿" { s.removeFirst() }
        if let last = s.last, "?؟？".contains(last) {
            s.removeLast()
            if s.last == " " { s.removeLast() }
            s.append("?")
        }
        return s
    }
}
