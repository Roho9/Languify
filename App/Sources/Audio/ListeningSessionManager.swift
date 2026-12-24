import AVFoundation
import Foundation
import LanguifyKit
import Observation
import UIKit

/// Owns a Live Rewind listening session: permission, capture, the rolling
/// buffer, interruptions, the Live Activity and cleanup.
///
/// Recording starts in the foreground. Background and Lock Screen continuity
/// depend on iOS. Interruptions retain the window until the session ends.
@Observable
final class ListeningSessionManager {
    private(set) var state: ListeningSessionState = .idle
    private(set) var startedAt: Date?
    /// Recent input levels (0...1) for the waveform. Only real levels are
    /// shown; when not capturing the waveform is flat.
    private(set) var levels: [Float] = Array(repeating: 0, count: 48)
    private(set) var lastError: String?

    private var machine = ListeningStateMachine()
    private(set) var buffer: RollingAudioBuffer
    @ObservationIgnored private lazy var capture = makeCapture()
    private var pendingStart: UUID?
    private let isInBackground: () -> Bool
    private let permissionRequest: () async -> Bool
    private let modelReady: (HeritageLanguage) async -> Bool
    private let audioSession: AudioSessionController
    private let liveActivity = ListeningActivityController()
    private let preferences: PreferencesStore

    /// Synchronous so stop never waits for network or transcription work.
    /// Only the explicit “Stop and suggest words” button offers the final window for opt-in analysis.
    var onSessionWillEnd: ((RollingAudioBuffer?) -> Void)?

    private func makeCapture() -> AudioCaptureEngine {
        AudioCaptureEngine { [weak self] in
            Task { @MainActor in self?.handleEngineConfigurationChange() }
        }
    }

    init(
        audioSession: AudioSessionController, preferences: PreferencesStore,
        modelReady: @escaping (HeritageLanguage) async -> Bool,
        isInBackground: @escaping () -> Bool = { UIApplication.shared.applicationState == .background },
        permissionRequest: @escaping () async -> Bool = { await AVAudioApplication.requestRecordPermission() }
    ) {
        self.modelReady = modelReady
        self.isInBackground = isInBackground
        self.permissionRequest = permissionRequest
        self.audioSession = audioSession
        self.preferences = preferences
        self.buffer = RollingAudioBuffer(capacitySeconds: preferences.preferences.rewindDuration.seconds)
        audioSession.onCaptureEvent = { [weak self] event in self?.handle(event) }
        liveActivity.endAllStale()
    }

    var rewindSeconds: Double { buffer.capacitySeconds }
    var bufferedSeconds: Double { buffer.bufferedDuration }

    // MARK: - Public controls

    /// Called only from the in-app participant consent alert.
    func startAfterParticipantConsent() async {
        guard !audioSession.conversationActive else {
            lastError = "Leave Conversations before starting Live Rewind."
            return
        }
        guard audioSession.practiceRecorder == nil else {
            lastError = "Finish your speaking practice before starting Live Rewind."
            return
        }
        guard transition(.startRequested) else { return }
        lastError = nil
        let id = UUID()
        pendingStart = id
        // Never capture conversations that this device cannot transcribe.
        let ready = await modelReady(preferences.language)
        guard pendingStart == id else { return }
        guard ready, !Task.isCancelled, !isInBackground() else {
            discardSession()
            lastError = ready ? ListeningFailure.cannotStartInBackground.userMessage :
                "The on-device speech model isn’t ready. Check Live Rewind for availability or try a family conversation in Learn."
            return
        }
        let granted = await permissionRequest()
        // Stop or another start can run while the system permission prompt
        // is visible. Never allow an old reply to authorise a new session.
        guard pendingStart == id else { return }
        pendingStart = nil
        guard !Task.isCancelled, !isInBackground() else {
            discardSession()
            lastError = ListeningFailure.cannotStartInBackground.userMessage
            return
        }
        guard granted else {
            transition(.permissionDenied)
            lastError = ListeningFailure.microphonePermissionDenied.userMessage
            return
        }
        guard transition(.permissionGranted) else { return }
        beginCapture(isResume: false)
    }

    func stop(suggestWords: Bool = false) async {
        finish(offerSuggestions: suggestWords)
    }

    /// Revocation, deletion, language changes and resets never upload anything.
    func discardSession() {
        finish(offerSuggestions: false)
    }

    private func finish(offerSuggestions: Bool) {
        pendingStart = nil
        guard state.isSessionActive || state == .requestingPermission else {
            if case .failed = state { transition(.stopRequested) }
            return
        }
        let hadSession = startedAt != nil
        guard transition(.stopRequested) else { return }
        if hadSession { capture.stop() }
        onSessionWillEnd?(offerSuggestions && hadSession ? buffer : nil)
        buffer.clear()
        liveActivity.end()
        audioSession.forgetHeadphones()
        if hadSession { audioSession.deactivate() }
        startedAt = nil
        levels = Array(repeating: 0, count: levels.count)
        transition(.stopped)
        Log.audio.info("Session stopped and buffer cleared")
    }

