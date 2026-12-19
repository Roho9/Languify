import Foundation
import LanguifyKit
import Testing
@testable import Languify

@MainActor
struct LanguageProgressTests {
    @Test func preUpgradeDataStaysWithItsLanguage() throws {
        let suite = "legacy.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let prefs = UserPreferences(language: .tamil, selfRating: .init(comprehension: 5, speaking: 1, reading: 3),
                                    goals: [.speakWithGrandparents], hasCompletedOnboarding: true)
        var oldProfile = LearnerProfile.seeded(from: prefs.selfRating)
        oldProfile.record(.flashcardReviewed(.good))
        defaults.set(try JSONEncoder().encode(prefs), forKey: "languify.preferences.v1")
        defaults.set(try JSONEncoder().encode(oldProfile), forKey: "languify.profile.v1")
        let store = PreferencesStore(defaults: defaults)
        #expect(store.profile == oldProfile)
        let start = store.privacyRevision
        store.preferences.language = .mandarin
        #expect(store.privacyRevision != start)
        #expect(store.profile != oldProfile)
        #expect(store.preferences.goals == [.talkWithFamily])
        let reload = PreferencesStore(defaults: defaults)
        reload.preferences.language = .tamil
        #expect(reload.preferences == prefs)
        #expect(reload.profile == oldProfile)
    }

    @Test func ratingChangesOnlyReseedUntouchedSkills() throws {
        let suite = "ratings.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PreferencesStore(defaults: defaults)
        store.preferences.language = .french
        store.profile.record(.flashcardReviewed(.easy))
        store.profile.recordAssessment(.listening, result: 84, at: Date())
        let previous = store.profile
        store.preferences.selfRating = .init(comprehension: 5, speaking: 1, reading: 2)
        #expect(store.profile.score(.speaking).estimated == 0)
        #expect(store.profile.score(.vocabulary) == previous.score(.vocabulary))
        #expect(store.profile.score(.listening) == previous.score(.listening))
        store.preferences.language = .spanish
        store.preferences.selfRating.speaking = 5
        #expect(store.profile.score(.speaking).estimated == 100)
        store.preferences.language = .french
        #expect(store.profile.score(.speaking).estimated == 0)
    }

    @Test func switchReloadExportAndDeleteSevenLanguages() throws {
        let suite = "switch.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = PreferencesStore(defaults: defaults)
        store.ledger.record(.rewindQuestion, at: Date())
        store.preferences.responseMode = .headphonesOnly
        store.preferences.cloudProcessingConsent = true
        var expected = [HeritageLanguage: LearnerProfile]()
        for (i, language) in HeritageLanguage.allCases.enumerated() {
            store.preferences.language = language
            #expect(store.replies.isEmpty)
            store.preferences.goals = [LearningGoal.allCases[i]]
            store.preferences.selfRating.speaking = i % 5 + 1
            store.preferences.scriptDisplay = i.isMultiple(of: 2) ? .englishFirst : .transliterationFirst
            store.profile.recordAssessment(.listening, result: Double(40 + i), at: Date(timeIntervalSince1970: 1000))
            expected[language] = store.profile
            store.rateReply("At the dinner table", confidence: i.isMultiple(of: 2) ? .withHelp : .onMyOwn)
        }
        store.preferences.cloudProcessingConsent = false
        let reload = PreferencesStore(defaults: defaults)
        for (i, language) in HeritageLanguage.allCases.enumerated().reversed() {
            reload.preferences.language = language
            #expect(reload.preferences.responseMode == .headphonesOnly)
            #expect(!reload.preferences.cloudProcessingConsent)
            #expect(reload.ledger.used(.rewindQuestion) == 1)
            #expect(reload.preferences.goals == [LearningGoal.allCases[i]])
            #expect(reload.learnerSnapshot(recentWords: []).speaking == i % 5 + 1)
            #expect(reload.preferences.scriptDisplay == (i.isMultiple(of: 2) ? .englishFirst : .transliterationFirst))
            #expect(reload.profile == expected[language])
            #expect(reload.replies["At the dinner table"] == (i.isMultiple(of: 2) ? .withHelp : .onMyOwn))
        }
        let export = LearningDataExport(exportedAt: Date(), preferences: reload.preferences, profile: reload.profile,
                                        vocabulary: [], reviews: [], languages: reload.progressByLanguage)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(LearningDataExport.self, from: export.encoded())
        #expect(decoded.languages?.count == 7)
        #expect(decoded.languages?["ar"]?.profile == expected[.arabic])
        reload.resetLearningHistory()
        let cleared = PreferencesStore(defaults: defaults)
        #expect(cleared.progressByLanguage.count == 7)
        for (i, language) in HeritageLanguage.allCases.enumerated() {
            let saved = try #require(cleared.progressByLanguage[language.rawValue])
            #expect(saved.goals == [LearningGoal.allCases[i]])
            #expect(saved.rating.speaking == i % 5 + 1)
            #expect(saved.profile == .seeded(from: saved.rating))
            #expect(saved.replies.isEmpty)
        }
        reload.resetAll()
        let clean = PreferencesStore(defaults: defaults)
        #expect(clean.progressByLanguage.count == 1)
        for language in HeritageLanguage.allCases {
            clean.preferences.language = language
            #expect(clean.profile == .seeded(from: SelfRating()))
            #expect(clean.replies.isEmpty)
        }
    }
}
