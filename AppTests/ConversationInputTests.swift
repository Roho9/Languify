#if DEBUG
import AVFoundation
import LanguifyKit
import Testing
@testable import Languify

struct ConversationInputTests {
    @Test func silenceInvalidatesAlreadyConvertedAndDelayedPackets() {
        let source = ConversationInput()
        let first = source.currentGate
        #expect(source.accepts(first))
        source.setMuted(true)
        #expect(!source.accepts(first))
        let muted = source.currentGate
        #expect(!source.accepts(muted))
        source.setMuted(false)
        #expect(!source.accepts(first))
        #expect(!source.accepts(muted))
        #expect(source.accepts(source.currentGate))
    }

    @Test(arguments: [16_000, 24_000, 44_100, 48_000], [true, false])
    func persistentConverterKeepsTime(_ rate: Int, aligned: Bool) throws {
        let source = try #require(AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: 1))
        let target = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let converter = try #require(AVAudioConverter(from: source, to: target))
        converter.primeMethod = .none
        let samples = [Float](repeating: 0, count: aligned ? rate / 10 : 4096)
        var total = 0
        for iteration in 1...10 {
            let output = try #require(ConversationInput.convert(samples, using: converter))
            #expect(output.allSatisfy { $0 == 0 })
            total += output.count
            let expected = samples.count * iteration * 16_000 / rate
            #expect(abs(total - expected) <= 1)
        }
    }
}
#endif
