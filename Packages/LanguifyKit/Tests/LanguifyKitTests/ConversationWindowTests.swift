import Testing
@testable import LanguifyKit

struct ConversationWindowTests {
    private let quiet = [Int16](repeating: 0, count: 320)
    private let signal = [Int16](repeating: 400, count: 320)

    @Test func boundedPreRollAndTurnTimesExcludeQuiet() throws {
        var window = ConversationWindow()
        for i in 0..<200 {
            #expect(window.append(quiet, startMS: i * 20, possibleEcho: false) == nil)
        }
        for i in 200..<230 {
            #expect(window.append(signal, startMS: i * 20, possibleEcho: false) == nil)
        }
        for i in 230..<254 {
            #expect(window.append(quiet, startMS: i * 20, possibleEcho: false) == nil)
        }
        let completed = window.append(quiet, startMS: 5080, possibleEcho: false)
        let turn = try #require(completed)
        #expect(turn.startMS == 4000)
        #expect(turn.endMS == 4600)
        #expect(turn.audio.samples.count == 320 * (6 + 30 + 25))
        #expect(window.finish() == nil)
    }

    @Test(arguments: ["overlap", "mute", "loss", "invalid", "overflow"])
    func abstainUntilFreshBoundary(_ cause: String) throws {
        var window = ConversationWindow()
        var time = 0
        func submit(_ packet: [Int16], echo: Bool = false) {
            #expect(window.append(packet, startMS: time, possibleEcho: echo) == nil)
            time += 20
        }
        for _ in 0..<30 { submit(signal) }
        switch cause {
        case "overlap": submit(signal, echo: true)
        case "mute": window.gap()
        case "loss": time += 20
        case "invalid": submit([])
        default: for _ in 0..<600 { submit(signal) }
        }
        for _ in 0..<30 { submit(signal) }
        for _ in 0..<25 { submit(quiet) }
        let expected = time
        for _ in 0..<15 { submit(signal) }
        for _ in 0..<7 { submit(quiet) }
        let completed = window.finish()
        let clean = try #require(completed)
        #expect(clean.startMS == expected)
        #expect(clean.endMS == expected + 300)
    }

    @Test func clippedAndSilentWindowsAreNeverAnalyzed() {
        var window = ConversationWindow()
        for i in 0..<20 {
            _ = window.append(signal, startMS: i * 20, possibleEcho: false)
        }
        #expect(window.finish() == nil)
        for i in 0..<25 {
            #expect(window.append(quiet, startMS: i * 20, possibleEcho: false) == nil)
        }
        #expect(window.finish() == nil)
    }
}
