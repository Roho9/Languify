import Foundation
import LanguifyKit
import Testing
@testable import Languify

@MainActor
struct AccountBoundaryTests {
    @Test func differentBackendsCannotShareCredentials() {
        let dev = SessionTokenProvider.service(for: URL(string: "http://localhost:8787"))
        let live = SessionTokenProvider.service(for: URL(string: "https://example.org"))
        #expect(dev != live)
        #expect(dev != SessionTokenProvider.service(for: nil))
    }

    @Test func invalidOrInsecureDistributionEndpointsAreRejected() {
        for value in ["file:///tmp", "http://example.org", "https://user@example.org",
                      "https://example.org/?secret=test", "https://example.org/#private", "/api"] {
            #expect(AppConfiguration.endpoint(value) == nil)
        }
        #expect(AppConfiguration.endpoint("https://example.org") != nil)
        #expect(AppConfiguration.endpoint("http://localhost:8787", allowHTTP: true) != nil)
    }

    @Test func expiredAppleIdentityCannotDeleteGuest() async throws {
        let store = KeychainStore(service: "tests.\(UUID())")
        defer { store.remove("user-token") }
        let tokens = SessionTokenProvider(keychain: store, baseURL: nil)
        #expect(try await tokens.deletionToken() == nil)
        let expired = Data(#"{"token":"old","expires_at":"2000-01-01T00:00:00Z","user_id":"apple-test"}"#.utf8)
        try #require(store.set(expired, for: "user-token"))
        await #expect(throws: APIError.unauthorized) { _ = try await tokens.deletionToken() }
        #expect(try store.read("user-token") == expired)
        #expect(try store.read("install-id") == nil)
    }
}

extension RewindIntegrationTests {
    @MainActor
    @Test func registrationAndUsageShareTransportWithoutForwardingAuthorization() async throws {
        let store = KeychainStore(service: "test.\(UUID())")
        let url = URL(string: "https://service.invalid")!
        let session = StubURLProtocol.session()
        defer {
            session.invalidateAndCancel()
            StubURLProtocol.handler = nil
            store.remove("install-id")
            store.remove("install-token")
        }
        StubURLProtocol.handler = { request in
            #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
            switch request.url?.path {
            case "/v1/auth/install":
                #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
                return (200, Data(#"{"token":"fixture","expires_at":"2099-01-01T00:00:00Z"}"#.utf8))
            case "/v1/usage":
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer fixture")
                return (200, Data(#"{"tier":"free","day":"2026-12-19","used":{},"limits":{}}"#.utf8))
            default:
                Issue.record("Unexpected API path")
                return (404, Data())
            }
        }
        let tokens = SessionTokenProvider(keychain: store, baseURL: url, session: session)
        let client = LanguifyAPIClient(baseURL: url, session: session, tokens: tokens)
        #expect(try await client.usage().tier == .free)
        #expect(StubURLProtocol.requestCount == 2)
    }
}
