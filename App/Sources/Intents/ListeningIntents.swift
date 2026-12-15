import AppIntents

/// Foreground navigation only. Siri cannot attest that everyone in the room
/// has agreed. A separate in-app alert precedes every microphone start.
struct StartListeningIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Live Rewind"
    static let description = IntentDescription("Opens Live Rewind so you can confirm everyone's consent before listening.")
    static let supportedModes: IntentModes = .foreground(.immediate)
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Dependency private var services: AppServices

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        services.selectedTab = .rewind
        if services.listening.state.isSessionActive {
            return .result(dialog: "Your Live Rewind session is open.")
        }
        return .result(dialog: "Open Live Rewind and confirm everyone's consent to start.")
    }
}
