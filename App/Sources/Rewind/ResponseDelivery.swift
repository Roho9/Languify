@preconcurrency import AVFoundation
import Foundation
import LanguifyKit
import Observation

/// Automatic speech checks the active output and response preference.
/// Explicit pronunciation plays on the current route. On route loss we
/// request an immediate stop. Physical-device testing must verify timing.
@Observable
@MainActor
final class ResponseDelivery: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isSpeaking = false
    var missingVoice: HeritageLanguage?
    private var currentUtterance: ObjectIdentifier?
    private var suppressionTail: Task<Void, Never>?
    private let synthesizer = AVSpeechSynthesizer()
    private let audioSession: AudioSessionController
    private let preferences: PreferencesStore
    /// Mutes capture while speaking so the rewind buffer never records Languify itself.
    var setCaptureSuppressed: ((Bool) -> Void)?

    init(audioSession: AudioSessionController, preferences: PreferencesStore) {
        self.audioSession = audioSession
        self.preferences = preferences
        super.init()
        synthesizer.delegate = self
        audioSession.onUnsafeOutput = { [weak self] in self?.stop() }
    }

    /// Whether an answer would be spoken right now under the current settings.
    var wouldSpeakAnswers: Bool {
        SpeechDeliveryPolicy.shouldSpeak(mode: preferences.preferences.responseMode, headphonesConnected: audioSession.headphonesConnected)
    }

    /// Speaks an English explanation if the policy allows. Returns whether it spoke.
    @discardableResult
    func deliver(summary: String) -> Bool {
        speak(summary, languageCode: preferences.language.configuration.englishLocaleIdentifier, automatic: true)
    }

    func pronounceAutomatically(_ text: String, language: HeritageLanguage) {
        guard hasVoice(for: language) else { return }
        speak(text, languageCode: language.configuration.synthesisLanguageCode, automatic: true)
    }

    /// Plays a word or phrase in the heritage language. This is an explicit
    /// tap by the learner, so it plays through the current output.
    func pronounce(_ text: String, language: HeritageLanguage, slow: Bool = false) {
        guard hasVoice(for: language) else {
            missingVoice = language
            return
        }
        speak(text, languageCode: language.configuration.synthesisLanguageCode, rate: slow ? 0.32 : 0.45)
    }

    /// Voice availability varies by device and installed assets.
    func hasVoice(for language: HeritageLanguage) -> Bool {
        AVSpeechSynthesisVoice(language: language.configuration.synthesisLanguageCode) != nil
    }

    func stop() {
        guard let id = currentUtterance else { return }
        synthesizer.stopSpeaking(at: .immediate)
        finished(id)
    }

    @discardableResult
    private func speak(_ text: String, languageCode: String, rate: Float = 0.5, automatic: Bool = false) -> Bool {
        guard audioSession.practiceRecorder == nil else { return false }
        let englishFallback = languageCode.hasPrefix("en-") ? AVSpeechSynthesisVoice(language: "en-US") : nil
        guard let voice = AVSpeechSynthesisVoice(language: languageCode) ?? englishFallback else { return false }
        audioSession.refreshRoute()
        guard !automatic || wouldSpeakAnswers else { return false }
        stop()
        if !audioSessionIsActiveForRecording {
            do { try audioSession.configureForPlaybackOnly() } catch { return false }
        }
        audioSession.refreshRoute()
        guard !automatic || wouldSpeakAnswers else { return false }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = rate
        utterance.prefersAssistiveTechnologySettings = true
        suppressionTail?.cancel()
        setCaptureSuppressed?(true)
        isSpeaking = true
        currentUtterance = ObjectIdentifier(utterance)
        synthesizer.speak(utterance)
        return true
    }

    private var audioSessionIsActiveForRecording: Bool {
        AVAudioSession.sharedInstance().category == .playAndRecord
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    private func finished(_ id: ObjectIdentifier) {
        guard id == currentUtterance else { return }
        currentUtterance = nil
        isSpeaking = false
        // Small tail so room echo of the last word is not captured.
        suppressionTail = Task {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            if !self.isSpeaking { self.setCaptureSuppressed?(false) }
        }
    }
}
