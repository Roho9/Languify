import Foundation

/// Only these fields are needed for a practice turn. A caller must present
/// the disclosure and receive a specific tap before constructing a request.
public enum PracticeRequests {
    public static let historyLimit = 6
    public static let wordLimit = 5
    public static let textLimit = 1_000

    private static func learner(_ preferences: UserPreferences) -> LearnerSnapshot {
        let rating = preferences.selfRating
        return LearnerSnapshot(comprehension: rating.comprehension, speaking: rating.speaking, reading: rating.reading)
    }

    public static func tutor(
        preferences: UserPreferences, scenario: String, messages: [TutorMessage], text: String
    ) -> TutorTurnRequest? {
        guard preferences.cloudProcessingConsent, text.utf16.count <= textLimit else { return nil }
        let history = messages.suffix(historyLimit).compactMap { message -> TutorMessage? in
            // Exclude translations, script variants and per-message client IDs.
            guard message.transliteration.utf16.count <= textLimit else { return nil }
            return TutorMessage(role: message.role, transliteration: message.transliteration)
        }
        return TutorTurnRequest(
            language: preferences.language, scenario: scenario, history: history,
            learnerUtterance: text, learnerUtteranceConfidence: nil, learner: learner(preferences)
        )
    }

    public static func lesson(
        preferences: UserPreferences, focus: SkillDimension, cards: [StudyCard]
    ) -> LessonRequest? {
        guard preferences.cloudProcessingConsent else { return nil }
        let words = cards.lazy.compactMap { card -> LessonWord? in
            let word = card.transliteration.trimmingCharacters(in: .whitespacesAndNewlines)
            let meaning = card.englishMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...80).contains(word.utf16.count), (1...200).contains(meaning.utf16.count) else { return nil }
            return LessonWord(transliteration: word, english: meaning, context: nil)
        }.prefix(wordLimit)
        guard !words.isEmpty else { return nil }
        return LessonRequest(language: preferences.language, focus: focus, words: Array(words), learner: learner(preferences))
    }
}
