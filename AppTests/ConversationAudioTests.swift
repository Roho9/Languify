#if DEBUG
import Foundation
import LanguifyKit
import Testing
@testable import Languify

@MainActor
struct ConversationAudioTests {
    @Test func disabledBuildPathCannotStart() async throws {
        let services = try AppServices(inMemoryStore: true, defaults: UserDefaults(suiteName: "pilot.\(UUID())")!)
        let audio = ConversationAudio(services: services)
        do {
            try await audio.start(language: services.preferences.language, analyze: true,
                send: { _ in Issue.record("Unexpected transmission") },
                turn: { _ in Issue.record("Unexpected analysis") }, interrupted: {})
            Issue.record("Unexpected call")
        } catch ConversationAudio.Failure.unavailable {}
        #expect(!services.audioSession.conversationActive)
    }

    @Test func conversationOwnershipRejectsRewindPlaybackAndPractice() async throws {
        let services = try AppServices(inMemoryStore: true, defaults: UserDefaults(suiteName: "pilot.\(UUID())")!)
        let audio = ConversationAudio(services: services)
        services.audioSession.conversation = audio
        defer { services.audioSession.conversation = nil }
        await services.listening.startAfterParticipantConsent()
        #expect(services.listening.state == .idle)
        #expect(services.listening.lastError?.contains("Conversations") == true)
        let practice = UtteranceRecorder(services: services)
        await practice.start()
        #expect(practice.state == .idle)
        #expect(practice.errorMessage?.contains("Conversations") == true)
        services.delivery.pronounce("Hola", language: .spanish)
        #expect(!services.delivery.isSpeaking)
        #expect(services.listening.bufferedSeconds == 0)
    }

    @Test func wholeAlternativesAndUncertainSegmentsSurviveRecognition() throws {
        var detector = ConversationWindow()
        for i in 0..<25 {
            let frame = [Int16](repeating: i < 15 ? 500 : 0, count: 320)
            _ = detector.append(frame, startMS: i * 20, possibleEcho: false)
        }
        let result = detector.finish()
        let turn = try #require(result)
        let start = TranscriptSegment(text: "A las", start: 0, end: 0.1, confidence: 1)
        let end = TranscriptSegment(text: "ocho.", start: 0.1, end: 0.3, confidence: 0.92, alternatives: ["seis."])
        let capture = try #require(ConversationCapture([start, end], window: turn))
        #expect(capture.text == "A las ocho.")
        #expect(capture.alternatives == ["A las seis."])
        #expect(capture.confidence == 0.92)
        var uncertain = start
        uncertain.confidence = nil
        #expect(ConversationCapture([uncertain, end], window: turn)?.reliable == false)
    }
}
#endif
