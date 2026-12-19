import Foundation
import Testing
@testable import LanguifyKit

@Suite("Offline replies")
struct ReplyPracticeTests {
    @Test(arguments: HeritageLanguage.allCases)
    func examplesHaveConsistentScriptsAndSolvableReplies(language: HeritageLanguage) {
        let examples = ReplyPractice.examples(in: language)
        #expect(examples.count == 6)
        #expect(Set(examples.map(\.scene)).count == examples.count)
        #expect(Set(examples.map(\.focus)).count == examples.count)
        #expect(Set(examples.map(\.question)).count == examples.count)
        for example in examples {
            for phrase in [example.question, example.focus, example.reply] {
                #expect(language.configuration.containsNativeScript(phrase.nativeScript))
                #expect(language.configuration.nativeScriptRatio(phrase.nativeScript) > 0.95)
                #expect(!phrase.transliteration.isEmpty)
                if language == .spanish || language == .french {
                    #expect(phrase.nativeScript == phrase.transliteration)
                } else {
                    #expect(!language.configuration.containsNativeScript(phrase.transliteration))
                }
                #expect(!phrase.english.isEmpty)
            }
            #expect(!example.note.isEmpty)
            #expect(example.question.nativeScript.lowercased().contains(example.focus.nativeScript))
            #expect(example.question.transliteration.lowercased().contains(example.focus.transliteration))
            #expect(QuizGenerator.blank(example.focus.transliteration, in: example.question.transliteration) != nil)
            for seed in 1...10 {
                var rng = SeededGenerator(seed: UInt64(seed))
                var puzzle = SentenceTiles(example.reply.transliteration, using: &rng)
                #expect(puzzle.words.count >= 3)
                #expect(puzzle.words.allSatisfy { $0.contains(where: \.isLetter) })
                #expect(puzzle.choices.sorted() == Array(puzzle.words.indices))
                #expect(puzzle.choices != Array(puzzle.words.indices))
                for index in puzzle.words.indices { puzzle.select(index) }
                #expect(puzzle.matchesExample)
                #expect(puzzle.answer == example.reply.transliteration)
            }
        }
    }

    @Test func repeatedWordsAreIndependentAndReversible() {
        var rng = SeededGenerator(seed: 50)
        var puzzle = SentenceTiles("vaa  vaa amma", using: &rng)
        for index in [-1, 1, 1, 999, 2, 0] { puzzle.select(index) }
        #expect(puzzle.answer == "vaa amma vaa")
        #expect(puzzle.isComplete && !puzzle.matchesExample)
        puzzle.undo()
        #expect(!puzzle.isComplete)
        puzzle.reset()
        puzzle.undo()
        for index in [1, 0, 2] { puzzle.select(index) }
        #expect(puzzle.matchesExample)
    }

    @Test func emptySentencesNeverScore() {
        var rng = SeededGenerator(seed: 14)
        let puzzle = SentenceTiles("  ", using: &rng)
        #expect(!puzzle.matchesExample)
        #expect(puzzle.choices.isEmpty)
    }
}
