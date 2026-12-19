import Foundation
import LanguifyKit
import SwiftData
import Observation

/// All reads and writes of the vocabulary journal go through here.
@Observable
final class VocabularyRepository {
    var lastError: String?
    let context: ModelContext
    private let scheduler = FSRSScheduler()

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: Queries

    func entries(language: HeritageLanguage? = nil) -> [VocabularyEntry] {
        var descriptor = FetchDescriptor<VocabularyEntry>(sortBy: [SortDescriptor(\.lastEncounteredAt, order: .reverse)])
        if let code = language?.rawValue {
            descriptor.predicate = #Predicate { $0.languageCode == code }
        }
        do { return try context.fetch(descriptor) }
        catch { lastError = "Couldn’t read your journal. Please try again."; return [] }
    }

    func entry(id: UUID) -> VocabularyEntry? {
        var descriptor = FetchDescriptor<VocabularyEntry>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        do { return try context.fetch(descriptor).first }
        catch { lastError = "Couldn’t look up that word."; return nil }
    }

    func entry(key: String) -> VocabularyEntry? {
        var descriptor = FetchDescriptor<VocabularyEntry>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        do { return try context.fetch(descriptor).first }
        catch { lastError = "Couldn’t check for duplicates."; return nil }
    }

    func recentTransliterations(language: HeritageLanguage, limit: Int = 20) -> [String] {
        let code = language.rawValue
        var descriptor = FetchDescriptor<VocabularyEntry>(
            predicate: #Predicate { $0.languageCode == code },
            sortBy: [SortDescriptor(\.lastEncounteredAt, order: .reverse)]
        )
        descriptor.fetchLimit = min(20, max(1, limit))
        guard limit > 0, let entries = try? context.fetch(descriptor) else { return [] }
        return entries.map(\.transliteration).filter { !$0.isEmpty && $0.utf16.count <= 80 }
    }

    func dueCount(language: HeritageLanguage, now: Date = Date()) -> Int {
        ReviewQueue.dueCount(in: entries(language: language).map(\.studyCard), now: now)
    }

    // MARK: Saving from Live Rewind

    /// Saves each explained word, merging with an existing entry when the same
    /// word was saved before. Returns the affected entries.
    @discardableResult
    func save(
        _ items: [VocabularyExplanation],
        language: HeritageLanguage,
        heard: HeardUtterance?,
        fallbackContext: String?,
        source: VocabularySource,
        now: Date = Date()
    ) -> [VocabularyEntry] {
        lastError = nil
        var saved: [VocabularyEntry] = []
        for item in items {
            let key = VocabularyKey.make(language: language, nativeScript: item.nativeScript, transliteration: item.transliteration)
            let entry: VocabularyEntry
            if let existing = self.entry(key: key) {
                existing.apply(item)
                existing.encounterCount += 1
                existing.lastEncounteredAt = now
                entry = existing
            } else {
                guard lastError == nil else { context.rollback(); return [] }
                entry = VocabularyEntry(language: language, explanation: item, source: source, now: now)
                context.insert(entry)
            }
            // Keep only the one sentence the word appeared in.
            if let heard {
                entry.contextSentence = heard.transliteration
                entry.contextSentenceNative = heard.nativeScript.isEmpty ? nil : heard.nativeScript
                entry.contextTranslation = heard.englishNatural
            }
            // A recognizer segment can contain multiple sentences and may
            // refer to an unrelated speaker. Never persist it as a fallback.
            saved.append(entry)
        }
        return persist() ? saved : []
    }

    // MARK: Editing

    @discardableResult
    func writeManual(_ existing: VocabularyEntry?, language: HeritageLanguage, nativeScript: String,
                     transliteration: String, englishMeaning: String, topics: String) -> Bool {
        let original = nativeScript.trimmingCharacters(in: .whitespacesAndNewlines)
        let reading = transliteration.trimmingCharacters(in: .whitespacesAndNewlines)
        let meaning = englishMeaning.trimmingCharacters(in: .whitespacesAndNewlines)
        let language = existing?.language ?? language
        let roman = language.configuration.isLatinScript && reading.isEmpty ? original : reading
        let native = language.configuration.isLatinScript ? roman : original
        let key = VocabularyKey.make(language: language, nativeScript: native, transliteration: roman)
        guard !roman.isEmpty, !meaning.isEmpty, !key.hasSuffix(":") else {
            lastError = language.configuration.isLatinScript ? "Enter a word and its meaning." : "Enter a reading and a meaning."
            return false
        }
        lastError = nil
        if let match = entry(key: key), match.id != existing?.id {
            lastError = "This word is already in your journal. Edit the saved word instead."
            return false
        }
        guard lastError == nil else { return false }
        var seen: Set<String> = []
        let tags = topics.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        guard tags.count <= 10, tags.allSatisfy({ $0.count <= 40 }) else {
            lastError = "Use up to ten topics, each up to 40 characters."
            return false
        }
        if let existing {
            existing.tags = tags
            return persistCorrection(existing, nativeScript: native, transliteration: roman, englishMeaning: meaning)
        }
        let new = VocabularyEntry(language: language, nativeScript: native, transliteration: roman, englishMeaning: meaning)
        new.tags = tags
        new.userEdited = true
        context.insert(new)
        return persist()
    }

