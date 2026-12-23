import Foundation
import LanguifyKit
import Testing
@testable import Languify

/// Integration tests for the pipeline: audio snapshot -> transcription ->
/// explanation request -> validation -> vocabulary journal.
extension RewindIntegrationTests {
@MainActor
@Suite
struct LiveRewindServiceTests {
    init() {
        StubURLProtocol.handler = nil
        StubURLProtocol.lastBody = nil
    }

    func transcriber() -> FakeTranscriber {
        FakeTranscriber(byLocale: ["ml-IN": Fixtures.malayalamSegments, "en-IN": []])
    }

    @Test func answersAndSavesVocabulary() async throws {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber())
        let outcome = await h.service.ask(RewindQuery(question: "What did that last word mean?", kind: .word, speakAnswer: false))

        guard case .answered(let answer) = outcome else {
            Issue.record("Expected an answer, got \(outcome)")
            return
        }
        #expect(answer.explanation.items.first?.transliteration == "madi")
        #expect(answer.savedEntryIDs.count == 1)
        let saved = h.repository.entries()
        #expect(saved.count == 1)
        #expect(saved.first?.contextSentence == "avanu bhayankara madiyaanu")
        #expect(saved.first?.contextTranslation == "He is really lazy.")
        #expect(h.preferences.ledger.used(.rewindQuestion) == 1)
        #expect(h.service.recentAnswers.count == 1)
        #expect(h.audio.processingCount == 1)

        // Only text was sent: the request carries the transcript, no audio.
        let body = try #require(StubURLProtocol.lastBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let transcript = try #require(json["transcript"] as? [String: Any])
        #expect((transcript["primary"] as? [[String: Any]])?.first?["text"] as? String == "avanu bhayankara madi aanu")
        #expect(json["language"] as? String == "ml")
        #expect(String(decoding: body, as: UTF8.self).contains("samples") == false)
    }

    @Test func familyReplyUsesEachPrimaryAndCompanionLocale() async throws {
        for language in HeritageLanguage.allCases {
            let config = language.configuration
            let conversation = try #require(ReplyPractice.examples(in: language).first)
            let companion = TranscriptSegment(text: "Please", start: 0, end: 1)
            let response = RewindExplanation(
                status: .answered, kind: .respond, spokenSummary: "A suggestion.",
                suggestedReplies: [conversation.reply]
            )
            let data = try LanguifyAPIClient.makeEncoder().encode(response)
            StubURLProtocol.handler = { _ in (200, data) }
            for confidence in [0.9, 0.4] {
                let segment = TranscriptSegment(text: conversation.question.nativeScript, start: 0, end: 2, confidence: confidence)
                let h = RewindHarness(transcriber: FakeTranscriber(byLocale: [
                    config.speechLocaleIdentifier: [segment], config.englishLocaleIdentifier: [companion]
                ]))
                h.preferences.preferences.language = language
                let outcome = await h.service.ask(RewindQuery(question: "How should I respond?", kind: .respond, speakAnswer: false))
                guard case .answered(let answer) = outcome else {
                    Issue.record("No reply for \(language.rawValue)")
                    continue
                }
                #expect(answer.transcript.primary == [segment])
                #expect(answer.transcript.english == [companion])
                #expect(answer.spokenReply == (confidence > 0.6 ? conversation.reply.nativeScript : nil))
                let body = try #require(StubURLProtocol.lastBody)
                let request = try LanguifyAPIClient.makeDecoder().decode(RewindExplainRequest.self, from: body)
                #expect(request.language == language)
                #expect(request.transcript.languageCode == language.rawValue)
                #expect(request.transcript.primary == [segment])
            }
        }
    }

