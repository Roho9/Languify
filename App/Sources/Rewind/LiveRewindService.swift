import Foundation
import LanguifyKit
import Observation

/// A question about recent speech.
struct RewindQuery: Equatable {
    var question: String
    var kind: RewindQuestionKind
    var soundsLike: String?
    var userContext: String?
    var detail: DetailLevel = .concise
    var clarification: ClarificationAnswer?
    /// Reuse a transcript from an earlier attempt (clarification follow-ups,
    /// retries) instead of re-reading the buffer, which has moved on.
    var transcript: RewindTranscript?
    /// Uptime when the user asked. Audio after this is excluded.
    var askedAt: TimeInterval = ProcessInfo.processInfo.systemUptime
    /// Siri speaks its own dialog, so Languify should not also speak.
    var speakAnswer: Bool = true
    /// Cached transcripts belong to one session.
    var sessionID: UUID?
}

struct RewindLatency: Equatable {
    var transcription: Duration
    var explanation: Duration
    var total: Duration
}

struct RewindAnswer: Identifiable, Equatable {
    let id = UUID()
    let askedAt: Date
    let query: RewindQuery
    let explanation: RewindExplanation
    let transcript: RewindTranscript
    let savedEntryIDs: [UUID]
    let warnings: [String]
    let latency: RewindLatency
    var spokenReply: String? = nil
    var isLocal: Bool = false
}

enum RewindOutcome: Equatable {
    case answered(RewindAnswer)
    case needsClarification(ClarificationPrompt, RewindQuery)
    /// The window held no recognisable speech. No cloud call was made.
    case noSpeech
    case notListening
    case speechModelMissing
    /// The learner hasn't allowed sending transcripts to the AI service.
    case needsCloudConsent(RewindTranscript)
    case quotaExceeded(resetsAt: Date?)
    case failed(message: String, transcript: RewindTranscript?, retryable: Bool)

    /// Siri may speak this only in the explicit Spoken mode.
    var spokenText: String {
        switch self {
        case .answered(let a): a.explanation.spokenSummary
        case .needsClarification(let prompt, _): prompt.question
        case .noSpeech: "I didn't catch any speech in the last few seconds."
        case .notListening: "Open Live Rewind and start listening first."
        case .speechModelMissing: "The speech model for this language isn't downloaded yet. Open Languify to finish setup."
        case .needsCloudConsent: "I transcribed it on your phone. Open Languify to allow explanations."
        case .quotaExceeded: "You've used today's free questions. Open Languify for more."
        case .failed(let message, _, _): message
        }
    }
}

/// What the rewind pipeline needs from a listening session. Lets tests supply
/// audio without a microphone.
protocol RewindAudioSource: AnyObject {
    var isSessionActive: Bool { get }
    func snapshot(lastSeconds: Double, endingAt: TimeInterval) -> AudioSnapshot
    func beginProcessing()
    func endProcessing()
}

extension ListeningSessionManager: RewindAudioSource {
    var isSessionActive: Bool { state.isSessionActive }

    func snapshot(lastSeconds: Double, endingAt: TimeInterval) -> AudioSnapshot {
        buffer.snapshot(lastSeconds: lastSeconds, endingAt: endingAt)
    }
}

/// Runs the Live Rewind pipeline:
/// buffer snapshot -> on-device transcription (heritage language + English, in
/// parallel) -> authored match or AI explanation over text -> validation -> delivery ->
/// vocabulary journal.
///
/// Audio never leaves the device. An authorised request contains the text
/// window, question and optional context, self-assessment and recent words.
/// Stop invalidates cached text and cancels recognition and network tasks.
@Observable
final class LiveRewindService {
    /// A shared outcome lets the user open Rewind after a private Siri request.
    private(set) var latestOutcome: RewindOutcome?
    private(set) var latestQuery: RewindQuery?
    private(set) var sessionID = UUID()
    // A short local response may finish before an earlier model request.
    // Only the newest question owns the live card and automatic speech.
    private var latestRequestID: UUID?
    private var requests: [UUID: Task<RewindOutcome, Never>] = [:]
    var isWorking: Bool { !requests.isEmpty }
    private(set) var stage: String?
    /// Answers from this session, newest first. Memory only; cleared when the session ends.
    private(set) var recentAnswers: [RewindAnswer] = []

    private let session: RewindAudioSource
    private let transcriber: SpeechTranscribing
    private let api: LanguifyAPIClient
    private let preferences: PreferencesStore
    private let delivery: ResponseDelivery
    private let subscriptions: SubscriptionStore
    private let repository: () -> VocabularyRepository
    private let clock = ContinuousClock()

