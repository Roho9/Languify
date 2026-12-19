import ActivityKit
import AppIntents
import Foundation

/// Lock Screen content is limited to session status and controls. Never pass
/// transcripts, answers or clarification text into ActivityKit.
nonisolated struct ListeningActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var status: Status
        var rewindSeconds: Int
        var startedAt: Date
    }

    enum Status: String, Codable, Hashable {
        case listening
        case paused
        case interrupted
        case processing

        var label: String {
            switch self {
            case .listening: "Listening"
            case .paused: "Paused"
            case .interrupted: "Mic in use by iOS"
            case .processing: "Listening and thinking"
            }
        }
    }

    var languageName: String
}

/// Ends the listening session. Used by the Live Activity's Stop button and by
/// Siri ("Stop Languify"). As a `LiveActivityIntent` it always runs in the app
/// process, even when triggered from the widget extension.
struct StopListeningIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Listening"
    static let description = IntentDescription("Stops Languify's listening session and discards the temporary audio buffer.")

    init() {}

    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if WIDGET_EXTENSION
        return .result(dialog: "Open Languify to check and stop listening.")
        #else
        let stopped = await ListeningIntentBridge.stop()
        return .result(dialog: stopped ? "Stopped listening." : "Languify wasn't listening.")
        #endif
    }
}
