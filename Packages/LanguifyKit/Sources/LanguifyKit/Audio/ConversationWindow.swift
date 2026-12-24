import Foundation

/// Pilot audio framing and turn extraction. No Rewind buffer or partner samples
/// enter this type. Times describe captured speech windows, never fluency.
public struct ConversationWindow: Sendable {
    public struct Turn: Sendable {
        public let audio: AudioSnapshot
        public let startMS: Int
        public let endMS: Int
    }

    public static let frameSamples = 320 // mono 16 kHz, 20 ms
    private static let silenceFrames = 25
    private static let preRollFrames = 6
    private static let maxFrames = 600
    private var samples: [Float] = []
    private var voicedFrames = 0
    private var silence = 0
    private var start = 0
    private var lastEnd = 0
    private var discarding = false

    public init() {}

    /// A gap could remove a negation. Require a fresh boundary before collecting more speech.
    public mutating func gap() {
        self = Self()
        discarding = true
    }

    /// Instrumental threshold for short practice phrases. A hardware study must
    /// measure quiet-speaker exclusions, false triggers and residual echo.
    public static func hasSignal(_ frame: [Int16]) -> Bool {
        guard frame.count == frameSamples else { return false }
        var power: Int64 = 0
        for sample in frame { power += Int64(sample) * Int64(sample) }
        return power > Int64(frameSamples * 130 * 130)
    }

    public mutating func append(_ frame: [Int16], startMS: Int, possibleEcho: Bool) -> Turn? {
        guard frame.count == Self.frameSamples, startMS >= 0 else {
            gap()
            return nil
        }
        if lastEnd > 0, abs(startMS - lastEnd) > 2 { gap() }
        let active = Self.hasSignal(frame)
        if active && possibleEcho { gap() }
        lastEnd = startMS + 20
        if discarding {
            silence = active ? 0 : silence + 1
            if silence >= Self.silenceFrames { self = Self() }
            return nil
        }
        guard samples.count < Self.frameSamples * Self.maxFrames else {
            gap()
            return nil
        }

        if active {
            if voicedFrames == 0 { start = startMS }
            voicedFrames += 1
            silence = 0
        } else if voicedFrames > 0 {
            silence += 1
        } else if samples.count == Self.preRollFrames * Self.frameSamples {
            samples.removeFirst(Self.frameSamples)
        }
        samples.append(contentsOf: frame.lazy.map { Float($0) / 32_768 })
        return silence >= Self.silenceFrames ? finish() : nil
    }

    /// Reject a phrase cut short by the end button. Leave/discard never flushes.
    public mutating func finish() -> Turn? {
        defer { self = Self() }
        guard !discarding, voicedFrames >= 10, silence >= 6 else { return nil }
        return Turn(audio: AudioSnapshot(samples: samples, sampleRate: 16_000),
                    startMS: start, endMS: lastEnd - silence * 20)
    }
}
