import Foundation
import Testing
@testable import LanguifyKit

@Suite("Practice data minimization")
struct PracticeRequestsTests {
    let card = StudyCard(nativeScript: "", transliteration: "vellam", englishMeaning: "water", contextSentence: "private context")
    let allowed = UserPreferences(cloudProcessingConsent: true)

    @Test func optOutBlocksBothRequests() {
        var prefs = allowed
        prefs.cloudProcessingConsent = false
        #expect(PracticeRequests.lesson(preferences: prefs, focus: .grammar, cards: [card]) == nil)
        #expect(PracticeRequests.tutor(preferences: prefs, scenario: "Family", messages: [], text: "hello") == nil)
    }

    @Test func lessonNeverIncludesContextOrRecentWords() throws {
        let request = try #require(PracticeRequests.lesson(preferences: allowed, focus: .grammar, cards: Array(repeating: card, count: 12)))
        #expect(request.words.count == 5)
        #expect(request.words.allSatisfy { $0.context == nil })
        #expect(request.learner.recentWords.isEmpty)
        #expect(!String(decoding: try LanguifyAPIClient.makeEncoder().encode(request), as: UTF8.self).contains("private"))
    }

    @Test func invalidWordsDoNotLeakOrTruncate() {
        var long = card
        long.transliteration = String(repeating: "🔤", count: 41)
        var blank = card
        blank.englishMeaning = "\n "
        #expect(PracticeRequests.lesson(preferences: allowed, focus: .grammar, cards: [long, blank]) == nil)
    }

    @Test func tutorUsesOnlyRecentPracticeText() throws {
        let messages = (0..<10).map { TutorMessage(role: .tutor, transliteration: "line \($0)", nativeScript: "private", english: "private") }
        let request = try #require(PracticeRequests.tutor(preferences: allowed, scenario: "Family", messages: messages, text: "reply"))
        #expect(request.history.map(\.transliteration) == (4..<10).map { "line \($0)" })
        #expect(request.history.allSatisfy { $0.nativeScript.isEmpty && $0.english.isEmpty })
        #expect(request.learner.recentWords.isEmpty)
        #expect(request.learnerUtterance == "reply")
        #expect(PracticeRequests.tutor(preferences: allowed, scenario: "Family", messages: messages, text: String(repeating: "🔤", count: 501)) == nil)
    }
}
