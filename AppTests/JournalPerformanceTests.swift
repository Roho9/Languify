import Foundation
import LanguifyKit
import SwiftData
import Testing
@testable import Languify

/// Synthetic disk workload. Observe the distribution without imposing a
/// machine-dependent threshold on developer and hosted test runners.
@MainActor
struct JournalPerformanceTests {
    @Test func saveAndReviewOneHundredWords() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let schema = Schema(LanguifySchema.models)
        let config = ModelConfiguration(schema: schema, url: root.appending(path: "test.store"), cloudKitDatabase: .none)
        let database = try ModelContainer(for: schema, configurations: config)
        let journal = VocabularyRepository(context: database.mainContext)
        let clock = ContinuousClock()
        var saves: [Duration] = []
        var grades: [Duration] = []
        for index in 0..<100 {
            let start = clock.now
            let saved = journal.writeManual(nil, language: .tamil, nativeScript: "சொல் \(index)",
                                            transliteration: "sol \(index)", englishMeaning: "example", topics: "Practice")
            saves.append(start.duration(to: clock.now))
            try #require(saved)
        }
        let entries = journal.entries()
        try #require(entries.count == 100)
        for entry in entries {
            let start = clock.now
            journal.review(entry, grade: .good)
            grades.append(start.duration(to: clock.now))
            try #require(journal.lastError == nil)
        }
        #expect(try database.mainContext.fetchCount(FetchDescriptor<ReviewRecord>()) == 100)
        for (name, samples) in [("save", saves.sorted()), ("review", grades.sorted())] {
            print("Journal \(name), n=100, p50=\(samples[49]), p95=\(samples[94])")
        }
    }
}