    @Test func authoredRepliesSkipNetworkAndMeterOnlyContextualWork() async throws {
        for language in HeritageLanguage.allCases {
            let example = try #require(ReplyPractice.examples(in: language).first)
            let recognized = TranscriptSegment(text: example.question.nativeScript, start: 0, end: 2, confidence: 0.97)
            let h = RewindHarness(transcriber: FakeTranscriber(byLocale: [language.configuration.speechLocaleIdentifier: [recognized]]))
            h.preferences.preferences.language = language
            let query = RewindQuery(question: "How would I respond in \(language.displayName)?", kind: .respond, speakAnswer: false)
            guard case .answered(let answer) = await h.service.ask(query) else {
                Issue.record("Missing authored reply for \(language.rawValue)")
                continue
            }
            #expect(answer.isLocal)
            #expect(answer.spokenReply == example.reply.nativeScript)
            #expect(answer.explanation.heard?.englishNatural == example.question.english)
            #expect(h.preferences.ledger.used(.rewindQuestion) == 0)
            #expect(h.repository.entries().isEmpty)

            // A local word lookup still works once the service quota is spent.
            for _ in 0..<10 { h.preferences.ledger.record(.rewindQuestion, at: Date()) }
            let lookup = RewindQuery(question: "What does that word mean?", kind: .word,
                                     soundsLike: example.focus.transliteration, speakAnswer: false)
            guard case .answered(let word) = await h.service.ask(lookup) else {
                Issue.record("Missing local lookup after quota for \(language.rawValue)")
                continue
            }
            #expect(word.isLocal)
            #expect(word.savedEntryIDs.count == 1)
            #expect(h.repository.entries(language: language).first?.nativeScript == example.focus.nativeScript)
            #expect(h.preferences.ledger.used(.rewindQuestion) == 10)
            #expect(StubURLProtocol.requestCount == 0)

            var custom = query
            custom.userContext = "I need to decline."
            guard case .quotaExceeded = await h.service.ask(custom) else {
                Issue.record("A custom question still requires the service quota")
                continue
            }
            h.service.clearSessionHistory()
            #expect(h.service.saveConfirmed(word).isEmpty)
            #expect(await h.service.ask(answer.query) == .notListening)
        }
        #expect(StubURLProtocol.requestCount == 0)
    }

    @Test func exactLocalMatchStillRequiresConsentAndRespectsManualSaving() async throws {
        let segment = TranscriptSegment(text: "നിനക്ക് എന്ത് വേണം?", start: 0, end: 2, confidence: 0.97)
        let h = RewindHarness(transcriber: FakeTranscriber(byLocale: ["ml-IN": [segment]]), consent: false)
        h.preferences.preferences.autoSaveVocabulary = false
        var query = RewindQuery(question: RewindQuestionKind.word.defaultQuestion, kind: .word, speakAnswer: false)
        guard case .needsCloudConsent(let transcript) = await h.service.ask(query) else {
            Issue.record("Expected transcript-only result before consent")
            return
        }
        #expect(h.service.recentAnswers.isEmpty)
        h.preferences.preferences.cloudProcessingConsent = true
        query.sessionID = h.service.sessionID
        query.transcript = transcript
        guard case .answered(let answer) = await h.service.ask(query) else {
            Issue.record("Expected a local answer to the consented retry")
            return
        }
        #expect(answer.isLocal)
        #expect(h.repository.entries().isEmpty)
        #expect(h.service.saveConfirmed(answer).count == 1)
        #expect(StubURLProtocol.requestCount == 0)
    }

    @Test func competingAlternativesAndCustomRequestsStillUseTheService() async throws {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let segment = TranscriptSegment(text: "നിനക്ക് എന്ത് വേണം?", start: 0, end: 2, confidence: 0.97)
        let h = RewindHarness(transcriber: FakeTranscriber(byLocale: ["ml-IN": [segment]]))
        var query = RewindQuery(question: RewindQuestionKind.word.defaultQuestion, kind: .word, speakAnswer: false)
        query.userContext = "An earlier question."
        guard case .answered(let custom) = await h.service.ask(query) else {
            Issue.record("Expected server answer")
            return
        }
        #expect(!custom.isLocal)
        #expect(h.preferences.ledger.used(.rewindQuestion) == 1)
        var competing = segment
        competing.alternatives = ["നിനക്ക് എന്ത് വേണ്ട?"]
        query.transcript = .init(languageCode: "ml", primary: [competing], english: [], windowSeconds: 5)
        query.sessionID = h.service.sessionID
        query.userContext = nil
        guard case .answered(let answer) = await h.service.ask(query) else {
            Issue.record("Expected server answer with competing readings")
            return
        }
        #expect(!answer.isLocal)
        #expect(StubURLProtocol.requestCount == 2)
        #expect(h.preferences.ledger.used(.rewindQuestion) == 2)
    }

    @Test func differentLanguageCannotReuseACachedTranscript() async {
        let h = RewindHarness(transcriber: transcriber())
        let transcript = RewindTranscript(languageCode: "ml", primary: Fixtures.malayalamSegments, english: [], windowSeconds: 30)
        var retry = RewindQuery(question: "Try again", kind: .word, transcript: transcript, speakAnswer: false)
        retry.sessionID = h.service.sessionID
        h.preferences.preferences.language = .spanish
        #expect(await h.service.ask(retry) == .notListening)
        #expect(StubURLProtocol.requestCount == 0)
        #expect(h.repository.entries().isEmpty)
    }

