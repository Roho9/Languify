@preconcurrency import AVFoundation
import Foundation
import Speech

/// Compares transcriber configurations and finishing strategies on the same
/// clip to explain the fixed ~430 ms finalisation cost.
enum ASRVariants {
    struct Variant {
        let name: String
        let make: (Locale) -> SpeechTranscriber
        let finish: String
    }

    static func run(path: String, localeID: String, iterations: Int) async throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).deletingLastPathComponent()
        let url = root.appending(path: path)
        let locale = try await ASRBench.supportedLocale(localeID)
        let module = SpeechTranscriber(locale: locale, preset: .transcription)
        guard await AssetInventory.status(forModules: [module]) == .installed else {
            throw BenchmarkError("Run asr in file mode first to install the \(localeID) model")
        }
        let variants: [Variant] = [
            Variant(name: "shipping (alts+time+conf), finalizeAndFinish", make: { SpeechTranscriber(locale: $0, transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [.audioTimeRange, .transcriptionConfidence]) }, finish: "finalizeAndFinish"),
            Variant(name: "no options, finalizeAndFinish", make: { SpeechTranscriber(locale: $0, transcriptionOptions: [], reportingOptions: [], attributeOptions: []) }, finish: "finalizeAndFinish"),
            Variant(name: "preset .transcription", make: { SpeechTranscriber(locale: $0, preset: .transcription) }, finish: "finalizeAndFinish"),
            Variant(name: "shipping, finalizeAndFinishThroughEndOfInput", make: { SpeechTranscriber(locale: $0, transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [.audioTimeRange, .transcriptionConfidence]) }, finish: "throughEnd"),
            Variant(name: "shipping, volatile results, finalizeAndFinish", make: { SpeechTranscriber(locale: $0, transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions, .volatileResults], attributeOptions: [.audioTimeRange, .transcriptionConfidence]) }, finish: "finalizeAndFinish"),
        ]
        for v in variants {
            var times: [Double] = []
            var characters = 0
            for _ in 0..<iterations {
                let start = DispatchTime.now().uptimeNanoseconds
                let transcriber = v.make(locale)
                let analyzer = SpeechAnalyzer(modules: [transcriber])
                let file = try AVAudioFile(forReading: url)
                let collector = Task { () throws -> Int in
                    var out = 0
                    for try await r in transcriber.results where r.isFinal { out += r.text.characters.count }
                    return out
                }
                if v.finish == "throughEnd" {
                    try await analyzer.start(inputSequence: AsyncStream<AnalyzerInput> { $0.finish() })
                    _ = try await analyzer.analyzeSequence(from: file)
                    try await analyzer.finalizeAndFinishThroughEndOfInput()
                } else if let end = try await analyzer.analyzeSequence(from: file) {
                    try await analyzer.finalizeAndFinish(through: end)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
                characters = try await collector.value
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            }
            print(String(format: "%-48@ p50 %6.1f ms  min %6.1f  | %d characters", v.name as NSString, percentile(Array(times.dropFirst()), 50), times.dropFirst().min() ?? 0, characters))
        }
    }
}

extension SpeechTranscriber.Result {
    var isFinal: Bool { resultsFinalizationTime >= range.end }
}
