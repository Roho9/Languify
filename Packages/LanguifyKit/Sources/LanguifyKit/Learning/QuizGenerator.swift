import Foundation

public enum QuizQuestionType: String, Codable, Sendable {
    /// Shown the heritage word, pick its English meaning.
    case meaningRecognition
    /// Shown the English meaning, pick the heritage word.
    case vocabularyRecall
    /// Shown the original sentence with the word blanked out, pick the word.
    case contextualSelection
    /// Listen to the word (synthesised), pick the meaning.
    case listening
}

public struct QuizQuestion: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let type: QuizQuestionType
    public let prompt: String
    /// Text to synthesise for listening questions.
    public let audioText: String?
    public let options: [String]
    public let correctIndex: Int
    public let cardID: UUID

    public var correctAnswer: String { options[correctIndex] }
}

/// Generates multiple-choice quizzes on-device from the learner's own saved
/// vocabulary, so quizzes work offline and reflect words they actually heard.
public struct QuizGenerator: Sendable {
    public init() {}

    public func makeQuiz<R: RandomNumberGenerator>(
        from cards: [StudyCard],
        count: Int,
        includeListening: Bool,
        using rng: inout R
    ) -> [QuizQuestion] {
        guard count > 0 else { return [] }
        let usable = cards.filter { !Self.key($0.transliteration).isEmpty && !Self.key($0.englishMeaning).isEmpty }
        guard Set(usable.map { Self.key($0.englishMeaning) }).count >= 4 else { return [] }

        var questions: [QuizQuestion] = []
        for card in usable.shuffled(using: &rng).prefix(count) {
            var types: [QuizQuestionType] = [.meaningRecognition, .vocabularyRecall]
            if let sentence = card.contextSentence, Self.blank(card.transliteration, in: sentence) != nil {
                types.append(.contextualSelection)
            }
            if includeListening && !card.nativeScript.isEmpty { types.append(.listening) }
            let type = types.randomElement(using: &rng) ?? .meaningRecognition
            if let q = makeQuestion(type: type, card: card, pool: usable, rng: &rng) {
                questions.append(q)
            }
        }
        return questions
    }

    public func makeQuestion<R: RandomNumberGenerator>(type: QuizQuestionType, card: StudyCard, pool: [StudyCard], rng: inout R) -> QuizQuestion? {
        let wordKey = Self.key(card.transliteration)
        let meaningKey = Self.key(card.englishMeaning)
        guard !wordKey.isEmpty, !meaningKey.isEmpty else { return nil }
        let others = pool.filter {
            $0.id != card.id && Self.key($0.transliteration) != wordKey && Self.key($0.englishMeaning) != meaningKey
        }
        func word(_ c: StudyCard) -> String { c.transliteration }
        let prompt: String
        let correct: String
        let distractorSource: [String]
        var audio: String?

        switch type {
        case .meaningRecognition:
            prompt = "What does \u{201C}\(card.transliteration)\u{201D} mean?"
            correct = card.englishMeaning
            distractorSource = others.map(\.englishMeaning)
        case .vocabularyRecall:
            prompt = "Which word means \u{201C}\(card.englishMeaning)\u{201D}?"
            correct = word(card)
            distractorSource = others.map(word)
        case .contextualSelection:
            guard let sentence = card.contextSentence, let blanked = Self.blank(card.transliteration, in: sentence) else { return nil }
            prompt = "Fill in the blank: \(blanked)"
            correct = word(card)
            distractorSource = others.map(word)
        case .listening:
            prompt = "Listen, then choose the meaning."
            audio = card.nativeScript.isEmpty ? card.transliteration : card.nativeScript
            correct = card.englishMeaning
            distractorSource = others.map(\.englishMeaning)
        }

        var seen = Set<String>([Self.key(correct), ""])
        let distractors = distractorSource
            .filter { seen.insert(Self.key($0)).inserted }
            .sorted()
            .shuffled(using: &rng)
            .prefix(3)
        guard distractors.count == 3 else { return nil }
        var options = Array(distractors) + [correct]
        options.shuffle(using: &rng)
        guard let index = options.firstIndex(of: correct) else { return nil }
        return QuizQuestion(id: UUID(), type: type, prompt: prompt, audioText: audio, options: options, correctIndex: index, cardID: card.id)
    }

    private static func key(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// Only blank a complete word or phrase. A repeated answer would give
    /// away the solution, so those sentences use a different question type.
    /// Preserve accents and Pinyin tones since they can distinguish words.
    static func blank(_ word: String, in sentence: String) -> String? {
        guard !key(word).isEmpty else { return nil }
        func partOfWord(_ ch: Character) -> Bool { ch.isLetter || ch.isNumber || ch == "'" || ch == "’" }
        var answer: Range<String.Index>?
        var start = sentence.startIndex
        while start < sentence.endIndex,
              let range = sentence.range(of: word, options: [.caseInsensitive], range: start..<sentence.endIndex) {
            guard !range.isEmpty else { return nil }
            start = range.upperBound
            if range.lowerBound > sentence.startIndex && partOfWord(sentence[sentence.index(before: range.lowerBound)]) { continue }
            if range.upperBound < sentence.endIndex && partOfWord(sentence[range.upperBound]) { continue }
            guard answer == nil else { return nil }
            answer = range
        }
        return answer.map { sentence.replacingCharacters(in: $0, with: "_____") }
    }
}

/// Deterministic generator for tests and reproducible quizzes.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }

    public mutating func next() -> UInt64 {
        // SplitMix64
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
