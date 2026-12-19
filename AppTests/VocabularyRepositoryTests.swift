import Foundation
import LanguifyKit
import SwiftData
import Testing
@testable import Languify

@MainActor
struct VocabularyRepositoryTests {
    let container = try! LanguifySchema.open(syncWithICloud: false, inMemory: true).0
    var repo: VocabularyRepository { VocabularyRepository(context: container.mainContext) }

    let item = VocabularyExplanation(nativeScript: "മടി", transliteration: "madi", englishMeaning: "laziness", contextualMeaning: "being lazy", pronunciationHint: "MA-di", register: .informal)

    @Test func savesWithContextAndDeduplicates() {
        let heard = HeardUtterance(nativeScript: "", transliteration: "avanu madi aanu", englishNatural: "He's lazy")
        repo.save([item], language: .malayalam, heard: heard, fallbackContext: nil, source: .liveRewind)
        repo.save([item], language: .malayalam, heard: nil, fallbackContext: "other", source: .liveRewind)
        let all = repo.entries()
        #expect(all.count == 1)
        #expect(all[0].encounterCount == 2)
        #expect(all[0].contextSentence == "avanu madi aanu")
        #expect(all[0].status == .new)
    }

    @Test func correctionsSurviveLaterExplanations() {
        let entry = repo.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind)[0]
        repo.writeManual(entry, language: .malayalam, nativeScript: "മടി", transliteration: "madi", englishMeaning: "reluctance", topics: "")
        #expect(entry.originalEnglishMeaning == "laziness")
        repo.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind)
        #expect(repo.entries().count == 1)
        #expect(entry.englishMeaning == "reluctance")
        #expect(entry.userEdited)
    }

    @Test func manualTopicsAndDuplicateEditAreAtomic() throws {
        let r = repo
        #expect(r.writeManual(nil, language: .malayalam, nativeScript: "", transliteration: " madi ", englishMeaning: "reluctance", topics: "Family, family, Home"))
        #expect(!r.writeManual(nil, language: .malayalam, nativeScript: "", transliteration: "MADI", englishMeaning: "other", topics: ""))
        #expect(r.lastError != nil)
        #expect(r.entries().count == 1)
        let entry = try #require(r.entries().first)
        #expect(entry.tags == ["Family", "Home"])
        #expect(r.writeManual(nil, language: .malayalam, nativeScript: "", transliteration: "mazha", englishMeaning: "rain", topics: "Weather"))
        #expect(!r.writeManual(entry, language: .malayalam, nativeScript: "", transliteration: "mazha", englishMeaning: "rain", topics: ""))
        #expect(entry.englishMeaning == "reluctance")
        #expect(entry.tags == ["Family", "Home"])
    }

    @Test func separateJournalAndReviewQueuesForEveryLanguage() throws {
        let r = repo
        for language in HeritageLanguage.allCases {
            let phrase = try #require(ReplyPractice.examples(in: language).first?.focus)
            let reading = language.configuration.isLatinScript ? "" : phrase.transliteration
            #expect(r.writeManual(nil, language: language, nativeScript: phrase.nativeScript,
                                 transliteration: reading, englishMeaning: phrase.english, topics: "Family"))
            #expect(r.recentTransliterations(language: language) == [phrase.transliteration])
        }
        #expect(r.entries().count == 7)
        for language in HeritageLanguage.allCases {
            let entry = try #require(r.entries(language: language).first)
            #expect(entry.language == language)
            #expect(r.dueCount(language: language) == 1)
            r.review(entry, grade: .good)
            #expect(r.dueCount(language: language) == 0)
        }
        #expect(r.deleteLearningHistory())
        for language in HeritageLanguage.allCases {
            #expect(r.dueCount(language: language) == 1)
        }
    }

    @Test func noUnverifiedTranscriptFragmentInJournal() {
        let words = repo.save([item], language: .malayalam, heard: nil, fallbackContext: "Unrelated private details", source: .liveRewind)
        #expect(words.first?.contextSentence == nil)
    }

    @Test func journalSurvivesReopenAndDeletion() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func open() throws -> ModelContainer {
            let schema = Schema(LanguifySchema.models)
            let config = ModelConfiguration(schema: schema, url: root.appending(path: "test.store"), cloudKitDatabase: .none)
            return try ModelContainer(for: schema, configurations: config)
        }
        let identifier: UUID = try autoreleasepool {
            let database = try open()
            let journal = VocabularyRepository(context: database.mainContext)
            let entry = try #require(journal.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind).first)
            journal.toggleFavorite(entry)
            journal.review(entry, grade: .good)
            return entry.id
        }
        try autoreleasepool {
            let database = try open()
            let journal = VocabularyRepository(context: database.mainContext)
            let entry = try #require(journal.entry(id: identifier))
            #expect(entry.isFavorite)
            #expect(entry.reviews?.count == 1)
            #expect(entry.dueAt != nil)
            #expect(journal.deleteAll())
        }
        let reopened = try open()
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<VocabularyEntry>()) == 0)
        #expect(try reopened.mainContext.fetchCount(FetchDescriptor<ReviewRecord>()) == 0)
    }

    @Test func reviewSchedulesWithFSRS() {
        let entry = repo.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind)[0]
        let now = Date()
        let due = repo.review(entry, grade: .good, now: now)
        #expect(entry.reviewCount == 1)
        #expect(entry.stability == FSRSScheduler.defaultWeights[2])
        #expect(due > now.addingTimeInterval(86_400))
        #expect(entry.reviews?.count == 1)
        #expect(repo.dueCount(language: .malayalam, now: now) == 0)

        repo.review(entry, grade: .again, now: due)
        #expect(entry.lapseCount == 1)
        #expect(repo.dueCount(language: .malayalam, now: due.addingTimeInterval(3_600)) == 1)
    }

    @Test func languageFilterAndExport() throws {
        repo.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind)
        let tamil = VocabularyExplanation(nativeScript: "சோம்பல்", transliteration: "sombal", englishMeaning: "laziness", contextualMeaning: "", pronunciationHint: "")
        repo.save([tamil], language: .tamil, heard: nil, fallbackContext: nil, source: .suggestion)
        #expect(repo.entries(language: .tamil).count == 1)
        #expect(repo.entries().count == 2)
        let (vocab, _) = try repo.exportPayload()
        #expect(Set(vocab.map(\.language)) == ["ml", "ta"])
    }

    @Test func deleteHistoryKeepsWordsDeleteAllRemovesThem() {
        let entry = repo.save([item], language: .malayalam, heard: nil, fallbackContext: nil, source: .liveRewind)[0]
        repo.review(entry, grade: .easy)
        repo.deleteLearningHistory()
        #expect(repo.entries().count == 1)
        #expect(entry.reviewCount == 0)
        #expect(entry.memory == nil)
        repo.deleteAll()
        #expect(repo.entries().isEmpty)
    }
}

