import Foundation

/// Request body for `POST /v1/rewind/explain`. Only text leaves the device:
/// the transcript is produced on-device and raw audio is never uploaded.
public struct RewindExplainRequest: Codable, Equatable, Sendable {
    public var language: HeritageLanguage
    public var question: String
    public var kind: RewindQuestionKind
    /// The user's rough spelling of what they heard ("sounded like 'madi'").
    public var soundsLike: String?
    /// Free-form context the user supplied, e.g. "my mom was talking about dinner".
    public var userContext: String?
    public var transcript: RewindTranscript
    public var learner: LearnerSnapshot
    public var clarification: ClarificationAnswer?
    /// Explicit user choice to receive a longer explanation.
    public var detailLevel: DetailLevel

    public init(
        language: HeritageLanguage,
        question: String,
        kind: RewindQuestionKind,
        soundsLike: String? = nil,
        userContext: String? = nil,
        transcript: RewindTranscript,
        learner: LearnerSnapshot,
        clarification: ClarificationAnswer? = nil,
        detailLevel: DetailLevel = .concise
    ) {
        self.language = language
        self.question = question
        self.kind = kind
        self.soundsLike = soundsLike
        self.userContext = userContext
        self.transcript = transcript
        self.learner = learner
        self.clarification = clarification
        self.detailLevel = detailLevel
    }
}

public enum DetailLevel: String, Codable, Sendable {
    case concise
    case detailed
}

public struct ClarificationAnswer: Codable, Equatable, Sendable {
    public var question: String
    public var chosenOption: String

    public init(question: String, chosenOption: String) {
        self.question = question
        self.chosenOption = chosenOption
    }
}

/// The minimal learner context sent with AI requests.
public struct LearnerSnapshot: Codable, Equatable, Sendable {
    public var comprehension: Int
    public var speaking: Int
    public var reading: Int
    /// A handful of recently saved transliterations, so explanations can
    /// connect to words the user already knows.
    public var recentWords: [String]

    public init(comprehension: Int, speaking: Int, reading: Int, recentWords: [String] = []) {
        self.comprehension = comprehension
        self.speaking = speaking
        self.reading = reading
        self.recentWords = Array(recentWords.prefix(20))
    }
}

// MARK: - Response

public enum ExplanationStatus: String, Codable, Sendable {
    case answered
    case needsClarification = "needs_clarification"
    case noRelevantSpeech = "no_relevant_speech"
    case uncertain
}

public enum Register: String, Codable, Sendable {
    case formal, informal, neutral, unknown
}

public struct LocalizedPhrase: Codable, Equatable, Sendable, Hashable {
    public var nativeScript: String
    public var transliteration: String
    public var english: String

    public init(nativeScript: String, transliteration: String, english: String) {
        self.nativeScript = nativeScript
        self.transliteration = transliteration
        self.english = english
    }
}

extension LocalizedPhrase {
    /// Practice prompts and corrections must be usable before playback.
    func validated(for language: HeritageLanguage) throws -> LocalizedPhrase {
        let config = language.configuration
        let native = nativeScript.trimmingCharacters(in: .whitespacesAndNewlines)
        let reading = transliteration.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (native.isEmpty || config.isValidNativeForm(native)),
              LanguageConfiguration.isValidReading(reading) else { throw APIError.invalidResponse }
        let spelling = native.isEmpty ? reading : native
        return LocalizedPhrase(nativeScript: config.isLatinScript ? spelling : native,
                               transliteration: config.isLatinScript ? spelling : reading, english: english)
    }
}

public struct HeardUtterance: Codable, Equatable, Sendable {
    public var nativeScript: String
    public var transliteration: String
    /// Natural English rendering, not word for word.
    public var englishNatural: String
    public var literalGloss: String?

    public init(nativeScript: String, transliteration: String, englishNatural: String, literalGloss: String? = nil) {
        self.nativeScript = nativeScript
        self.transliteration = transliteration
        self.englishNatural = englishNatural
        self.literalGloss = literalGloss
    }
}

public struct VocabularyExplanation: Codable, Equatable, Sendable {
    public var nativeScript: String
    public var transliteration: String
    public var englishMeaning: String
    public var contextualMeaning: String
    public var pronunciationHint: String
    public var partOfSpeech: String?
    public var register: Register
    public var usageNote: String?
    public var culturalNote: String?
    public var regionalNote: String?
    public var example: LocalizedPhrase?
    public var related: [String]

