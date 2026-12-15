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
        if code == 200 { client?.urlProtocol(self, didLoad: Data("{}".utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

struct TransportTests {
    private func api(_ tokens: TokenProbe, status: Int = 401) -> LanguifyAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TransportStub.self]
        return LanguifyAPIClient(baseURL: URL(string: "https://\(status).test.invalid"), session: URLSession(configuration: config), tokens: tokens)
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