    func pause() {
        guard transition(.pauseRequested) else { return }
        capture.stop()
        levels = Array(repeating: 0, count: levels.count)
        liveActivity.update(status: .paused)
    }

    func resume() {
        guard transition(.resumeRequested) else { return }
        beginCapture(isResume: true)
    }

    /// Marks a question in progress (drives UI and the Live Activity).
    func beginProcessing() {
        transition(.processingBegan)
        liveActivity.update(status: activityStatus)
    }

    func endProcessing() {
        guard transition(.processingEnded) else { return }
        liveActivity.update(status: activityStatus)
    }

    /// Prevents Languify's own speech from entering the buffer.
    func setCaptureSuppressed(_ suppressed: Bool) {
        capture.isSuppressed = suppressed
    }

    /// Applies a new rewind duration. Keeps the most recent audio that fits.
    func applyRewindDuration(_ duration: RewindDuration) {
        guard duration.seconds != buffer.capacitySeconds else { return }
        if state.isCapturing { capture.stop() }
        let resized = RollingAudioBuffer(capacitySeconds: duration.seconds)
        let keep = buffer.snapshot(lastSeconds: duration.seconds)
        if !keep.isEmpty { resized.append(keep.samples, at: buffer.lastAppendTime ?? ProcessInfo.processInfo.systemUptime) }
        buffer.clear()
        buffer = resized
        if state.isCapturing {
            beginCapture(isResume: true)
        }
        liveActivity.update(status: activityStatus, rewindSeconds: duration.rawValue)
    }

    // MARK: - Internals

    private func beginCapture(isResume: Bool) {
        do {
            try audioSession.configureForListening()
            try capture.start(into: buffer) { [weak self] level in
                Task { @MainActor in self?.pushLevel(level) }
            }
            if !isResume || startedAt == nil {
                startedAt = Date()
                liveActivity.start(
                    languageName: preferences.language.displayName,
                    rewindSeconds: Int(buffer.capacitySeconds),
                    startedAt: startedAt ?? Date()
                )
            } else {
                liveActivity.update(status: .listening)
            }
            if state == .starting { transition(.captureStarted) }
            Log.audio.info("Capture started (resume: \(isResume, privacy: .public))")
        } catch {
            let failure: ListeningFailure
            if isInBackground(), !isResume {
                failure = .cannotStartInBackground
            } else {
                failure = .audioEngineFailed(error.localizedDescription)
            }
            lastError = failure.userMessage
            capture.stop()
            transition(.captureFailed(failure))
            startedAt = nil
            levels = Array(repeating: 0, count: levels.count)
            onSessionWillEnd?(nil)
            audioSession.forgetHeadphones()
            audioSession.deactivate()
            liveActivity.end()
            buffer.clear()
            Log.audio.error("Capture failed")
        }
    }

    func handle(_ event: AudioSessionEvent) {
        switch event {
        case .interruptionBegan:
            guard state.isCapturing || state == .starting else { return }
            capture.stop()
            transition(.interruptionBegan(.systemAudio))
            levels = Array(repeating: 0, count: levels.count)
            liveActivity.update(status: .interrupted)
            Log.audio.info("Interrupted; buffer kept (\(self.buffer.bufferedDuration, privacy: .public)s)")
        case .interruptionEnded(let shouldResume):
            guard case .interrupted = state else { return }
            if shouldResume {
                transition(.interruptionEnded)
                beginCapture(isResume: true)
            } else {
                pause()
            }
        case .mediaServicesReset:
            // Apple requires a new user action following a media-server reset.
            let wasActive = state.isSessionActive || pendingStart != nil
            discardSession()
            capture = makeCapture()
            if wasActive { lastError = "Audio services restarted. Start a new session to listen again." }
        }
    }

    private func handleEngineConfigurationChange() {
        guard state.isCapturing, !capture.isRunning else { return }
        Log.audio.info("Engine configuration changed; restarting capture")
        beginCapture(isResume: true)
    }

    private func pushLevel(_ level: Float) {
        guard state.isCapturing else { return }
        // Map RMS to a perceptual 0...1 range (about -60 dB to 0 dB).
        let db = 20 * log10(max(level, 1e-6))
        let normalized = max(0, min(1, (db + 60) / 60))
        levels.removeFirst()
        levels.append(normalized)
    }

    private var activityStatus: ListeningActivityAttributes.Status {
        switch state {
        case .paused: .paused
        case .interrupted: .interrupted
        case .processing: .processing
        default: .listening
        }
    }

    @discardableResult
    private func transition(_ event: ListeningEvent) -> Bool {
        guard let next = machine.handle(event) else {
            Log.audio.debug("Ignored event in state")
            return false
        }
        state = next
        return true
    }
}

/// Lets intents compiled into the shared Live Activity file reach the app's
/// session without the widget extension linking app code.
enum ListeningIntentBridge {
    static weak var manager: ListeningSessionManager?

    static func stop() async -> Bool {
        guard let manager, manager.state.isSessionActive || manager.state == .requestingPermission else { return false }
        await manager.stop()
        return true
    }
}
