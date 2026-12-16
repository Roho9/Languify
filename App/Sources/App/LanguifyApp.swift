import AppIntents
import SwiftData
import SwiftUI

@main
struct LanguifyApp: App {
    @State private var services: AppServices?

    init() {
        _services = State(initialValue: Self.open())
    }

    private static func open() -> AppServices? {
        let defaults: UserDefaults
        if AppConfiguration.isRunningTests {
            defaults = UserDefaults(suiteName: "tests.\(UUID())") ?? .standard
        } else {
            defaults = .standard
        }
        do {
            let services = try AppServices(inMemoryStore: AppConfiguration.isRunningTests, defaults: defaults)
            AppDependencyManager.shared.add(dependency: services)
            return services
        } catch {
            Log.data.fault("Could not open the persistent journal")
            return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if let services, services.requiresLocalRelaunch {
                ContentUnavailableView("Reopen Languify to continue", systemImage: "icloud.slash",
                    description: Text((services.notice ?? "") + " Close and reopen the app before adding words so the journal can switch to local storage."))
            } else if let services {
                RootView()
                    #if DEBUG
                    // A hosted simulator can ignore system appearance changes during an active test.
                    .preferredColorScheme(AppConfiguration.isRunningTests && ProcessInfo.processInfo.arguments.contains("-ui-testing-dark") ? .dark : nil)
                    #endif
                    .environment(services)
                    .modelContainer(services.modelContainer)
                    .task { await services.bootstrap() }
                    .disabled(services.isDeleting)
                    .overlay {
                        if services.isDeleting {
                            ProgressView("Deleting data…").padding().background(.regularMaterial, in: .rect(cornerRadius: 18))
                        }
                    }
                    .alert("Journal update", isPresented: Binding(
                        get: { services.notice != nil || services.repository.lastError != nil },
                        set: { if !$0 { services.notice = nil; services.repository.lastError = nil } }
                    )) {
                        Button("OK", role: .cancel) {}
                    } message: {
                        Text(services.notice ?? services.repository.lastError ?? "")
                    }
            } else {
                ContentUnavailableView {
                    Label("Your journal couldn’t open", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("Check that your iPhone is unlocked and has free storage. Your existing journal hasn’t been replaced.")
                } actions: {
                    Button("Try again") { self.services = Self.open() }.buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
