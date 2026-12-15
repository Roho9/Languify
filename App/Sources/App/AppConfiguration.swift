import Foundation
import OSLog

enum AppConfiguration {
    private static func setting(_ key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.contains("$(") ? nil : trimmed
    }

    static func endpoint(_ value: String?, allowHTTP: Bool = false) -> URL? {
        guard let value, let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "https" || (allowHTTP && scheme == "http"),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    static var apiBaseURL: URL? {
        guard !isRunningTests, setting("LanguifyProvider") != nil else { return nil }
        #if DEBUG
        return endpoint(setting("LanguifyAPIBaseURL"), allowHTTP: true)
        #else
        guard privacyPolicyURL != nil, setting("LanguifyRetention") != nil else { return nil }
        return endpoint(setting("LanguifyAPIBaseURL"))
        #endif
    }

    static var consentScope: String { (apiBaseURL?.absoluteString ?? "") + "|" + aiDisclosure }

    static var aiDisclosure: String {
        guard let url = apiBaseURL, let provider = setting("LanguifyProvider") else {
            return "AI is unavailable in this build. You can still practise offline. No conversation text will be sent."
        }
        let transport = url.scheme == "http" ? "Development connection is unencrypted. Use invented examples only. " : ""
        let retention = setting("LanguifyRetention") ?? "Retention is unverified. Use only invented examples."
        return transport + "Languify sends text to \(url.host ?? "its server") for processing by \(provider). Rewind shares your question, hints and recent transcript. Practice can share your turns or selected words. Requests can include skill ratings and recent words. Audio stays on your iPhone. \(retention)"
    }

    static var accountEnabled: Bool { apiBaseURL != nil && setting("LanguifyAccount") == "YES" }
    static var storeEnabled: Bool { apiBaseURL != nil && setting("LanguifyStore") == "YES" }
    static let iCloudContainer = "iCloud.app.languify.Languify"
    static var privacyPolicyURL: URL? { endpoint(setting("LanguifyPrivacyURL")) }
    static var supportURL: URL? { endpoint(setting("LanguifySupportURL")) }
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static var isRunningTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("-ui-testing")
        #else
        false
        #endif
    }
}
/// Logging that never records conversation content. Only states, durations
/// and error categories are logged.
enum Log {
    static let audio = Logger(subsystem: "app.languify", category: "audio")
    static let speech = Logger(subsystem: "app.languify", category: "speech")
    static let rewind = Logger(subsystem: "app.languify", category: "rewind")
    static let store = Logger(subsystem: "app.languify", category: "store")
    static let account = Logger(subsystem: "app.languify", category: "account")
    static let data = Logger(subsystem: "app.languify", category: "data")
}