    @discardableResult
    private func persistCorrection(_ entry: VocabularyEntry, nativeScript: String, transliteration: String, englishMeaning: String) -> Bool {
        if entry.originalEnglishMeaning == nil, englishMeaning != entry.englishMeaning {
            entry.originalEnglishMeaning = entry.englishMeaning
        }
        entry.nativeScript = nativeScript
        entry.transliteration = transliteration
        entry.englishMeaning = englishMeaning
        entry.key = VocabularyKey.make(language: entry.language, nativeScript: nativeScript, transliteration: transliteration)
        entry.userEdited = true
        return persist()
    }

    func toggleFavorite(_ entry: VocabularyEntry) {
        entry.isFavorite.toggle()
        persist()
    }

    func setMastered(_ entry: VocabularyEntry, _ mastered: Bool) {
        entry.manuallyMastered = mastered
        persist()
    }

    @discardableResult
    func delete(_ entry: VocabularyEntry) -> Bool {
        context.delete(entry)
        return persist()
    }

    // MARK: Review

    /// Applies a review grade with FSRS and returns the next due date.
    @discardableResult
    func review(_ entry: VocabularyEntry, grade: ReviewGrade, now: Date = Date()) -> Date {
        let result = scheduler.schedule(previous: entry.memory, lastReview: entry.lastReviewedAt, grade: grade, now: now)
        entry.stability = result.state.stability
        entry.difficulty = result.state.difficulty
        entry.lastReviewedAt = now
        entry.dueAt = result.due
        entry.reviewCount += 1
        if grade == .again { entry.lapseCount += 1 }
        let record = ReviewRecord(grade: grade, at: now)
        context.insert(record)
        record.entry = entry
        persist()
        return result.due
    }

    // MARK: Data management

    func exportPayload() throws -> ([ExportedVocabulary], [ExportedReview]) {
        let all = try context.fetch(FetchDescriptor<VocabularyEntry>(sortBy: [SortDescriptor(\.lastEncounteredAt, order: .reverse)]))
        let vocab = all.map {
            ExportedVocabulary(
                id: $0.id, language: $0.languageCode, nativeScript: $0.nativeScript, transliteration: $0.transliteration,
                englishMeaning: $0.englishMeaning, contextualMeaning: $0.contextualMeaning, contextSentence: $0.contextSentence,
                encounteredAt: $0.encounteredAt, source: $0.sourceRaw, isFavorite: $0.isFavorite, status: $0.status.rawValue,
                tags: $0.tags, userEdited: $0.userEdited
            )
        }
        let reviews = all.flatMap { entry in
            (entry.reviews ?? []).map { ExportedReview(vocabularyID: entry.id, reviewedAt: $0.reviewedAt, grade: $0.grade) }
        }
        return (vocab, reviews)
    }

    @discardableResult
    func deleteLearningHistory() -> Bool {
        do {
            let words = try context.fetch(FetchDescriptor<VocabularyEntry>())
            for record in try context.fetch(FetchDescriptor<ReviewRecord>()) { context.delete(record) }
            for entry in words {
                entry.stability = nil
                entry.difficulty = nil
                entry.lastReviewedAt = nil
                entry.dueAt = nil
                entry.reviewCount = 0
                entry.lapseCount = 0
                entry.manuallyMastered = false
            }
            return persist()
        } catch { return rollback() }
    }

    @discardableResult
    func deleteAll() -> Bool {
        do {
            for record in try context.fetch(FetchDescriptor<ReviewRecord>()) { context.delete(record) }
            for entry in try context.fetch(FetchDescriptor<VocabularyEntry>()) { context.delete(entry) }
            return persist()
        } catch { return rollback() }
    }

    @discardableResult
    private func persist() -> Bool {
        do {
            try context.save()
            lastError = nil
            return true
        } catch { return rollback() }
    }

    private func rollback() -> Bool {
        context.rollback()
        lastError = "Couldn’t update your journal. Check available storage and try again."
        Log.data.error("Journal transaction failed")
        return false
    }
}
