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
