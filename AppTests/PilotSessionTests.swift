#if DEBUG
import Foundation
import LanguifyKit
import Testing
@testable import Languify

/// No real network, audio, AI or account. Exercise the app's coordinator and
/// actual SwiftData journal with explicitly separate local and remote inputs.
@MainActor
private final class TestRoom: PilotTransport, PilotAudio {
    var changed: (PilotSnapshot) -> Void = { _ in }
    var audio: (Data) -> Void = { _ in }
    var failed: () -> Void = {}
    var congested: () -> Void = {}
    var analysisNotice: String?
    var command: PilotCommand?
    var turn: (@MainActor (ConversationCapture) -> Void)?
    var output: (@MainActor (Data) -> Void)?
    var analyzing = false
    var stopped = true
    var sent = 0
    var played = 0
    let room = UUID().uuidString
    var task = ConversationTask(language: .spanish, goal: .restaurant, role: .booking)
    var mutual = true
    var allow = true
    var isHelper = false

    func connect(_ url: URL, token: String) { publish(.lobby) }
    func send(_ command: PilotCommand) { self.command = command }
    func send(_ frame: Data) { sent += 1 }
    func close() {}
    func start(language: HeritageLanguage, analyze: Bool,
               send: @escaping @MainActor (Data) -> Void,
               turn: @escaping @MainActor (ConversationCapture) -> Void,
               interrupted: @escaping @MainActor () -> Void) async throws {
        analyzing = analyze
        stopped = false
        self.turn = turn
        output = send
    }
    func play(_ frame: Data) { played += 1 }
    func markGap() {}
    func setMuted(_ value: Bool) {}
    func silence() { stopped = true }
    func stop() { silence() }
    func finish() async { silence() }

    func publish(_ phase: PilotPhase) {
        changed(.init(phase: phase, room: room, ticket: String(repeating: "2", count: 32), me: "a",
                      epoch: 1, expires: Int64(Date().addingTimeInterval(60).timeIntervalSince1970 * 1000),
                      mine: false, peerOnline: true, peerHelper: false,
                      coaching: mutual && [.ready, .active, .finishing, .finished].contains(phase),
                      language: task.language, goal: task.goal, role: task.role, helper: isHelper, signal: nil))
    }

    let secret = Data(repeating: 8, count: 32).base64EncodedString()
    func begin(hint: Bool = false) async throws -> (PilotSession, AppServices) {
        let services = try AppServices(inMemoryStore: true, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        services.preferences.preferences.language = task.language
        let session = PilotSession(services, transport: self, audio: self, permission: { self.allow })
        session.address = "wss://example.invalid/pilot"
        session.secret = secret
        session.token = String(repeating: "1", count: 64)
        session.adult = true
        session.goal = task.goal
        session.role = task.role
        session.helper = isHelper
        session.hint = hint
        session.hint = false
        session.connect()
        try #require(session.state?.phase == .lobby)
        session.seek()
        publish(.lobby) // crossed seek notification
        publish(.offer)
        #expect(!session.coaching)
        session.coaching = true
        session.accept()
        publish(.ready)
        #expect(stopped)
        await session.join()
        if allow {
            try #require(command?.action == .ready)
            publish(.active)
            for _ in 0..<100 where !session.live { await Task.yield() }
            try #require(session.live)
        }
        return (session, services)
    }

    func speak(_ text: String = "A las ocho está bien. ¿Afuera?") throws {
        var window = ConversationWindow()
        for i in 0..<20 {
            _ = window.append([Int16](repeating: i < 12 ? 900 : 0, count: 320), startMS: i * 20, possibleEcho: false)
        }
        let result = window.finish()
        let phrase = try #require(result)
        let segment = TranscriptSegment(text: text, start: 0, end: 0.24, confidence: 0.98)
        let capture = try #require(ConversationCapture([segment], window: phrase))
        turn?(capture)
    }

    func complete(_ session: PilotSession) async {
        session.finish()
        #expect(stopped)
        publish(.finishing)
        #expect(session.review == nil)
        publish(.finished)
        for _ in 0..<100 where session.reviewing { await Task.yield() }
    }
}

@MainActor
struct PilotSessionTests {
    @Test func onlyIsolatedOutgoingSpeechCanEnterReviewAndVocabulary() async throws {
        let room = TestRoom()
        let (call, services) = try await room.begin(hint: true)
        defer { call.close() }
        var peer = try PilotMedia(secret: room.secret, room: room.room, me: "b", epoch: 1)
        let pcm = Data(repeating: 25, count: 640)
        room.audio(try peer.seal(pcm))
        #expect(room.played == 1)
        call.toggleMute()
        room.output?(pcm)
        #expect(room.sent == 0)
        call.toggleMute()
        room.output?(pcm)
        #expect(room.sent == 1)
        try room.speak()
        await room.complete(call)
        let card = try #require(call.review)
        #expect(card.assisted)
        #expect(card.retry.contains("three"))
        #expect(services.repository.entries().isEmpty)
        call.record()
        call.record()
        #expect(call.progress.assisted == 1)
        #expect(call.progress.independent == 0)
        call.savePhrase()
        call.savePhrase()
        let saved = try #require(services.repository.entries(language: .spanish).first)
        #expect(saved.nativeScript == card.alternative.native)
        #expect(saved.contextSentence == nil)
        #expect(services.repository.entries().count == 1)
        #expect(services.repository.entries(language: .tamil).isEmpty)
        call.correct("A las seis está bien")
        #expect(call.review?.edited == true)
        #expect(call.progress.entries.isEmpty)
        #expect(DrillFocus.independentRecall.instruction(for: card.skill)?.contains("memory") == true)
        #expect(DrillFocus.abstain.instruction(for: card.skill) == nil)
        #expect(call.review?.alternative.native == "A las seis, por favor.")
        call.correct("")
        #expect(call.review == nil)
    }