    /// Speech quieter than this RMS over the whole window is treated as silence.
    static let silenceThreshold: Float = 0.002

    init(
        session: RewindAudioSource,
        transcriber: SpeechTranscribing,
        api: LanguifyAPIClient,
        preferences: PreferencesStore,
        delivery: ResponseDelivery,
        subscriptions: SubscriptionStore,
        repository: @escaping () -> VocabularyRepository
    ) {
        self.session = session
        self.transcriber = transcriber
        self.api = api
        self.preferences = preferences
        self.delivery = delivery
        self.subscriptions = subscriptions
        self.repository = repository
    }

    func clearSessionHistory() {
        sessionID = UUID()
        for request in requests.values { request.cancel() }
        if isWorking { session.endProcessing() }
        requests.removeAll()
        latestRequestID = nil
        latestOutcome = nil
        latestQuery = nil
        stage = nil
        recentAnswers.removeAll()
        PendingClarification.clear()
        delivery.stop()
    }

    func ask(_ input: RewindQuery) async -> RewindOutcome {
        guard session.isSessionActive, !Task.isCancelled else { return .notListening }
        if let id = input.sessionID, id != sessionID { return .notListening }
        if input.transcript != nil {
            guard input.sessionID == sessionID, input.transcript?.languageCode == preferences.language.rawValue else {
                return .notListening
            }
        }
        var query = input
        query.sessionID = sessionID
        if !isWorking { session.beginProcessing() }
        let id = UUID()
        latestRequestID = id
        let request = Task { [query] in await self.run(query) }
        requests[id] = request
        let outcome = await withTaskCancellationHandler {
            await request.value
        } onCancel: {
            request.cancel()
        }
        guard requests.removeValue(forKey: id) != nil else { return .notListening }
        if !isWorking {
            session.endProcessing()
            stage = nil
        }
        guard isCurrent(query) else { return .notListening }
        guard latestRequestID == id else { return outcome }
        latestQuery = query
        latestOutcome = outcome
        if query.speakAnswer, case .answered(let answer) = outcome {
            delivery.deliver(summary: answer.explanation.spokenSummary, reply: answer.spokenReply)
        } else if query.speakAnswer, case .needsClarification(let prompt, _) = outcome {
            delivery.deliver(summary: prompt.question)
        }
        return outcome
    }

    private func isCurrent(_ query: RewindQuery) -> Bool {
        !Task.isCancelled && session.isSessionActive && sessionID == query.sessionID
    }

