import Foundation
import LanguifyKit

/// Identifiers and bearer tokens belong to exactly one service. Never forward
/// credentials from a development server to a different backend.
actor SessionTokenProvider: AuthTokenProviding {
    private let keychain: KeychainStore
    private let registrar: LanguifyAPIClient
    private var inflight: Task<TokenResponse, Error>?
    private var identityRevision = UUID()

    private enum Account {
        static let installID = "install-id"
        static let installToken = "install-token"
        static let userToken = "user-token"
    }

    init(keychain: KeychainStore? = nil, baseURL: URL?, session: URLSession? = nil) {
        self.keychain = keychain ?? KeychainStore(service: Self.service(for: baseURL))
        self.registrar = LanguifyAPIClient(baseURL: baseURL, session: session, tokens: nil)
    }

    static func service(for url: URL?) -> String {
        "app.languify.Languify.v2." + (url?.absoluteString ?? "offline")
    }

    var isSignedIn: Bool { validToken(Account.userToken) != nil }

    func currentToken() async throws -> String {
        if let user = validToken(Account.userToken) { return user.token }
        if let install = validToken(Account.installToken) { return install.token }
        return try await registerInstall().token
    }

    /// Deletion must not create an unrelated identity or downgrade a signed-in
    /// account to guest. A failed preflight preserves the keychain for retry.
    func deletionToken() async throws -> String? {
        if try keychain.read(Account.userToken) != nil {
            guard let user = validToken(Account.userToken), user.userId != nil else { throw APIError.unauthorized }
            return user.token
        }
        if let guest = validToken(Account.installToken) { return guest.token }
        guard try keychain.read(Account.installID) != nil else {
            guard try keychain.read(Account.installToken) == nil else { throw APIError.unauthorized }
            return nil
        }
        return try await registerInstall().token
    }

    func invalidate() async {
        keychain.remove(Account.installToken)
        // Retain the Apple identity marker until reauthentication or sign-out.
    }

    func storeUserToken(_ token: TokenResponse) throws {
        guard token.userId != nil else { throw APIError.invalidResponse }
        try store(token, Account.userToken)
    }

    func signOut() -> Bool { keychain.remove(Account.userToken) }

    func resetIdentity() -> Bool {
        identityRevision = UUID()
        inflight?.cancel()
        inflight = nil
        // Remove the Apple identity last so partial failures can be retried.
        return keychain.remove(Account.installToken) && keychain.remove(Account.installID)
            && keychain.remove(Account.userToken)
    }

    private func registerInstall() async throws -> TokenResponse {
        let revision = identityRevision
        if let inflight {
            let token = try await inflight.value
            guard revision == identityRevision else { throw CancellationError() }
            return token
        }
        let id: String
        if let bytes = try keychain.read(Account.installID) {
            guard let existing = String(data: bytes, encoding: .utf8),
                  UUID(uuidString: existing) != nil else { throw APIError.unauthorized }
            id = existing
        } else {
            id = UUID().uuidString
            guard keychain.set(Data(id.utf8), for: Account.installID) else { throw APIError.unauthorized }
        }
        let task = Task { try await registrar.registerInstall(InstallRegistration(installId: id)) }
        inflight = task
        defer { if revision == identityRevision { inflight = nil } }
        let token = try await task.value
        guard revision == identityRevision else { throw CancellationError() }
        try store(token, Account.installToken)
        return token
    }

    private func validToken(_ account: String) -> TokenResponse? {
        guard let data = try? keychain.read(account),
              let token = try? LanguifyAPIClient.makeDecoder().decode(TokenResponse.self, from: data),
              token.expiresAt > Date().addingTimeInterval(60) else { return nil }
        return token
    }

    private func store(_ token: TokenResponse, _ account: String) throws {
        let data = try LanguifyAPIClient.makeEncoder().encode(token)
        guard keychain.set(data, for: account) else { throw APIError.unauthorized }
    }
}
