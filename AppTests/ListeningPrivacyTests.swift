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
