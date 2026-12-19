import Foundation
import LanguifyKit

struct BenchmarkError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// No options reproduces the historical Tamil pilot. Explicit language selection
/// defaults to the separate, synthetic smoke set generated for that language.
struct ASROptions {
    let language: HeritageLanguage?
    var manifestPath: String
    var audioPath: String
    var locales: [String]?
    var limit: Int?
    var sequential = false
    var buffer = false
    var vad = false

    init(_ arguments: [String], singleClip: Bool = false) throws {
        var args = arguments.makeIterator()
        var selected: HeritageLanguage?
        var manifest: String?
        var audio: String?
        var seen = Set<String>()
        while let flag = args.next() {
            if flag.hasPrefix("--"), !seen.insert(flag).inserted {
                throw BenchmarkError("Duplicate option \(flag)")
            }
            func value() throws -> String {
                guard let next = args.next(), !next.isEmpty, !next.hasPrefix("--") else {
                    throw BenchmarkError("Missing value for \(flag)")
                }
                return next
            }
            switch flag {
            case "--language":
                guard let language = HeritageLanguage(rawValue: try value()) else {
                    throw BenchmarkError("Choose a language from \(HeritageLanguage.allCases.map(\.rawValue).joined(separator: ", "))")
                }
                selected = language
            case "--manifest" where !singleClip: manifest = try value()
            case "--locales" where !singleClip:
                locales = try value().components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            case "--limit" where !singleClip:
                guard let count = Int(try value()), count > 0 else { throw BenchmarkError("--limit must be positive") }
                limit = count
            case "--sequential" where !singleClip: sequential = true
            case "--buffer" where !singleClip: buffer = true
            case "--vad" where !singleClip: vad = true
            default:
                guard singleClip, !flag.hasPrefix("--"), audio == nil else { throw BenchmarkError("Unexpected argument \(flag)") }
                audio = flag
            }
        }
        language = selected
        let smoke = selected.map { "BenchmarkData/Audio/asr_smoke_\($0.rawValue)_v1" }
        manifestPath = manifest ?? smoke.map { "\($0)/manifest.json" } ?? "BenchmarkData/Manifests/asr_tamil_synthetic_v1.json"
        audioPath = audio ?? smoke.map { "\($0)/sample-1.wav" } ?? "BenchmarkData/Audio/asr_tamil_synthetic_v1/ta-001_normal.wav"
    }

    func resolve(_ manifest: ASRBench.Manifest) throws -> (HeritageLanguage, [String]) {
        let legacy = ["asr_tamil_synthetic_v1", "asr_tamil_synthetic_v1_clean_normal", "asr_windows_v1"].contains(manifest.dataset)
        guard let target = manifest.language ?? language ?? (legacy ? .tamil : nil) else {
            throw BenchmarkError("Provide a manifest language or pass --language")
        }
        guard (language == nil || language == target), (!legacy || target == .tamil) else {
            throw BenchmarkError("Language does not match the manifest")
        }
        let primary = target.configuration.speechLocaleIdentifier
        let pair = [primary, target.configuration.englishLocaleIdentifier]
        let requested = locales ?? pair
        guard requested == [primary] || requested == pair else {
            throw BenchmarkError("Use --locales \(primary) or \(pair.joined(separator: ",")) for \(target.displayName)")
        }
        guard !manifest.clips.isEmpty, Set(manifest.clips.map(\.clip_id)).count == manifest.clips.count else {
            throw BenchmarkError("The manifest needs non-empty clips with unique IDs")
        }
        return (target, requested)
    }
}