    @Test func askingTwiceMergesTheEntry() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber())
        _ = await h.service.ask(RewindQuery(question: "word?", kind: .word, speakAnswer: false))
        _ = await h.service.ask(RewindQuery(question: "word?", kind: .word, speakAnswer: false))
        let entries = h.repository.entries()
        #expect(entries.count == 1)
        #expect(entries.first?.encounterCount == 2)
    }

    @Test func notListeningWithoutSession() async {
        let h = RewindHarness(transcriber: transcriber())
        h.audio.isSessionActive = false
        #expect(await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) == .notListening)
    }

    @Test func silenceNeverReachesTheCloud() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber())
        h.audio.audio = AudioSnapshot(samples: Array(repeating: 0, count: 16_000 * 5), sampleRate: 16_000)
        #expect(await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) == .noSpeech)
        #expect(StubURLProtocol.requestCount == 0)
    }

    @Test func emptyTranscriptIsNoSpeech() async {
        let h = RewindHarness(transcriber: FakeTranscriber())
        #expect(await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) == .noSpeech)
    }

    @Test func withoutConsentOnlyTranscribes() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber(), consent: false)
        let outcome = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false))
        guard case .needsCloudConsent(let transcript) = outcome else {
            Issue.record("Expected consent prompt"); return
        }
        #expect(transcript.primaryText == "avanu bhayankara madi aanu")
        #expect(StubURLProtocol.requestCount == 0)
    }

    @Test func missingSpeechModelIsReported() async {
        let h = RewindHarness(transcriber: FakeTranscriber(error: .modelNotInstalled("ml-IN")))
        #expect(await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) == .speechModelMissing)
    }

    @Test func clarificationKeepsTheTranscriptForTheFollowUp() async {
        StubURLProtocol.handler = { _ in
            (200, Fixtures.explanationJSON(status: "needs_clarification", clarification: #"{"question":"Which word?","options":["madi","bhayankara"]}"#, items: "[]"))
        }
        let h = RewindHarness(transcriber: transcriber())
        let outcome = await h.service.ask(RewindQuery(question: "that word?", kind: .word, speakAnswer: false))
        guard case .needsClarification(let prompt, let followUp) = outcome else {
            Issue.record("Expected clarification"); return
        }
        #expect(prompt.options == ["madi", "bhayankara"])
        #expect(followUp.transcript?.primaryText == "avanu bhayankara madi aanu")
        #expect(h.repository.entries().isEmpty)

        // The same-session clarification reuses the original transcript for free.
        #expect(h.preferences.ledger.used(.rewindQuestion) == 0)
        h.audio.audio = AudioSnapshot(samples: [], sampleRate: 16_000)
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        var next = followUp
        next.clarification = ClarificationAnswer(question: prompt.question, chosenOption: "madi")
        guard case .answered = await h.service.ask(next) else {
            Issue.record("Expected answer after clarification"); return
        }
        let body = String(decoding: StubURLProtocol.lastBody ?? Data(), as: UTF8.self)
        #expect(body.contains("\"chosen_option\":\"madi\""))
        #expect(h.preferences.ledger.used(.rewindQuestion) == 1)

        h.service.clearSessionHistory()
        StubURLProtocol.lastBody = nil
        #expect(await h.service.ask(next) == .notListening)
        #expect(StubURLProtocol.lastBody == nil)
    }

    @Test func manualSaveRespectsSessionLifetime() async throws {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber())
        h.preferences.preferences.autoSaveVocabulary = false
        guard case .answered(let answer) = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) else {
            Issue.record("Expected answer")
            return
        }
        #expect(h.repository.entries().isEmpty)
        #expect(h.service.saveConfirmed(answer).count == 1)
        h.service.clearSessionHistory()
        #expect(h.service.saveConfirmed(answer).isEmpty)
        #expect(h.service.latestQuery == nil)
        #expect(h.service.latestOutcome == nil)
        #expect(h.service.recentAnswers.isEmpty)
    }

    @Test func aLateModelRequestCannotReplaceTheNewerLocalAnswer() async throws {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let gate = TranscriptionGate()
        let h = RewindHarness(transcriber: gate)
        let first = Task {
            defer { gate.requestEnded() }
            return await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false))
        }
        #expect(await gate.waitForStart())
        defer { gate.finish() }
        let example = try #require(ReplyPractice.examples(in: .malayalam).first)
        let segment = TranscriptSegment(text: example.question.nativeScript, start: 0, end: 2, confidence: 0.98)
        let query = RewindQuery(question: RewindQuestionKind.sentence.defaultQuestion, kind: .sentence,
                                transcript: RewindTranscript(languageCode: "ml", primary: [segment], english: [], windowSeconds: 30),
                                speakAnswer: false, sessionID: h.service.sessionID)
        let newer = await h.service.ask(query)
        guard case .answered(let answer) = newer, answer.isLocal else {
            Issue.record("Expected the authored answer")
            return
        }
        gate.finish()
        guard case .answered = await first.value else {
            Issue.record("Expected the earlier request to finish")
            return
        }
        #expect(h.service.latestOutcome == newer)
        #expect(h.service.recentAnswers.count == 2)
        #expect(!h.service.isWorking)
    }

    @Test func stoppedTranscriptionCannotUploadOrRestoreHistory() async {
        let gate = TranscriptionGate()
        let h = RewindHarness(transcriber: gate)
        let request = Task {
            defer { gate.requestEnded() }
            return await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false))
        }
        #expect(await gate.waitForStart())
        h.service.clearSessionHistory()
        gate.finish()
        #expect(await request.value == .notListening)
        #expect(StubURLProtocol.lastBody == nil)
        #expect(h.service.latestOutcome == nil)
        #expect(h.service.recentAnswers.isEmpty)
        #expect(!h.service.isWorking)
    }

    @Test func revokedConsentIsCheckedAfterTranscription() async {
        let gate = TranscriptionGate()
        let h = RewindHarness(transcriber: gate)
        let request = Task {
            defer { gate.requestEnded() }
            return await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false))
        }
        #expect(await gate.waitForStart())
        h.preferences.preferences.cloudProcessingConsent = false
        gate.finish()
        guard case .needsCloudConsent = await request.value else {
            Issue.record("Expected a new consent check")
            return
        }
        #expect(StubURLProtocol.lastBody == nil)
    }

    @Test func uncertainAnswersAreNotAutoSaved() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON(status: "uncertain")) }
        let h = RewindHarness(transcriber: transcriber())
        guard case .answered(let answer) = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) else {
            Issue.record("Expected answer"); return
        }
        #expect(answer.savedEntryIDs.isEmpty)
        #expect(h.repository.entries().isEmpty)
        #expect(h.service.saveConfirmed(answer).count == 1)
    }

    @Test func serverQuotaIsSurfaced() async {
        StubURLProtocol.handler = { _ in (402, Data(#"{"error":"quota_exceeded","action":"rewind_question","limit":10,"resets_at":"2026-10-22T00:00:00Z"}"#.utf8)) }
        let h = RewindHarness(transcriber: transcriber())
        let outcome = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false))
        guard case .quotaExceeded(let resetsAt) = outcome else {
            Issue.record("Expected quota, got \(outcome)"); return
        }
        #expect(resetsAt != nil)
    }

    @Test func localQuotaBlocksBeforeTheRequest() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON()) }
        let h = RewindHarness(transcriber: transcriber())
        for _ in 0..<10 { h.preferences.ledger.record(.rewindQuestion, at: Date()) }
        guard case .quotaExceeded = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) else {
            Issue.record("Expected quota"); return
        }
        #expect(StubURLProtocol.requestCount == 0)
    }

    @Test func offlineKeepsTranscriptForRetry() async {
        StubURLProtocol.handler = nil
        let h = RewindHarness(transcriber: transcriber())
        guard case .failed(_, let transcript, let retryable) = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) else {
            Issue.record("Expected failure"); return
        }
        #expect(transcript != nil)
        #expect(retryable)
    }

    @Test func invalidAIOutputIsRejected() async {
        StubURLProtocol.handler = { _ in (200, Fixtures.explanationJSON(items: "[]", heard: "null")) }
        let h = RewindHarness(transcriber: transcriber())
        guard case .failed = await h.service.ask(RewindQuery(question: "q", kind: .word, speakAnswer: false)) else {
            Issue.record("Expected validation failure"); return
        }
        #expect(h.repository.entries().isEmpty)
    }
}
}
