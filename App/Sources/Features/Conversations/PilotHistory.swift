#if DEBUG
import CryptoKit
import Foundation
import LanguifyKit

/// Test identities are independent of the guest account. A digest indexes
/// local, device-only data. Neither the digest nor the credential is exported.
enum PilotHistory {
    typealias Profile = [String: ConversationProgress]
    private static let vault = KeychainStore(service: "app.languify.pilot.history")
    private static let key = AppConfiguration.isRunningTests ? "tests.\(UUID())" : "observations.v1"

    static func owner(endpoint: URL, token: String) -> String {
        Data(SHA256.hash(data: Data((endpoint.absoluteString + "|" + token).utf8))).base64EncodedString()
    }

    private static func all() throws -> [String: Profile] {
        guard let bytes = try vault.read(key) else { return [:] }
        let saved = try JSONDecoder().decode([String: Profile].self, from: bytes)
        let pruned = saved.mapValues { profile in
            profile.mapValues { progress in
                var progress = progress
                progress.prune(at: .now)
                return progress
            }.filter { !$0.value.entries.isEmpty }
        }.filter { !$0.value.isEmpty }
        if saved != pruned { try persist(pruned) }
        return pruned
    }

    private static func persist(_ profiles: [String: Profile]) throws {
        if profiles.isEmpty {
            guard clear() else { throw CocoaError(.fileWriteUnknown) }
        } else if !vault.set(try JSONEncoder().encode(profiles), for: key) {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    static func read(_ owner: String) throws -> Profile { try all()[owner] ?? [:] }

    static func update(_ owner: String, profile: Profile?) throws {
        var profiles = try all()
        profiles[owner] = profile
        try persist(profiles)
    }

    static func clear() -> Bool { vault.remove(key) }
}
#endif
