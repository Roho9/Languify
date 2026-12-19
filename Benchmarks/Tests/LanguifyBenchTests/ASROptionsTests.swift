import Foundation
import LanguifyKit
import Testing
@testable import LanguifyBench

@Suite("Speech benchmark configuration")
struct ASROptionsTests {
    private func manifest(_ language: HeritageLanguage?, name: String = "synthetic") -> ASRBench.Manifest {
        .init(dataset: name, source_label: "synthetic", language: language,
              clips: [.init(clip_id: "1", sentence_id: "1", condition: "clean", rate: "normal", snr_db: nil, path: "1.wav")])
    }

    @Test func fixtureLocalesMatchTheAppAndManifest() throws {
        struct Sample: Decodable { let text: String; let target: String }
        struct Fixture: Decodable { let locales: [String]; let samples: [Sample] }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "Fixtures/asr_smoke.json"))
        let fixtures = try JSONDecoder().decode([String: Fixture].self, from: data)
        #expect(Set(fixtures.keys) == Set(HeritageLanguage.allCases.map(\.rawValue)))
        for lang in HeritageLanguage.allCases {
            let fixture = try #require(fixtures[lang.rawValue])
            let explicit = try ASROptions(["--language", lang.rawValue])
            let implicit = try ASROptions(["--manifest", "sample.json"])
            #expect(try explicit.resolve(manifest(nil)).1 == fixture.locales)
            #expect(try implicit.resolve(manifest(lang)).1 == fixture.locales)
            #expect(explicit.manifestPath.contains("asr_smoke_\(lang.rawValue)_v1"))
            #expect(try ASROptions(["--language", lang.rawValue], singleClip: true).audioPath.contains("asr_smoke_\(lang.rawValue)_v1"))
            for sample in fixture.samples {
                #expect(lang.configuration.containsNativeScript(sample.target))
                #expect(sample.text.contains(sample.target))
            }
        }
    }

    @Test func historicalDefaultsAndSinglePass() throws {
        let legacy = manifest(nil, name: "asr_windows_v1")
        #expect(try ASROptions([]).resolve(legacy).1 == ["ta-IN", "en-IN"])
        #expect(try ASROptions(["--locales", "ta-IN"]).resolve(legacy).1 == ["ta-IN"])
        #expect(try ASROptions(["--language", "zh", "test.wav"], singleClip: true).audioPath == "test.wav")
    }

    @Test func rejectsConflictsAndInvalidArguments() throws {
        for args in [["--language", "en"], ["--language"], ["--language", "--vad"], ["--limit", "-1"],
                     ["--limit", "0"], ["--vad", "--vad"], ["--typo"]] {
            #expect(throws: BenchmarkError.self) { try ASROptions(args) }
        }
        #expect(throws: BenchmarkError.self) { try ASROptions([]).resolve(manifest(nil)) }
        #expect(throws: BenchmarkError.self) { try ASROptions(["--language", "fr"]).resolve(manifest(.spanish)) }
        #expect(throws: BenchmarkError.self) { try ASROptions(["--language", "fr"]).resolve(manifest(nil, name: "asr_windows_v1")) }
        for invalid in ["hi-IN,en-US", "en-IN", "hi-IN,", "ta-IN", "hi-IN,hi-IN"] {
            #expect(throws: BenchmarkError.self) { try ASROptions(["--locales", invalid]).resolve(manifest(.hindi)) }
        }
    }
}
