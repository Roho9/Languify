import Foundation
import LanguifyKit

// Usage: swift run -c release LanguifyBench <command> [--quick] [--impl name,...]
let args = CommandLine.arguments.dropFirst()
let command = args.first ?? "help"
let quick = args.contains("--quick")
let impls = args.firstIndex(of: "--impl").flatMap { args.index(after: $0) < args.endIndex ? args[args.index(after: $0)] : nil }?
    .split(separator: ",").map(String.init) ?? []

do {
    switch command {
    case "buffer":
        try BufferBench.run(implementations: impls, quick: quick)
    case "memprobe":
        try MemoryProbe.runAll()
    case "memprobe-one":
        let rest = Array(args.dropFirst())
        MemoryProbe.run(implementation: rest[0], seconds: Double(rest[1]) ?? 60)
    case "asr":
        try await ASRBench.run(ASROptions(Array(args.dropFirst())))
    case "asr-profile", "asr-variants":
        let options = try ASROptions(Array(args.dropFirst()), singleClip: true)
        let localeID = (options.language ?? .tamil).configuration.speechLocaleIdentifier
        print("Speech locale \(localeID)")
        if command == "asr-profile" {
            try await ASRProfile.run(path: options.audioPath, localeID: localeID, iterations: 21)
        } else {
            try await ASRVariants.run(path: options.audioPath, localeID: localeID, iterations: 11)
        }
    default:
        print("""
        Commands: buffer, memprobe, asr, asr-profile, asr-variants
        asr [--language CODE] [--manifest PATH] [--locales PRIMARY[,ENGLISH]] [--limit N] [--buffer] [--vad] [--sequential]
        asr-profile | asr-variants [--language CODE] [PATH]
        Without a path, --language uses the generated smoke set. No arguments uses the historical Tamil pilot.
        Language codes: \(HeritageLanguage.allCases.map(\.rawValue).joined(separator: ", "))
        """)
    }
} catch {
    print("Benchmark failed: \(error.localizedDescription)")
    exit(1)
}
