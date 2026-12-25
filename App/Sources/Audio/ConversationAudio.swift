#if DEBUG
@preconcurrency import AVFoundation
import Foundation
import LanguifyKit
import Observation
import UIKit

nonisolated struct ConversationCapture: Sendable {
    let text: String
    let alternatives: [String]
    let confidence: Double?
    let startMS: Int
    let endMS: Int
    let reliable: Bool

    init?(_ segments: [TranscriptSegment], window: ConversationWindow.Turn) {
        guard !segments.isEmpty, segments.count <= 12 else { return nil }
        text = segments.map(\.text).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf16.count <= 500 else { return nil }
        // Preserve the whole utterance around a changed word. Every candidate
        // must subsequently match the same meaning in ConversationCoach.
        var variants: [String] = []
        for (index, segment) in segments.enumerated() {
            for alternative in segment.alternatives {
                guard variants.count < 8, alternative.utf16.count <= 500 else { return nil }
                var words = segments.map(\.text)
                words[index] = alternative
                variants.append(words.joined(separator: " "))
            }
        }
        alternatives = variants
        let values = segments.compactMap(\.confidence)
        confidence = values.count == segments.count && values.allSatisfy { (0...1).contains($0) } ? values.min() : nil
        startMS = window.startMS
        endMS = window.endMS
        reliable = (confidence ?? 0) >= 0.9
    }
}

/// One foreground, server-authorized call. The coordinator supplies a fresh
/// analysis decision for each connection and owns account/room authorization.
@MainActor @Observable
final class ConversationAudio {
    nonisolated enum Failure: Error, LocalizedError {
        case busy, denied, unavailable

        var errorDescription: String? {
            switch self {
            case .busy: "End Live Rewind or speaking practice first."
            case .denied: "Allow microphone access in Settings, then join again."
            case .unavailable: "Call audio could not start. Check your audio route and try again."
            }
        }
    }

    private weak var services: AppServices?
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    @ObservationIgnored private var playing = 0
    private var source: ConversationInput?
    private var worker: Task<Void, Never>?
    private var observer: NSObjectProtocol?
    private var route: [String]?
    private var interrupted: (@MainActor () -> Void)?
    private var generation: UUID?
    private var language: HeritageLanguage?
    private var revision: UUID?
    private var receiveTurn: (@MainActor (ConversationCapture) -> Void)?
    @ObservationIgnored private var remoteUntil = ContinuousClock.now
    @ObservationIgnored private var window = ConversationWindow()
    private var pending: [UUID: Task<Void, Never>] = [:]
    private(set) var analysisNotice: String?

    init(services: AppServices) { self.services = services }

    isolated deinit { stop() }

    private static func currentRoute() -> [String]? {
        let route = AVAudioSession.sharedInstance().currentRoute
        guard route.outputs.count == 1, let output = route.outputs.first,
              route.inputs.count == 1, let input = route.inputs.first,
              [.headphones, .bluetoothHFP, .builtInReceiver, .builtInSpeaker].contains(output.portType)
        else { return nil }
        return [input.uid, output.uid]
    }