    public init(
        nativeScript: String,
        transliteration: String,
        englishMeaning: String,
        contextualMeaning: String,
        pronunciationHint: String,
        partOfSpeech: String? = nil,
        register: Register = .unknown,
        usageNote: String? = nil,
        culturalNote: String? = nil,
        regionalNote: String? = nil,
        example: LocalizedPhrase? = nil,
        related: [String] = []
    ) {
        self.nativeScript = nativeScript
        self.transliteration = transliteration
        self.englishMeaning = englishMeaning
        self.contextualMeaning = contextualMeaning
        self.pronunciationHint = pronunciationHint
        self.partOfSpeech = partOfSpeech
        self.register = register
        self.usageNote = usageNote
        self.culturalNote = culturalNote
        self.regionalNote = regionalNote
        self.example = example
        self.related = related
    }
}

public struct ClarificationPrompt: Codable, Equatable, Sendable {
    public var question: String
    public var options: [String]

    public init(question: String, options: [String]) {
        self.question = question
        self.options = options
    }
}

public struct AlternativeReading: Codable, Equatable, Sendable {
    public var transliteration: String
    public var englishMeaning: String

    public init(transliteration: String, englishMeaning: String) {
        self.transliteration = transliteration
        self.englishMeaning = englishMeaning
    }
}

/// Structured explanation returned by the AI service.
public struct RewindExplanation: Codable, Equatable, Sendable {
    public var status: ExplanationStatus
    public var kind: RewindQuestionKind
    /// One or two short English sentences suitable for speaking in an ear.
    public var spokenSummary: String
    public var heard: HeardUtterance?
    public var items: [VocabularyExplanation]
    public var suggestedReplies: [LocalizedPhrase]
    public var grammarNote: String?
    public var clarification: ClarificationPrompt?
    public var alternatives: [AlternativeReading]
    public var uncertaintyNote: String?

    public init(
        status: ExplanationStatus,
        kind: RewindQuestionKind,
        spokenSummary: String,
        heard: HeardUtterance? = nil,
        items: [VocabularyExplanation] = [],
        suggestedReplies: [LocalizedPhrase] = [],
        grammarNote: String? = nil,
        clarification: ClarificationPrompt? = nil,
        alternatives: [AlternativeReading] = [],
        uncertaintyNote: String? = nil
    ) {
        self.status = status
        self.kind = kind
        self.spokenSummary = spokenSummary
        self.heard = heard
        self.items = items
        self.suggestedReplies = suggestedReplies
        self.grammarNote = grammarNote
        self.clarification = clarification
        self.alternatives = alternatives
        self.uncertaintyNote = uncertaintyNote
    }
}

// MARK: - Validation

public enum ExplanationValidationError: Error, Equatable, Sendable {
    case emptySummary
    case answeredWithoutContent
    case clarificationMissingOptions
    case translationWithoutSpeech
}

/// Validates AI output before it is shown, spoken or saved.
///
/// Hard failures throw. Recoverable problems (for example a "native script"
/// field that contains no native characters) are repaired by blanking the
/// field, and a warning is recorded so the UI never presents bad data as fact.
public struct ExplanationValidator: Sendable {
    public static let maxItems = 5
    public static let maxSummaryCharacters = 420

    public let language: HeritageLanguage

    public init(language: HeritageLanguage) {
        self.language = language
    }

    public struct Result: Sendable, Equatable {
        public var explanation: RewindExplanation
        public var warnings: [String]

        /// Only a deliberate request for a reply can add a second spoken
        /// phrase. A repaired or uncertain answer stays on the screen.
        public func replyForPlayback(requestedKind: RewindQuestionKind) -> String? {
            guard requestedKind == .respond, explanation.status == .answered,
                  explanation.kind == .respond, warnings.isEmpty,
                  explanation.uncertaintyNote?.isEmpty != false,
                  let phrase = explanation.suggestedReplies.first,
                  !phrase.nativeScript.isEmpty, phrase.nativeScript.count <= 200,
                  !phrase.nativeScript.contains(where: { "/／⁄()（）[]".contains($0) }),
                  !phrase.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return phrase.nativeScript
        }
    }

