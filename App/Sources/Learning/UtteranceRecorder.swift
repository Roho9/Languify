import AVFoundation
import Foundation
import LanguifyKit
import Observation
import UIKit

/// An explicit, foreground speaking attempt. Practice never auto-resumes
/// Live Rewind or competes with it for microphone access.
@Observable
final class UtteranceRecorder {
    enum State: Equatable { case idle, recording, transcribing }

    private(set) var state: State = .idle
    private(set) var levels: [Float] = Array(repeating: 0, count: 32)
    private(set) var errorMessage: String?

    private let services: AppServices
    private var capture: AudioCaptureEngine?
    private let buffer = RollingAudioBuffer(capacitySeconds: 20)
    private var attempt: UUID?
    private var timeout: Task<Void, Never>?
    private var transcription: Task<[TranscriptSegment], Error>?

    init(services: AppServices) {
        self.services = services
    }

    func start() async {
        guard state == .idle, attempt == nil else { return }
        guard !services.audioSession.conversationActive else {
            errorMessage = "Leave Conversations before recording a practice reply."
            return
        }
        guard !services.listening.state.isSessionActive, services.listening.state != .requestingPermission,
              services.audioSession.practiceRecorder == nil else {
            errorMessage = "Stop Live Rewind or other speaking practice before recording."
            return
        }
        let id = UUID()
        attempt = id
        services.audioSession.practiceRecorder = self
        errorMessage = nil
        let models = services.speechModels
        await models.refresh(for: services.preferences.language)
        guard attempt == id else { return }
        guard models.isReady(for: services.preferences.language), !Task.isCancelled,
              UIApplication.shared.applicationState != .background else {
            errorMessage = "Check on-device speech availability in Profile before recording."
            cancel()
            return
        }
        let granted = await AVAudioApplication.requestRecordPermission()
        guard attempt == id else { return }
        guard granted, !Task.isCancelled, UIApplication.shared.applicationState != .background else {
            if !granted { errorMessage = ListeningFailure.microphonePermissionDenied.userMessage }
            cancel()
            return
        }
        services.delivery.stop()
        do {
            try services.audioSession.configureForPractice()
            let engine = AudioCaptureEngine()
            capture = engine
            try engine.start(into: buffer) { [weak self] level in
                Task { @MainActor in
                    if self?.attempt == id { self?.push(level) }
                }
            }
            state = .recording
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                guard self?.attempt == id, self?.state == .recording else { return }
                self?.cancel()
                self?.errorMessage = "Practice stopped after 20 seconds. Try a shorter phrase and tap Stop recording."
            }
        } catch {
            errorMessage = "The microphone couldn't start."
            cancel()
        }
    }

    func stopAndTranscribe() async -> TranscriptSegment? {
        guard state == .recording, let id = attempt else { return nil }
        stopMicrophone()
        state = .transcribing
        defer { if attempt == id { cancel() } }
        let snapshot = buffer.snapshot(lastSeconds: buffer.capacitySeconds)
        buffer.clear()
        guard snapshot.duration > 0.3, snapshot.rms >= LiveRewindService.silenceThreshold else {
            errorMessage = "I didn't hear anything. Try again a little closer to the phone."
            return nil
        }
        let locale = services.preferences.language.configuration.speechLocaleIdentifier
        let task = Task { try await services.transcriber.transcribe(snapshot, localeIdentifier: locale) }
        transcription = task
        do {
            let segments = try await task.value
            guard attempt == id, !Task.isCancelled else { return nil }
            let text = segments.map(\.text).joined(separator: " ")
            guard !text.isEmpty else {
                errorMessage = "I couldn't hear the words clearly. Try again."
                return nil
            }
            let confidences = segments.compactMap(\.confidence)
            return TranscriptSegment(
                text: text, start: 0, end: snapshot.duration,
                confidence: confidences.isEmpty ? nil : confidences.reduce(0, +) / Double(confidences.count),
                alternatives: segments.first?.alternatives ?? []
            )
        } catch {
            if attempt == id { errorMessage = (error as? LocalizedError)?.errorDescription ?? "Speech recognition failed." }
            return nil
        }
    }

    func cancel() {
        guard attempt != nil else { return }
        attempt = nil
        transcription?.cancel()
        transcription = nil
        stopMicrophone()
        buffer.clear()
        state = .idle
        services.audioSession.practiceRecorder = nil
    }

    private func stopMicrophone() {
        timeout?.cancel()
        timeout = nil
        capture?.stop()
        capture = nil
        levels = Array(repeating: 0, count: levels.count)
        if services.audioSession.practiceRecorder === self { services.audioSession.deactivate() }
    }

    private func push(_ level: Float) {
        guard state == .recording else { return }
        let db = 20 * log10(max(level, 1e-6))
        levels.removeFirst()
        levels.append(max(0, min(1, (db + 60) / 60)))
    }
}
