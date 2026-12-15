import LanguifyKit
import SwiftUI

/// Each AI activity starts with its own disclosure and a deliberate action.
/// The global consent switch must also be on.
struct PracticeDisclosure: View {
    let title: String
    let detail: String
    let actionTitle: String
    let action: () -> Void
    @Environment(AppServices.self) private var services

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: title, subtitle: detail)
            Label(AppConfiguration.aiDisclosure, systemImage: "lock.shield")
                .font(.subheadline)
            Text("Audio stays on this iPhone. AI suggestions can be wrong, especially for regional expressions.")
                .font(.footnote).foregroundStyle(.secondary)
            if services.api.baseURL == nil {
                Text("Online practice is unavailable in this build. You can still practise offline.")
            } else if !services.preferences.preferences.cloudProcessingConsent {
                Text("AI is off. You can allow AI explanations in Profile under Privacy & consent.")
                Button("Open Profile") { services.selectedTab = .profile }.secondaryAction()
            } else {
                Button(actionTitle, action: action).primaryAction()
            }
            NavigationLink("Practise a reply offline") { FirstConversationView() }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }
}