@MainActor
struct PreferencesStoreTests {
    @Test func persistsAndResets() {
        let defaults = UserDefaults(suiteName: "prefs.\(UUID().uuidString)")!
        let store = PreferencesStore(defaults: defaults)
        store.preferences.language = .tamil
        store.preferences.rewindDuration = .twoMinutes
        store.ledger.record(.rewindQuestion, at: Date())
        let reloaded = PreferencesStore(defaults: defaults)
        #expect(reloaded.preferences.language == .tamil)
        #expect(reloaded.preferences.rewindDuration == .twoMinutes)
        #expect(reloaded.ledger.used(.rewindQuestion) == 1)
        reloaded.resetAll()
        #expect(PreferencesStore(defaults: defaults).preferences == UserPreferences())
    }

    @Test func previouslyStoredConsentDoesNotCoverChangedDisclosure() {
        let defaults = UserDefaults(suiteName: "prefs.\(UUID())")!
        let store = PreferencesStore(defaults: defaults)
        store.preferences.language = .tamil
        store.preferences.cloudProcessingConsent = true
        store.preferences.proactiveSuggestions = true
        defaults.set("previous-processor", forKey: "languify.ai-disclosure.v2")
        let restored = PreferencesStore(defaults: defaults)
        #expect(restored.language == .tamil)
        #expect(!restored.preferences.cloudProcessingConsent)
        #expect(!restored.preferences.proactiveSuggestions)
    }

    @Test func onboardingSeedsProfile() {
        let store = PreferencesStore(defaults: UserDefaults(suiteName: "prefs.\(UUID().uuidString)")!)
        store.preferences.selfRating = SelfRating(comprehension: 5, speaking: 1, reading: 1)
        store.completeOnboarding()
        #expect(store.preferences.hasCompletedOnboarding)
        #expect(store.profile.score(.listening).estimated == 100)
        #expect(store.profile.score(.speaking).estimated == 0)
    }
}

/// Verifies the transcriber's buffer conversion, which runs before Apple's
/// speech model sees any audio.
struct TranscriberBufferTests {
    @Test func wrapsSamplesWithoutConversion() throws {
        let snapshot = AudioSnapshot(samples: [0.1, -0.2, 0.3], sampleRate: 16_000)
        let format = AudioCaptureEngine.targetFormat
        let buffer = try OnDeviceTranscriber.makeBuffer(snapshot, format: format)
        #expect(buffer.frameLength == 3)
        #expect(abs(buffer.floatChannelData![0][1] + 0.2) < 0.0001)
    }

    @Test func resamplesToAnalyzerFormat() throws {
        let snapshot = AudioSnapshot(samples: Array(repeating: 0.1, count: 16_000), sampleRate: 16_000)
        let target = try #require(AVAudioFormatFactory.int16(sampleRate: 8_000))
        let buffer = try OnDeviceTranscriber.makeBuffer(snapshot, format: target)
        #expect(buffer.format.sampleRate == 8_000)
        #expect(abs(Int(buffer.frameLength) - 8_000) < 200)
    }
}

import AVFoundation

enum AVAudioFormatFactory {
    static func int16(sampleRate: Double) -> AVAudioFormat? {
        AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: sampleRate, channels: 1, interleaved: true)
    }
}
