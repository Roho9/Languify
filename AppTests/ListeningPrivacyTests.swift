import AppIntents
import Foundation
import LanguifyKit
import Testing
@testable import Languify

@MainActor
struct ListeningPrivacyTests {
    private func preferences() -> PreferencesStore {
        PreferencesStore(defaults: UserDefaults(suiteName: "privacy.\(UUID())")!)
    }

    @Test func stoppingDuringPermissionPromptInvalidatesLateGrant() async {
        let shown = AsyncStream<Void>.makeStream()
        let reply = AsyncStream<Void>.makeStream()
        let session = ListeningSessionManager(audioSession: AudioSessionController(), preferences: preferences(), modelReady: { _ in true }, isInBackground: { false }) {
            shown.continuation.yield(())
            for await _ in reply.stream {}
            return true
        }
        let start = Task {
            defer { shown.continuation.finish() }
            await session.startAfterParticipantConsent()
        }
        var prompt = shown.stream.makeAsyncIterator()
        #expect(await prompt.next() != nil)
        #expect(session.state == .requestingPermission)
        await session.stop()
        reply.continuation.finish()
        await start.value
        #expect(session.state == .idle)
        #expect(session.startedAt == nil)
        #expect(session.bufferedSeconds == 0)
    }

    @Test func permissionDenialAndResetNeverStartCapture() async {
        let session = ListeningSessionManager(audioSession: AudioSessionController(), preferences: preferences(), modelReady: { _ in true }, isInBackground: { false }) { false }
        await session.startAfterParticipantConsent()
        #expect(session.state == .failed(.microphonePermissionDenied))
        session.handle(.mediaServicesReset)
        #expect(!session.state.isCapturing)
        #expect(session.bufferedSeconds == 0)
    }

    @Test func backgroundEntryCannotPromptOrStartCapture() async {
        let session = ListeningSessionManager(audioSession: AudioSessionController(), preferences: preferences(),
            modelReady: { _ in true }, isInBackground: { true }) {
            Issue.record("Background start must be refused before asking for permission")
            return false
        }
        await session.startAfterParticipantConsent()
        #expect(session.state == .idle)
        #expect(session.lastError == ListeningFailure.cannotStartInBackground.userMessage)
        #expect(session.startedAt == nil)
    }

    @Test func missingModelDoesNotRequestTheMicrophone() async {
        let session = ListeningSessionManager(audioSession: AudioSessionController(), preferences: preferences(), modelReady: { _ in false }) {
            Issue.record("Unavailable speech must not request permission")
            return false
        }
        await session.startAfterParticipantConsent()
        #expect(session.state == .idle)
        #expect(session.lastError != nil)
    }

    @Test func sensitiveShortcutsRequestUnlockAndStartOpensApp() {
        #expect(StartListeningIntent.supportedModes == .foreground(.immediate))
        #expect(StartListeningIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(AskWordIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(AskSentenceIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(ExplainRecentSpeechIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(HowToRespondIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(AskLanguifyIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
        #expect(AnswerClarificationIntent.authenticationPolicy == .requiresLocalDeviceAuthentication)
    }

    @Test func revisionDoesNotReviveOldWorkAfterConsentOrLanguageRoundTrip() {
        let prefs = preferences()
        prefs.preferences.cloudProcessingConsent = true
        let original = prefs.privacyRevision
        prefs.preferences.cloudProcessingConsent = false
        prefs.preferences.cloudProcessingConsent = true
        #expect(original != prefs.privacyRevision)
        let changed = prefs.privacyRevision
        prefs.preferences.language = .tamil
        prefs.preferences.language = .malayalam
        #expect(changed != prefs.privacyRevision)
    }
}

@MainActor
struct SpeechReadinessTests {
    @Test func staleProbeCannotOverwriteFreshAvailability() async {
        let firstStarted = AsyncStream<Void>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        var calls = 0
        let models = SpeechModelManager(loadState: { id in
            guard id == "fr-FR" else { return .unsupported }
            calls += 1
            guard calls == 1 else { return .notInstalled }
            firstStarted.continuation.finish()
            for await _ in release.stream {}
            return .installed
        }, loadReservations: { [] })
        let older = Task {
            defer { firstStarted.continuation.finish() }
            await models.refresh(for: .french)
        }
        for await _ in firstStarted.stream {}
        await models.refresh(for: .french)
        release.continuation.finish()
        await older.value
        #expect(calls == 2)
        #expect(models.state(for: "fr-FR") == .notInstalled)
        #expect(!models.isReady(for: .french))
    }

    @Test(arguments: HeritageLanguage.allCases)
    func primaryAndEnglishProbesOverlap(language: HeritageLanguage) async {
        let first = AsyncStream<Void>.makeStream()
        // A regression to sequential probes fails the assertion instead of hanging.
        let timeout = Task {
            try await Task.sleep(for: .seconds(3))
            first.continuation.finish()
        }
        defer { timeout.cancel() }
        var probes: [String] = []
        var overlapped = false
        let models = SpeechModelManager(loadState: { id in
            probes.append(id)
            if probes.count == 1 {
                for await _ in first.stream {}
                overlapped = probes.count == 2
            } else {
                first.continuation.finish()
            }
            return id == language.configuration.speechLocaleIdentifier ? .installed : .unsupported
        }, loadReservations: { [] })
        await models.refresh(for: language)
        #expect(overlapped)
        #expect(probes.sorted() == models.requiredLocales(for: language).sorted())
        #expect(models.isReady(for: language))
        #expect(models.state(for: language.configuration.englishLocaleIdentifier) == .unsupported)
    }
}