    /// No independent permission prompt or background restart. Only call this
    /// after the two explicit ready signals and an existing iOS mic grant.
    func start(language: HeritageLanguage, analyze: Bool,
               send: @escaping @MainActor (Data) -> Void,
               turn: @escaping @MainActor (ConversationCapture) -> Void,
               interrupted: @escaping @MainActor () -> Void) async throws {
        guard ProcessInfo.processInfo.arguments.contains("-conversations"), !AppConfiguration.isRunningTests,
              !Task.isCancelled, generation == nil, let services, !services.isDeleting,
              services.preferences.language == language, UIApplication.shared.applicationState == .active else {
            throw Failure.unavailable
        }
        guard !services.listening.state.isSessionActive, services.listening.state != .requestingPermission,
              !services.audioSession.conversationActive, services.audioSession.practiceRecorder == nil else {
            throw Failure.busy
        }
        guard AVAudioApplication.shared.recordPermission == .granted else { throw Failure.denied }
        let id = UUID()
        generation = id
        revision = services.preferences.privacyRevision
        self.language = language
        self.interrupted = interrupted
        analysisNotice = nil
        services.delivery.stop()
        do {
            try services.audioSession.configureForConversation(self)
            let engine = AVAudioEngine()
            self.engine = engine
            let input = engine.inputNode
            try input.setVoiceProcessingEnabled(true)
            guard input.isVoiceProcessingEnabled, !input.isVoiceProcessingBypassed,
                  let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)
            else { throw Failure.unavailable }
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            self.player = player
            let source = ConversationInput()
            worker = try source.install(on: input) { [weak self] packet, time, gate in
                guard let self, generation == id, self.source?.accepts(gate) == true else { return }
                guard valid, self.route == Self.currentRoute() else { interrupt(); return }
                send(packet.withUnsafeBytes { Data($0) })
                guard generation == id, self.source?.accepts(gate) == true, receiveTurn != nil else { return }
                let echo = ContinuousClock.now < remoteUntil
                if let phrase = window.append(packet, startMS: time, possibleEcho: echo) { recognize(phrase) }
            } failed: { [weak self] in
                if self?.generation == id { self?.interrupt() }
            }
            self.source = source
            engine.prepare()
            try engine.start()
            guard valid, engine.isRunning, let route = Self.currentRoute() else { throw Failure.unavailable }
            self.route = route
            services.audioSession.refreshRoute()
            if analyze {
                let output = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType
                if output != .headphones && output != .bluetoothHFP {
                    analysisNotice = "Voice only. Wear wired headphones or a Bluetooth headset for coaching next time."
                } else if !services.speechModels.isReady(for: language) {
                    analysisNotice = "Voice only. Check Speech models in Profile for on-device coaching."
                } else {
                    receiveTurn = turn
                }
            }
            player.play()
            observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if self?.generation == id { self?.interrupt() }
                }
            }
        } catch {
            stop()
            throw Failure.unavailable
        }
    }

    private var valid: Bool {
        guard let services, !services.isDeleting, !Task.isCancelled,
              services.preferences.language == language, services.preferences.privacyRevision == revision,
              UIApplication.shared.applicationState == .active else { return false }
        return true
    }

    func markGap() {
        if receiveTurn != nil { window.gap() }
    }

    func setMuted(_ value: Bool) {
        guard let engine, let source else { return }
        source.setMuted(true)
        engine.inputNode.isVoiceProcessingInputMuted = value
        window.gap()
        if !value { source.setMuted(false) }
    }

    /// The partner path terminates at the player. A signal bit guards against
    /// acoustic leakage into the local headset microphone. No remote ASR.
    func play(_ frame: Data) {
        guard frame.count == ConversationWindow.frameSamples * 2, let player, let id = generation else { return }
        guard valid, route == Self.currentRoute() else { interrupt(); return }
        guard playing < 8 else { markGap(); return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: player.outputFormat(forBus: 0), frameCapacity: 320),
              let channel = buffer.floatChannelData?[0] else { return }
        let samples = frame.withUnsafeBytes { bytes in
            (0..<320).map { bytes.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self) }
        }
        if receiveTurn != nil && ConversationWindow.hasSignal(samples) {
            remoteUntil = ContinuousClock.now.advanced(by: .milliseconds(500))
        }
        buffer.frameLength = 320
        for i in samples.indices { channel[i] = Float(samples[i]) / 32_768 }
        playing += 1
        player.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == id, self.player != nil else { return }
                self.playing -= 1
            }
        }
    }

    private func recognize(_ phrase: ConversationWindow.Turn) {
        guard let services, let language, let id = generation, receiveTurn != nil, valid, pending.count < 2 else { return }
        let key = UUID()
        let locale = language.configuration.speechLocaleIdentifier
        let transcriber = services.transcriber
        pending[key] = Task { [weak self] in
            guard !Task.isCancelled, self?.generation == id else { return }
            let work = Task.detached(priority: .utility) {
                try Task.checkCancellation()
                return try await transcriber.transcribe(phrase.audio, localeIdentifier: locale)
            }
            let expiry = Task {
                try await Task.sleep(for: .seconds(6))
                work.cancel()
            }
            defer {
                expiry.cancel()
                self?.pending[key] = nil
            }
            let result = await withTaskCancellationHandler {
                await work.result
            } onCancel: { work.cancel() }
            guard !Task.isCancelled, !work.isCancelled, let self, generation == id, valid else { return }
            switch result {
            case .success(let segments):
                if let capture = ConversationCapture(segments, window: phrase) { receiveTurn?(capture) }
            case .failure:
                analysisNotice = "Couldn’t recognize a reply on this device. You can still talk."
            }
        }
    }

    func checkRoute(lost: Bool) {
        guard let route else { return }
        if lost || route != Self.currentRoute() { interrupt() }
    }

    func interrupt() {
        let onInterrupted = interrupted
        stop()
        onInterrupted?()
    }

    /// Silence both paths synchronously. Retain only already authorized local
    /// analysis until the deadline. A discard or withdrawal always takes precedence.
    func silence() { endMedia() }

    func finish() async {
        guard let id = generation else { return }
        endMedia()
        if let phrase = window.finish() { recognize(phrase) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while generation == id, !pending.isEmpty, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(25))
        }
        if generation == id { stop() }
    }

    func stop() {
        generation = nil
        receiveTurn = nil
        interrupted = nil
        window = ConversationWindow()
        for task in pending.values { task.cancel() }
        pending.removeAll()
        endMedia()
    }

    private func endMedia() {
        source?.setMuted(true)
        worker?.cancel()
        worker = nil
        route = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        if source != nil { engine?.inputNode.removeTap(onBus: 0) }
        source = nil
        player?.stop()
        player = nil
        playing = 0
        engine?.stop()
        engine = nil
        if let session = services?.audioSession, session.conversation === self {
            session.conversation = nil
            session.forgetHeadphones()
            session.deactivate()
        }
    }
}
#endif