    public func validate(_ raw: RewindExplanation) throws -> Result {
        if raw.status == .noRelevantSpeech,
           !raw.alternatives.isEmpty || !raw.items.isEmpty || raw.heard != nil ||
           !raw.suggestedReplies.isEmpty || raw.grammarNote?.isEmpty == false || raw.clarification != nil {
            throw ExplanationValidationError.translationWithoutSpeech
        }
        var e = raw
        var warnings: [String] = []

        e.spokenSummary = e.spokenSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !e.spokenSummary.isEmpty else { throw ExplanationValidationError.emptySummary }
        if e.spokenSummary.count > Self.maxSummaryCharacters {
            e.spokenSummary = String(e.spokenSummary.prefix(Self.maxSummaryCharacters))
            warnings.append("Summary truncated")
        }

        if e.items.count > Self.maxItems {
            e.items = Array(e.items.prefix(Self.maxItems))
            warnings.append("Extra items dropped")
        }

        let config = language.configuration
        func repair(_ native: inout String, _ reading: inout String, field: String) -> Bool {
            native = native.trimmingCharacters(in: .whitespacesAndNewlines)
            reading = reading.trimmingCharacters(in: .whitespacesAndNewlines)
            if !native.isEmpty && !config.isValidNativeForm(native) {
                warnings.append("\(field) was not in \(config.scriptName)")
                native = ""
                if config.isLatinScript { return false }
            }
            if !reading.isEmpty && !LanguageConfiguration.isValidReading(reading) {
                warnings.append("\(field) had an invalid reading")
                return false
            }
            if config.isLatinScript {
                if native.isEmpty { native = reading }
                reading = native
            }
            return !reading.isEmpty || !native.isEmpty
        }

        e.alternatives.removeAll { !LanguageConfiguration.isValidReading($0.transliteration) }

        e.items = e.items.compactMap { item in
            var item = item
            item.englishMeaning = item.englishMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
            guard repair(&item.nativeScript, &item.transliteration, field: "Word"),
                  !item.englishMeaning.isEmpty else {
                warnings.append("Dropped an incomplete vocabulary item")
                return nil
            }
            // Use the same pronunciation tip as the local lookup when the
            // whole quote and focus match, including for a longer recording.
            if e.status == .answered, e.kind == .word, let quote = e.heard?.nativeScript,
               let lesson = ReplyPractice.examples(in: language).first(where: {
                   $0.question.nativeScript == quote && $0.focus.nativeScript == item.nativeScript
               }), case .standalone(let cue) = lesson.rewindUse {
                item.pronunciationHint = cue
            }
            if var example = item.example {
                item.example = repair(&example.nativeScript, &example.transliteration, field: "Example") ? example : nil
            }
            return item
        }

        if var heard = e.heard {
            e.heard = repair(&heard.nativeScript, &heard.transliteration, field: "Sentence") ? heard : nil
        }

        e.suggestedReplies = e.suggestedReplies.compactMap { reply in
            var reply = reply
            guard repair(&reply.nativeScript, &reply.transliteration, field: "Reply"),
                  !reply.english.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            // Use the same reading as offline practice for an exact match.
            // Avoid guessing at the pronunciation of part of a sentence.
            if language == .tamil || language == .malayalam || language == .hindi {
                let matches = ReplyPractice.examples(in: language)
                    .flatMap { [$0.question, $0.focus, $0.reply] }
                    .filter { $0.nativeScript == reply.nativeScript }
                let readings = Set(matches.map(\.transliteration))
                if readings.count == 1, let reading = readings.first { reply.transliteration = reading }
            }
            return reply
        }

        switch e.status {
        case .needsClarification:
            var seen: Set<String> = []
            let options = (e.clarification?.options ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
            guard let question = e.clarification?.question.trimmingCharacters(in: .whitespacesAndNewlines), !question.isEmpty, options.count >= 2 else {
                throw ExplanationValidationError.clarificationMissingOptions
            }
            e.clarification = ClarificationPrompt(question: question, options: Array(options.prefix(4)))
        case .answered:
            if e.kind == .respond && e.suggestedReplies.isEmpty {
                throw ExplanationValidationError.answeredWithoutContent
            }
            if e.items.isEmpty && e.heard == nil && e.suggestedReplies.isEmpty && (e.grammarNote ?? "").isEmpty {
                throw ExplanationValidationError.answeredWithoutContent
            }
            // In bilingual probes the model sometimes used a different
            // sense in its summary than on the card. Use one source for both.
            if e.kind == .word, raw.items.count == 1, let item = e.items.first,
               !item.transliteration.isEmpty, e.uncertaintyNote?.isEmpty != false {
                let summary = "\(item.transliteration) means \(item.englishMeaning)"
                e.spokenSummary = String(summary.prefix(Self.maxSummaryCharacters))
            }
            // Keep English synthesis in English. The first suggestion is
            // pronounced separately in its own voice when explicitly requested.
            if e.kind == .respond, let reply = e.suggestedReplies.first, e.uncertaintyNote?.isEmpty != false {
                let source = e.heard?.englishNatural.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let intro = source.isEmpty ? "" : "They said, “\(source)” "
                let message = "\(intro)One way to reply means “\(reply.english)”"
                if message.count <= Self.maxSummaryCharacters { e.spokenSummary = message }
            }
            e.clarification = nil
        case .uncertain, .noRelevantSpeech:
            e.clarification = nil
        }

        return Result(explanation: e, warnings: warnings)
    }
}
