import Foundation
import LanguifyKit
import Testing
@testable import Languify

@MainActor
@Suite("Offline starter curriculum")
struct StarterWordTests {
    @Test(arguments: HeritageLanguage.allCases)
    func starterWordsAreDistinctAndUsableInEveryQuiz(language: HeritageLanguage) throws {
        let words = StarterWords.words(for: language)
        let cards = StarterWords.cards(for: language)
        let count = cards.count
        #expect(count == 21)
        #expect(words.count == count)
        #expect(Set(cards.map { $0.nativeScript.lowercased() }).count == count)
        #expect(Set(cards.map { $0.transliteration.lowercased() }).count == count)
        #expect(Set(cards.map { $0.englishMeaning.lowercased() }).count == count)

        var rng = SeededGenerator(seed: 51)
        for (word, card) in zip(words, cards) {
            #expect(language.configuration.nativeScriptRatio(card.nativeScript) > 0.95)
            #expect(PracticeTarget(word: word).speakable == card.nativeScript)
            if language == .spanish || language == .french {
                #expect(card.nativeScript == card.transliteration)
            } else {
                #expect(!language.configuration.containsNativeScript(card.transliteration))
            }
            for type: QuizQuestionType in [.meaningRecognition, .vocabularyRecall, .listening] {
                let item = try #require(QuizGenerator().makeQuestion(type: type, card: card, pool: cards, rng: &rng))
                #expect(Set(item.options).count == 4)
                #expect(item.correctAnswer == (type == .vocabularyRecall ? word.transliteration : word.english))
                if type == .listening { #expect(item.audioText == word.nativeScript) }
            }
        }
    }

    @Test(arguments: HeritageLanguage.allCases)
    func focusWordsCanBeRecalledInTheOriginalFamilyQuestions(language: HeritageLanguage) throws {
        let cards = StarterWords.cards(for: language)
        var rng = SeededGenerator(seed: 62)
        for example in ReplyPractice.examples(in: language) {
            let card = try #require(cards.first { $0.nativeScript == example.focus.nativeScript })
            #expect(card.contextSentence == example.question.transliteration)
            #expect(card.contextTranslation == example.question.english)
            let item = try #require(QuizGenerator().makeQuestion(type: .contextualSelection, card: card, pool: cards, rng: &rng))
            #expect(item.prompt.contains("_____"))
            #expect(item.correctAnswer == example.focus.transliteration)
            #expect(Set(item.options).count == 4)
        }
    }
}
