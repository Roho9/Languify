#if DEBUG
@preconcurrency import AVFoundation
import Foundation
import LanguifyKit
import Synchronization

/// Owns one input tap for the life of a single engine. No mixer/output taps.
/// Conversion, packet pacing, networking and analysis run outside the callback.
nonisolated final class ConversationInput: Sendable {
    private struct Chunk: Sendable {
        let samples: [Float]
        let hostTime: UInt64
        let gate: UInt64
    }

    private let gate = Atomic<UInt64>(mach_absolute_time())
    var currentGate: UInt64 { gate.load(ordering: .acquiring) }

    /// A queued tap can contain speech from before a rapid mute/unmute.
    /// Both its original gate and its hardware timestamp must still qualify.
    func setMuted(_ muted: Bool) {
        gate.store(muted ? UInt64.max : mach_absolute_time(), ordering: .releasing)
    }

    func accepts(_ stamp: UInt64) -> Bool {
        stamp != UInt64.max && currentGate == stamp
    }

    func install(
        on input: AVAudioInputNode,
        send: @escaping @MainActor @Sendable ([Int16], Int, UInt64) -> Void,
        failed: @escaping @MainActor @Sendable () -> Void
    ) throws -> Task<Void, Never> {
        let format = input.outputFormat(forBus: 0)
        let rate = format.sampleRate
        guard (8_000...96_000).contains(rate), format.channelCount == 1,
              format.commonFormat == .pcmFormatFloat32 else { throw AudioCaptureError.noInputAvailable }
        let (chunks, writer) = AsyncStream<Chunk>.makeStream(bufferingPolicy: .bufferingNewest(2))
        // AVAudioNode supports 100–400 ms buffers. Timestamp continuity below
        // detects a missing callback, including any dropped by the bounded stream.
        input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(rate / 10), format: format) { [weak self] pcm, time in
            guard let self else { return }
            let stamp = currentGate
            guard time.isHostTimeValid, time.hostTime >= stamp,
                  pcm.frameLength > 0, pcm.frameLength <= 40_960,
                  let data = pcm.floatChannelData?[0] else { return }
            let samples = Array(UnsafeBufferPointer(start: data, count: Int(pcm.frameLength)))
            if accepts(stamp) {
                writer.yield(Chunk(samples: samples, hostTime: time.hostTime, gate: stamp))
            }
        }
        let origin = currentGate
        return Task.detached(priority: .userInitiated) {
            guard let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
                  let target = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
                  let converter = AVAudioConverter(from: mono, to: target) else {
                await failed()
                return
            }
            converter.primeMethod = .none
            var lastGate: UInt64?
            var expected: Double?
            var startMS = 0
            var remainder: [Int16] = []
            let size = ConversationWindow.frameSamples
            for await chunk in chunks {
                guard !Task.isCancelled else { return }
                guard self.accepts(chunk.gate), chunk.hostTime >= origin else { continue }
                let elapsed = AVAudioTime.seconds(forHostTime: chunk.hostTime - origin)
                if chunk.gate != lastGate || abs((expected ?? 0) - elapsed) > 0.002 {
                    converter.reset()
                    remainder.removeAll()
                    startMS = Int(elapsed * 1000)
                }
                expected = elapsed + Double(chunk.samples.count) / rate
                lastGate = chunk.gate
                guard let converted = Self.convert(chunk.samples, using: converter) else {
                    await failed()
                    return
                }
                remainder.append(contentsOf: converted)
                var offset = 0
                while offset + size <= remainder.count {
                    guard !Task.isCancelled else { return }
                    guard self.accepts(chunk.gate) else { break }
                    let now = AVAudioTime.seconds(forHostTime: mach_absolute_time() - origin)
                    if Int(now * 1000) - startMS <= 350 {
                        let frame = Array(remainder[offset..<(offset + size)])
                        await send(frame, startMS, chunk.gate)
                        // Avoid bursting all packets from the same tap simultaneously.
                        try? await Task.sleep(for: .milliseconds(17))
                    }
                    offset += size
                    startMS += 20
                }
                remainder.removeFirst(offset)
            }
        }
    }

    static func convert(_ samples: [Float], using converter: AVAudioConverter) -> [Int16]? {
        let count = AVAudioFrameCount(samples.count)
        // Preserve fractional carry between buffers without requesting an extra
        // block of audio that has not yet arrived.
        guard count > 0 else { return nil }
        let capacity = AVAudioFrameCount(ceil(Double(count) * 16_000 / converter.inputFormat.sampleRate))
        guard let source = AVAudioPCMBuffer(pcmFormat: converter.inputFormat, frameCapacity: count),
              let destination = source.floatChannelData?[0],
              let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
        source.frameLength = count
        samples.withUnsafeBufferPointer { destination.update(from: $0.baseAddress!, count: samples.count) }
        nonisolated(unsafe) var consumed = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return source
        }
        guard error == nil, let channel = output.floatChannelData?[0] else { return nil }
        return UnsafeBufferPointer(start: channel, count: Int(output.frameLength)).map {
            $0.isFinite ? Int16(min(32767, max(-32768, $0 * 32768))) : 0
        }
    }
}
#endif
