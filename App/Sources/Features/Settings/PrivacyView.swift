import LanguifyKit
import SwiftUI

struct PrivacyView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        @Bindable var prefs = services.preferences
        Form {
            Section {
                Toggle("Allow AI explanations", isOn: $prefs.preferences.cloudProcessingConsent)
                    .disabled(!prefs.preferences.cloudProcessingConsent &&
                              (services.api.baseURL == nil || services.listening.state.isSessionActive || services.listening.state == .requestingPermission))
                Text(AppConfiguration.aiDisclosure).font(.footnote).foregroundStyle(.secondary)
            } footer: {
                Text("Get agreement from everyone before sharing text. To enable this here, end the current session. Turning it off stops listening and cancels pending work. Text already sent cannot be recalled.")
            }

#if DEBUG
            if PilotSession.enabled {
                Section("Private Conversations") {
                    Text("Voice goes live to your invited partner through an encrypted relay. They could record externally. Coaching needs both people’s permission and processes each learner’s own speech on their iPhone. Leave to discard pending feedback.")
                    Text("Connect in Conversations to delete the separate pilot account or export its speaking history. Deleting app history clears local pilot observations. It does not revoke the invitation or erase safety reports.")
                }
            }
#endif
            Section("How audio is handled") {
                PrivacyRow(symbol: "hand.raised", text: "Start a session or tap the microphone for practice. Check the microphone indicator and the app’s listening status. Listening can continue when locked.")
                PrivacyRow(symbol: "memorychip", text: "The rolling window holds 30 seconds to two minutes in memory. Pausing stops new audio. Stop clears the window.")
                PrivacyRow(symbol: "iphone", text: "Recognition runs on your iPhone. Audio in a question or an explicit suggestion request stays in memory during processing. It isn’t uploaded or written to disk.")
                PrivacyRow(symbol: "text.bubble", text: "Stop alone sends nothing. If enabled, Stop and suggest words shares text from the last window and recent words.")
                PrivacyRow(symbol: "character.book.closed", text: "Your journal can keep words, a context sentence, examples, notes and study progress. Turn off automatic saving in Profile to choose what to keep.")
            }

            Section("Other people") {
                RecordingConsentNote()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Privacy")
    }
}

private struct PrivacyRow: View {
    let symbol: String
    let text: String
    var body: some View {
        Label(text, systemImage: symbol).font(.subheadline)
    }
}

struct DataManagementView: View {
    @Environment(AppServices.self) private var services
    @AppStorage(SyncSettings.key) private var syncEnabled = false
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var confirmHistory = false
    @State private var confirmAll = false
    @State private var deletionMessage: String?

    var body: some View {
        Form {
            Section {
                Toggle("Sync vocabulary with iCloud", isOn: $syncEnabled)
                    .disabled(!syncEnabled && FileManager.default.ubiquityIdentityToken == nil)
                LabeledContent("Current journal", value: services.usesCloudStore ? "iCloud enabled" : "Local")
            } footer: {
                Text(FileManager.default.ubiquityIdentityToken == nil
                     ? "Sign in to iCloud in the Settings app to use sync. "
                     : "Changes take effect after relaunch. Your iCloud account receives words, saved sentences and reviews. Turning this off does not erase existing cloud copies.")
            }

            Section {
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share export file", systemImage: "square.and.arrow.up") }
                    Button("Remove temporary file") { discardExport() }
                } else {
                    Button { export() } label: { Label("Export my learning data", systemImage: "arrow.down.doc") }
                }
                if let exportError { Text(exportError).foregroundStyle(.orange) }
            } footer: {
                Text("A JSON file with your words, review history, preferences, reply checks and skill profiles for all languages.")
            }

            Section {
#if DEBUG
                if PilotSession.enabled {
                    Text("Delete your separate pilot account in Conversations first. Both options below clear local speaking history only for the pilot.")
                }
#endif
                Button("Delete learning history", role: .destructive) { confirmHistory = true }
                Button("Delete all my data", role: .destructive) { confirmAll = true }
                    .disabled(services.account.isWorking || services.isDeleting)
            } footer: {
                Text("Deleting learning history resets reviews, reply checks and skill progress in every language. You keep your words, goals and self-ratings. Deleting all data removes words, history, settings, your guest or Apple sign-in identity, and Languify's server-side usage records.")
            }

            if let deletionMessage {
                Section { Text(deletionMessage) }
            }
        }
        .navigationTitle("Your Data")
        .onDisappear { discardExport() }
        .confirmationDialog("Delete learning history?", isPresented: $confirmHistory, titleVisibility: .visible) {
            Button("Delete history", role: .destructive) {
                discardExport()
                guard services.repository.deleteLearningHistory() else { return }
                services.rewind.clearSessionHistory()
#if DEBUG
                guard PilotHistory.clear() else {
                    deletionMessage = "Journal review history cleared. Couldn’t remove pilot history. Unlock and retry."
                    return
                }
#endif
                services.preferences.resetLearningHistory()
                deletionMessage = "Learning history deleted."
            }
        }
        .confirmationDialog("Delete everything?", isPresented: $confirmAll, titleVisibility: .visible) {
            Button("Delete all data", role: .destructive) {
                exportURL = nil
                Task { await services.deleteEverything() }
            }
        } message: {
            Text("This can’t be undone. Deletions may sync to other devices with iCloud enabled. Copies outside this journal and files already shared may remain. This does not cancel a subscription.")
        }
    }

    private func discardExport() {
        exportURL = nil
        do { try services.discardExports() }
        catch { exportError = "Couldn’t remove the temporary export." }
    }

    private func export() {
        exportError = nil
        do {
            exportURL = try services.exportData()
        } catch {
            exportError = "Couldn't create the export."
        }
    }
}
