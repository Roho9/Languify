import Foundation
import LanguifyKit
import Observation
import SwiftData

/// Composition root. Builds every service once and wires dependencies
/// explicitly; views receive it through the environment and App Intents
/// through `AppDependencyManager`.
@Observable
final class AppServices {
    let preferences: PreferencesStore
    let audioSession: AudioSessionController
    let listening: ListeningSessionManager
    let speechModels: SpeechModelManager
    let delivery: ResponseDelivery
    let api: LanguifyAPIClient
    let tokens: SessionTokenProvider
    let account: AccountService
    let subscriptions: SubscriptionStore
    let rewind: LiveRewindService
    let suggestions: SuggestionService
    let repository: VocabularyRepository
    let usesCloudStore: Bool
    private let defaults: UserDefaults
    private(set) var requiresLocalRelaunch = false
    private(set) var isDeleting = false
    var notice: String?
    let modelContainer: ModelContainer
    let transcriber: SpeechTranscribing

    /// Requested tab, so intents and notifications can navigate.
    var selectedTab: AppTab = .home

    init(inMemoryStore: Bool = false, defaults: UserDefaults = .standard, transcriber: SpeechTranscribing = OnDeviceTranscriber()) throws {
        let preferences = PreferencesStore(defaults: defaults)
        let audioSession = AudioSessionController()
        let session = LanguifyAPIClient.makePrivateSession()
        let tokens = SessionTokenProvider(baseURL: AppConfiguration.apiBaseURL, session: session)
        let api = LanguifyAPIClient(baseURL: AppConfiguration.apiBaseURL, session: session, tokens: tokens)
        self.defaults = defaults
        let (container, cloud) = try LanguifySchema.open(syncWithICloud: defaults.bool(forKey: SyncSettings.key), inMemory: inMemoryStore)
        let speechModels = SpeechModelManager()
        let listening = ListeningSessionManager(audioSession: audioSession, preferences: preferences, modelReady: { language in
            await speechModels.refresh(for: language)
            return speechModels.isReady(for: language)
        })
        let delivery = ResponseDelivery(audioSession: audioSession, preferences: preferences)
        let subscriptions = SubscriptionStore(api: api)
        let context = container.mainContext
        self.usesCloudStore = cloud
        let journal = VocabularyRepository(context: context)
        self.repository = journal
        let repository = { journal }
        let rewind = LiveRewindService(
            session: listening,
            transcriber: transcriber,
            api: api,
            preferences: preferences,
            delivery: delivery,
            subscriptions: subscriptions,
            repository: repository
        )
        let suggestions = SuggestionService(rewind: rewind, api: api, preferences: preferences, subscriptions: subscriptions, repository: repository)

        self.preferences = preferences
        self.audioSession = audioSession
        self.listening = listening
        self.speechModels = speechModels
        self.delivery = delivery
        self.api = api
        self.tokens = tokens
        self.account = AccountService(tokens: tokens, api: api)
        self.subscriptions = subscriptions
        self.rewind = rewind
        self.suggestions = suggestions
        self.modelContainer = container
        self.transcriber = transcriber

        delivery.setCaptureSuppressed = { [weak listening] in listening?.setCaptureSuppressed($0) }
        listening.onSessionWillEnd = { [weak suggestions, weak rewind] buffer in
            rewind?.clearSessionHistory()
            if let buffer { suggestions?.analyzeEndingSession(buffer) }
        }
        preferences.onChange = { [weak listening, weak suggestions, weak rewind, weak delivery, weak audioSession] old, new in
            if new.requiresFreshRecordingConsent(comparedTo: old) {
                listening?.discardSession()
            }
            if old.language != new.language || (old.cloudProcessingConsent && !new.cloudProcessingConsent) {
                audioSession?.practiceRecorder?.cancel()
                delivery?.stop()
                listening?.discardSession()
                suggestions?.dismissAll()
                rewind?.clearSessionHistory()
            }
            if old.responseMode != new.responseMode {
                PendingClarification.clear()
                delivery?.stop()
            }
            if old.proactiveSuggestions && !new.proactiveSuggestions { suggestions?.dismissAll() }
            if old.rewindDuration != new.rewindDuration { listening?.applyRewindDuration(new.rewindDuration) }
        }
        ListeningIntentBridge.manager = listening
    }


    /// Called once at launch.
    func bootstrap() async {
        guard !AppConfiguration.isRunningTests else { return }
        try? discardExports()
        if !usesCloudStore && defaults.bool(forKey: SyncSettings.key) {
            notice = "iCloud isn’t available. Changes are local to this iPhone for now. Check Your data in Profile."
        }
        await speechModels.refresh(for: preferences.language)
        await subscriptions.load()
    }

    /// "Delete all my data": vocabulary, history, preferences, profile,
    /// server-side records and identity. There is never stored audio to delete.
    func deleteEverything() async {
        guard !isDeleting, !account.isWorking else { return }
        isDeleting = true
        defer { isDeleting = false }
        preferences.invalidatePrivacyRevision()
        preferences.preferences.cloudProcessingConsent = false
        audioSession.practiceRecorder?.cancel()
        delivery.stop()
        listening.discardSession()
        suggestions.dismissAll()
        rewind.clearSessionHistory()
        ReminderScheduler.disable()
        do { try discardExports() } catch {
            notice = "Couldn’t remove the temporary export. Unlock your iPhone and try again."
            return
        }
#if DEBUG
        guard PilotHistory.clear() else {
            notice = "Couldn’t clear local pilot progress. Unlock and try again."
            return
        }
#endif
        guard repository.deleteAll() else { return }
        let serverOK = await account.deleteAccount()
        requiresLocalRelaunch = usesCloudStore
        defaults.removeObject(forKey: SyncSettings.key)
        preferences.resetAll()
        selectedTab = .home
        var message = "The journal and settings on this iPhone were erased."
        if !serverOK {
            message += " Server deletion is incomplete. Reconnect with the original service and sign in again if needed, then retry in Profile."
        }
        message += " Check any iCloud copies and shared exports separately."
        notice = message
    }

    /// The app owns only this prefix, including exports left by older builds.
    func discardExports() throws {
        let manager = FileManager.default
        for url in try manager.contentsOfDirectory(at: manager.temporaryDirectory, includingPropertiesForKeys: nil)
            where url.lastPathComponent.hasPrefix("Languify-Export-") && url.pathExtension == "json" {
            try manager.removeItem(at: url)
        }
    }

    func exportData() throws -> URL {
        try discardExports()
        let (vocab, reviews) = try repository.exportPayload()
        let export = LearningDataExport(exportedAt: Date(), preferences: preferences.preferences, profile: preferences.profile, vocabulary: vocab, reviews: reviews, languages: preferences.progressByLanguage)
        let url = FileManager.default.temporaryDirectory.appending(path: "Languify-Export-\(UUID()).json")
        try export.encoded().write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}

enum SyncSettings {
    static let key = "languify.icloud-sync"
}

enum AppTab: Hashable {
    case home, rewind, vocabulary, learn, profile
}