    private func run(_ query: RewindQuery) async -> RewindOutcome {
        guard isCurrent(query) else { return .notListening }
        let started = clock.now
        let language = preferences.language
        let prefs = preferences.preferences

        // 1. Transcript: reuse, or read the buffer.
        var transcript: RewindTranscript
        var transcriptionTime: Duration = .zero
        if let existing = query.transcript {
            transcript = existing
        } else {
            guard session.isSessionActive else { return .notListening }
            stage = "Listening back"
            let snapshot = session.snapshot(lastSeconds: prefs.rewindDuration.seconds, endingAt: query.askedAt)
            guard snapshot.duration >= 0.5, snapshot.rms >= Self.silenceThreshold else { return .noSpeech }

            stage = "Transcribing on device"
            let t0 = clock.now
            do {
                transcript = try await transcribe(snapshot, language: language)
            } catch TranscriptionError.modelNotInstalled {
                return .speechModelMissing
            } catch {
                Log.rewind.error("Transcription failed")
                return .failed(message: (error as? LocalizedError)?.errorDescription ?? "Speech recognition failed.", transcript: nil, retryable: true)
            }
            transcriptionTime = clock.now - t0
            guard !transcript.isEmpty else { return .noSpeech }
        }

        // 2. Preserve the transcript-only experience until sharing is enabled.
        guard isCurrent(query), preferences.language == language else { return .notListening }
        guard prefs.cloudProcessingConsent, preferences.preferences.cloudProcessingConsent else {
            return .needsCloudConsent(transcript)
        }
        // 3. A precise authored match needs no service or quota. Keep
        // validation, speech and journal handling identical for both paths.
        stage = "Explaining"
        let t1 = clock.now
        let repo = repository()
        var request = RewindExplainRequest(
            language: language,
            question: query.question,
            kind: query.kind,
            soundsLike: query.soundsLike?.nilIfBlank,
            userContext: query.userContext?.nilIfBlank,
            transcript: transcript,
            learner: preferences.learnerSnapshot(recentWords: []),
            clarification: query.clarification,
            detailLevel: query.detail
        )
        let local = FamilyRewind.explanation(for: request)
        let submitted = Date()
        let raw: RewindExplanation
        if let local {
            raw = local
        } else {
            if case .quotaExhausted = subscriptions.resolver.check(.rewindQuestion, feature: .liveRewind, ledger: preferences.ledger, now: submitted) {
                return .quotaExceeded(resetsAt: nil)
            }
            request.learner = preferences.learnerSnapshot(recentWords: repo.recentTransliterations(language: language))
            if !subscriptions.resolver.has(.detailedExplanations) { request.detailLevel = .concise }
            do {
                raw = try await api.explain(request)
            } catch let error as APIError {
                if case .quotaExceeded(_, let resetsAt) = error { return .quotaExceeded(resetsAt: resetsAt) }
                return .failed(message: error.userMessage, transcript: transcript, retryable: error.isRetryable)
            } catch {
                return .failed(message: "Something went wrong getting the explanation.", transcript: transcript, retryable: true)
            }
        }
        let explanationTime = clock.now - t1
        guard isCurrent(query), preferences.language == language, preferences.preferences.cloudProcessingConsent else {
            return .notListening
        }

        // 4. Validate before showing, speaking or saving anything.
        let validated: ExplanationValidator.Result
        do {
            validated = try ExplanationValidator(language: language).validate(raw)
        } catch {
            Log.rewind.error("Explanation failed validation")
            return .failed(message: APIError.invalidResponse.userMessage, transcript: transcript, retryable: true)
        }
        let explanation = validated.explanation

        if explanation.status == .needsClarification, let prompt = explanation.clarification {
            var followUp = query
            followUp.transcript = transcript
            return .needsClarification(prompt, followUp)
        }

        // 5. Learning side effects.
        if local == nil, UsageLedger.dayKey(for: submitted) == UsageLedger.dayKey(for: Date()) {
            preferences.ledger.record(.rewindQuestion, at: submitted)
        }
        preferences.profile.record(.askedForMeaning)
        var saved: [UUID] = []
        if preferences.preferences.autoSaveVocabulary, explanation.status == .answered, !explanation.items.isEmpty {
            saved = repo.save(explanation.items, language: language, heard: explanation.heard, fallbackContext: transcript.lastUtterance, source: .liveRewind).map(\.id)
        }

        let latency = RewindLatency(transcription: transcriptionTime, explanation: explanationTime, total: clock.now - started)
        Log.rewind.info("Rewind answered: transcribe \(latency.transcription.milliseconds, privacy: .public)ms, explain \(latency.explanation.milliseconds, privacy: .public)ms, total \(latency.total.milliseconds, privacy: .public)ms")

        let answer = RewindAnswer(
            askedAt: Date(),
            query: query,
            explanation: explanation,
            transcript: transcript,
            savedEntryIDs: saved,
            warnings: validated.warnings,
            latency: latency,
            spokenReply: transcript.primaryText.isEmpty || transcript.hasLowConfidence() ? nil : validated.replyForPlayback(requestedKind: query.kind),
            isLocal: local != nil
        )
        recentAnswers.insert(answer, at: 0)
        if recentAnswers.count > 20 { recentAnswers.removeLast() }
        return .answered(answer)
    }

    /// Transcribes with the heritage-language model and the English model in
    /// parallel. English failing (e.g. model not yet installed) is tolerated.
    func transcribe(_ snapshot: AudioSnapshot, language: HeritageLanguage) async throws -> RewindTranscript {
        let heritageID = language.configuration.speechLocaleIdentifier
        let englishID = language.configuration.englishLocaleIdentifier
        let transcriber = self.transcriber
        async let primary = transcriber.transcribe(snapshot, localeIdentifier: heritageID)
        async let english: [TranscriptSegment]? = try? transcriber.transcribe(snapshot, localeIdentifier: englishID)
        return RewindTranscript(
            languageCode: language.rawValue,
            primary: try await primary,
            english: await english ?? [],
            windowSeconds: snapshot.duration
        )
    }

    /// Saves words from an uncertain answer after the learner confirms them.
    func saveConfirmed(_ answer: RewindAnswer) -> [UUID] {
        guard isCurrent(answer.query), preferences.language.rawValue == answer.transcript.languageCode else { return [] }
        return repository().save(answer.explanation.items, language: preferences.language, heard: answer.explanation.heard, fallbackContext: answer.transcript.lastUtterance, source: .liveRewind).map(\.id)
    }
}

extension Duration {
    var milliseconds: Int {
        let (seconds, attoseconds) = components
        return Int(seconds * 1_000 + attoseconds / 1_000_000_000_000_000)
    }
}

extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