    @Test(arguments: [PilotPhase.discarded, .blocked, .reconnect])
    func revokedOrInterruptedTurnsNeverReturn(_ phase: PilotPhase) async throws {
        let room = TestRoom()
        let (call, services) = try await room.begin()
        defer { call.close() }
        try room.speak()
        room.publish(phase)
        try room.speak()
        room.output?(Data(repeating: 0, count: 640))
        call.savePhrase()
        #expect(room.stopped && room.sent == 0)
        #expect(call.review == nil && !call.canReview)
        #expect(services.repository.entries().isEmpty)
    }

    @Test(arguments: [true, false])
    func oneSidedConsentOrHelperNeverAnalyzes(_ helper: Bool) async throws {
        let room = TestRoom()
        room.isHelper = helper
        room.mutual = helper
        let (call, _) = try await room.begin()
        defer { call.close() }
        #expect(!room.analyzing)
        try room.speak()
        await room.complete(call)
        #expect(call.review == nil)
    }

    @Test func languageRoundTripInvalidatesPendingReview() async throws {
        let room = TestRoom()
        let (call, services) = try await room.begin()
        defer { call.close() }
        try room.speak()
        services.preferences.preferences.language = .tamil
        services.preferences.preferences.language = .spanish
        room.publish(.finished)
        call.savePhrase()
        #expect(call.review == nil && services.repository.entries().isEmpty && room.stopped)
    }

    @Test func withdrawDuringReviewCancelsBothAndRejectsLateSpeech() async throws {
        let room = TestRoom()
        let (call, services) = try await room.begin()
        defer { call.close() }
        try room.speak()
        call.finish()
        room.publish(.finishing)
        room.publish(.finished)
        #expect(call.reviewing)
        call.end(.revoke)
        #expect(room.command?.action == .revoke)
        room.publish(.finished) // queued before withdrawal
        try room.speak()
        room.publish(.discarded)
        await Task.yield()
        call.savePhrase()
        call.record()
        #expect(!call.reviewing && !call.canReview && call.review == nil)
        #expect(services.repository.entries().isEmpty && call.progress.entries.isEmpty)
    }

    @Test func repeatStartsFreshAndCancellationAllowsAnotherInvitation() async throws {
        let room = TestRoom()
        let (call, _) = try await room.begin(hint: true)
        defer { call.close() }
        try room.speak()
        await room.complete(call)
        #expect(call.review?.assisted == true)
        call.seek()
        #expect(!call.hint && !call.sawHint && call.review == nil)
        room.publish(.waiting)
        call.end(.discard)
        room.publish(.lobby)
        #expect(call.notice == "Invitation cancelled.")
        call.seek()
        #expect(room.command?.action == .seek && call.seeking)
    }

    @Test func assistanceIsBoundToThisTaskAndRoleEvenIfHidden() throws {
        let services = try AppServices(inMemoryStore: true, defaults: UserDefaults(suiteName: UUID().uuidString)!)
        let room = TestRoom()
        let call = PilotSession(services, transport: room, audio: room)
        defer { call.close() }
        call.hint = true
        call.hint = false
        #expect(call.sawHint)
        call.role = .host
        #expect(!call.sawHint)
        call.role = .booking
        #expect(call.sawHint)
        call.hint = true
        call.goal = .train
        #expect(!call.hint && !call.sawHint)
        call.goal = .restaurant
        #expect(call.sawHint)
    }

    @Test func noGrantOrUntrustedAddress() async throws {
        for address in ["ws://example.com/pilot", "wss://name@example.com/pilot",
                        "wss://example.com/pilot?token=x", "wss://example.com/other"] {
            #expect(PilotLink.endpoint(address) == nil)
        }
        let room = TestRoom()
        room.allow = false
        room.task = .init(language: .spanish, goal: .train, role: .booking)
        let (call, _) = try await room.begin()
        defer { call.close() }
        #expect(call.goal == .train)
        #expect(room.command?.action == .discard && room.stopped)
    }
}
#endif
