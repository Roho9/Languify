import Foundation
import Testing
@testable import LanguifyKit

private actor TokenProbe: AuthTokenProviding {
    var reads = 0
    var invalidations = 0
    let cancelRequest: Bool
    init(cancelRequest: Bool = false) { self.cancelRequest = cancelRequest }
    func currentToken() async throws -> String {
        reads += 1
        if cancelRequest { withUnsafeCurrentTask { $0?.cancel() } }
        return "test-token"
    }
    func invalidate() async { invalidations += 1 }
}

private final class TransportStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let request = self.request
        #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        if request.httpMethod == "DELETE" {
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer original")
        }
        let code = Int(request.url?.host?.split(separator: ".").first ?? "") ?? 401
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if code == 200 {
            let phrase = #"{"native_script":"Où ?","transliteration":"ou","english":"Where?"}"#
            let nested = request.url?.host == "200.wrong.invalid"
                ? #"{"native_script":"哪里","transliteration":"nǎlǐ","english":"Where?"}"#
                : phrase
            let json = switch request.url?.path {
            case "/v1/tutor/turn":
                #"{"reply":\#(phrase),"correction":{"natural":\#(nested),"explanation":"Example"},"encouragement":"Try it.","assessment":{"fluency":0.5,"grammar":0.4,"complete_sentence":false,"used_english":false}}"#
            case "/v1/lessons":
                #"{"title":"Visit","goal":"Ask","steps":[{"kind":"listen_and_repeat","prompt":"Say it","model":\#(nested)}]}"#
            default: "{}"
            }
            client?.urlProtocol(self, didLoad: Data(json.utf8))
        }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

struct TransportTests {
    private func api(_ tokens: TokenProbe, status: Int = 401, fixture: String = "test") -> LanguifyAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TransportStub.self]
        return LanguifyAPIClient(baseURL: URL(string: "https://\(status).\(fixture).invalid"), session: URLSession(configuration: config), tokens: tokens)
    }

    @Test func privateSessionDoesNotStoreRequestOrIdentityData() {
        let session = LanguifyAPIClient.makePrivateSession()
        defer { session.invalidateAndCancel() }
        let config = session.configuration
        #expect(config.urlCache == nil)
        #expect(config.httpCookieStorage == nil)
        #expect(config.urlCredentialStorage == nil)
        #expect(!config.httpShouldSetCookies)
        #expect(config.httpAdditionalHeaders == nil)
    }

    @Test func deletionCannotFallBackToAnotherIdentity() async {
        let tokens = TokenProbe()
        await #expect(throws: APIError.unauthorized) { try await api(tokens).deleteAccount(using: "original") }
        #expect(await tokens.reads == 0)
        #expect(await tokens.invalidations == 0)
    }

    @Test func onlyCompletedDeletionCanDiscardCredentials() async throws {
        for code in [200, 202] {
            await #expect(throws: APIError.invalidResponse) {
                try await api(TokenProbe(), status: code).deleteAccount(using: "original")
            }
        }
        try await api(TokenProbe(), status: 204).deleteAccount(using: "original")
    }

    @Test func readsRefreshOnlyOnce() async {
        let tokens = TokenProbe()
        await #expect(throws: APIError.unauthorized) { _ = try await api(tokens).usage() }
        #expect(await tokens.reads == 2)
        #expect(await tokens.invalidations == 1)
    }

    @Test func cancelledDuringTokenLookup() async {
        let tokens = TokenProbe(cancelRequest: true)
        let request = Task { try await api(tokens).usage() }
        await #expect(throws: CancellationError.self) { _ = try await request.value }
        #expect(await tokens.invalidations == 0)
    }

    @Test func rejectsStaleLanguageBeforeAccessingNetworkCredentials() async {
        let transcript = RewindTranscript(languageCode: "hi", primary: [.init(text: "पानी", start: 0, end: 1)],
            english: [], windowSeconds: 30)
        let learner = LearnerSnapshot(comprehension: 4, speaking: 2, reading: 2)
        let tokens = TokenProbe()
        let client = api(tokens)
        await #expect(throws: APIError.invalidResponse) {
            try await client.explain(.init(language: .mandarin, question: "What?", kind: .word,
                                           transcript: transcript, learner: learner))
        }
        await #expect(throws: APIError.invalidResponse) {
            try await client.suggestions(.init(language: .spanish, transcript: transcript, learner: learner, knownWords: []))
        }
        #expect(await tokens.reads == 0)
    }

    @Test func practiceRepliesAndNestedCorrectionsUseTargetSpelling() async throws {
        let learner = LearnerSnapshot(comprehension: 4, speaking: 2, reading: 2)
        let lesson = LessonRequest(language: .french, focus: .speaking,
                                   words: [.init(transliteration: "où", english: "where", context: nil)], learner: learner)
        let tutor = TutorTurnRequest(language: .french, scenario: "Visit", history: [],
                                     learnerUtterance: "Où ?", learnerUtteranceConfidence: nil, learner: learner)
        let good = api(TokenProbe(), status: 200)
        let reply = try await good.tutorTurn(tutor)
        #expect(reply.reply.transliteration == "Où ?")
        #expect(reply.correction?.natural.transliteration == "Où ?")
        let lessonResult = try await good.lesson(lesson)
        #expect(lessonResult.steps.first?.model?.transliteration == "Où ?")
        let wrong = api(TokenProbe(), status: 200, fixture: "wrong")
        await #expect(throws: APIError.invalidResponse) { try await wrong.tutorTurn(tutor) }
        await #expect(throws: APIError.invalidResponse) { try await wrong.lesson(lesson) }
    }

    @Test func dailyMeterResetsAtServerMidnight() throws {
        var ledger = UsageLedger()
        let now = try Date("2026-10-21T23:59:59Z", strategy: .iso8601)
        ledger.record(.rewindQuestion, at: now)
        #expect(ledger.day == "2026-10-21")
        ledger.roll(to: now.addingTimeInterval(2))
        #expect(ledger.day == "2026-10-22")
        #expect(ledger.used(.rewindQuestion) == 0)
    }
}
