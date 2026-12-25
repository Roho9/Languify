import AppIntents
import AuthenticationServices
import LanguifyKit
import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppServices.self) private var services
    @State private var reminderFailed = false
    @State private var reminderPending = false
    @State private var showPaywall = false
    @State private var showManageSubscriptions = false

    var body: some View {
        @Bindable var prefs = services.preferences
        NavigationStack {
            Form {
#if DEBUG
                if PilotSession.enabled {
                    Section("Speaking history") {
                        Text("Connect with your invitation to view, export or remove private speaking evidence for this language.")
                        ConversationEntry()
                    }
                }
#endif
                if AppConfiguration.accountEnabled {
                    Section("Account") { AccountRow() }
                }
                if AppConfiguration.storeEnabled {
                    Section("Subscription") {
                        HStack {
                            Label(services.subscriptions.tier == .premium ? "Premium" : "Free", systemImage: services.subscriptions.tier == .premium ? "crown.fill" : "person")
                            Spacer()
                            if services.subscriptions.tier == .premium {
                                Button("Manage") { showManageSubscriptions = true }
                            } else {
                                Button("Upgrade") { showPaywall = true }
                            }
                        }
                    }
                }
                if AppConfiguration.apiBaseURL != nil {
                    Section { UsageRow() } footer: { Text("On this device. Counts reset at midnight UTC.") }
                }

                Section {
                    Picker("Practice language", selection: $prefs.preferences.language) { LanguageOptions() }
                        .pickerStyle(.navigationLink)
                        .accessibilityIdentifier("profile.language")
                    NavigationLink("Speech models") { SpeechModelsView() }
                    NavigationLink("How I use \(prefs.language.displayName)") {
                        ScrollView {
                            AbilitiesStep(skills: $prefs.preferences.skills, rating: $prefs.preferences.selfRating)
                                .padding()
                        }
                        .navigationTitle(prefs.language.displayName)
                        .navigationBarTitleDisplayMode(.inline)
                    }
                } header: {
                    Text("Language")
                } footer: {
                    Text("\(prefs.language.varietyNote) Switching ends listening. Ratings, goals, display and progress are separate for each language.")
                }

                Section {
                    Picker("Rewind window", selection: $prefs.preferences.rewindDuration) {
                        ForEach(RewindDuration.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Answers", selection: $prefs.preferences.responseMode) {
                        ForEach(ResponseMode.allCases) { Text($0.label).tag($0) }
                    }
                } header: {
                    Text("Live Rewind")
                } footer: {
                    Text(prefs.preferences.responseMode.detail + " With spoken answers, How to reply can play the first reply after the English explanation when a matching voice is available. Extending the window or enabling automatic saving or suggestions ends the current session. Start again with everyone’s agreement.")
                }

                Section("Display") {
                    WordDisplayOptions(language: prefs.language, display: $prefs.preferences.scriptDisplay, showNative: $prefs.preferences.showNativeScript)
                }

                Section {
                    Toggle("Save asked-about words automatically", isOn: $prefs.preferences.autoSaveVocabulary)
                    NavigationLink("Learning goals") {
                        List(LearningGoal.allCases) { goal in
                            Toggle(goal.label, isOn: Binding(
                                get: { prefs.preferences.goals.contains(goal) },
                                set: { selected in
                                    if selected { prefs.preferences.goals.insert(goal) }
                                    else { prefs.preferences.goals.remove(goal) }
                                }
                            ))
                        }
                        .navigationTitle("Learning goals")
                    }
                    if services.subscriptions.resolver.has(.proactiveSuggestions) {
                        Toggle("Offer word suggestions", isOn: $prefs.preferences.proactiveSuggestions)
                            .disabled(!prefs.preferences.cloudProcessingConsent)
                        Text("Choose Stop and suggest words in Rewind to share the last transcript and recent words. Stop alone shares nothing.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Toggle("Daily practice reminder", isOn: Binding(
                        get: { prefs.preferences.dailyReminder },
                        set: { enabled in
                            if enabled { schedule(hour: prefs.preferences.reminderHour) }
                            else {
                                ReminderScheduler.disable()
                                prefs.preferences.dailyReminder = false
                                reminderFailed = false
                            }
                        }
                    )).disabled(reminderPending)
                    if prefs.preferences.dailyReminder {
                        Picker("Reminder time", selection: Binding(
                            get: { prefs.preferences.reminderHour }, set: { schedule(hour: $0) }
                        )) {
                            ForEach(0..<24, id: \.self) { hour in
                                if let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) {
                                    Text(date, style: .time).tag(hour)
                                }
                            }
                        }.disabled(reminderPending)
                    }
                    if reminderFailed {
                        Text("Couldn’t schedule a reminder. Check notification access in iPhone Settings.").foregroundStyle(.secondary)
                    }
                } header: { Text("Learning") }

                Section {
                    NavigationLink { PrivacyView() } label: { Label("Privacy & consent", systemImage: "lock.shield") }
                    NavigationLink { DataManagementView() } label: { Label("Your data", systemImage: "externaldrive") }
                }

                Section("Siri") {
                    NavigationLink { SiriCommandsView() } label: { Label("What you can say", systemImage: "mic.badge.plus") }
                }

                Section("Help & legal") {
                    NavigationLink("Using Languify") { HelpView() }
                    if let support = AppConfiguration.supportURL { Link("Support and feedback", destination: support) }
                    if let policy = AppConfiguration.privacyPolicyURL { Link("Privacy policy", destination: policy) }
                    Link("Terms of use", destination: AppConfiguration.termsURL)
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    LabeledContent("AI service", value: AppConfiguration.apiBaseURL == nil ? "Not configured" : "Configured")
                }
            }
            .navigationTitle("Profile")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
        }
    }

    private func schedule(hour: Int) {
        guard !reminderPending else { return }
        reminderPending = true
        Task {
            let enabled = await ReminderScheduler.enable(hour: hour)
            defer { reminderPending = false }
            guard services.preferences.preferences.hasCompletedOnboarding else {
                ReminderScheduler.disable()
                return
            }
            reminderFailed = !enabled
            if enabled {
                services.preferences.preferences.reminderHour = hour
                services.preferences.preferences.dailyReminder = true
            }
        }
    }
}

private struct HelpView: View {
    var body: some View {
        List {
#if DEBUG
            if PilotSession.enabled {
                Section("Conversations") {
                    Text("Agree on a time and task with your invited partner. Choose different roles. If voice fails, check microphone access, close Live Rewind and reconnect. Leave at any time. Report blocks the pair. Contact your invitation coordinator for support.")
                }
            }
#endif
            Section("First conversation") {
                Text("Try a starter phrase in Learn, or add a word in Vocabulary. Review it from memory before revealing the answer.")
            }
            Section("Live Rewind") {
                Text("Get everyone’s agreement before starting. Check Speech models for your language, then open Rewind and confirm. Ask just after hearing the phrase. Tap Stop if anyone changes their mind.")
                Text("Microphone unavailable? Check access in iPhone Settings. If a call interrupts you, check listening status before continuing.")
            }
            Section("Accessibility") {
                Text("Use iPhone Settings → Accessibility for VoiceOver, Larger Text and Reduce Motion. Choose Silent under Answers to read explanations. Tap a speaker button only when you’re ready to play audio.")
            }
            Section("Feedback") {
                Text("Include your app version, iOS version, language and the steps that led to the issue. Leave out private conversations, exports and names.")
                if let support = AppConfiguration.supportURL { Link("Send feedback", destination: support) }
                else {
                    ShareLink(item: "Languify feedback\nLanguage and version\nSteps\nExpected result\nWhat happened") {
                        Label("Share a feedback template", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }.navigationTitle("Using Languify")
    }
}

private struct AccountRow: View {
    @Environment(AppServices.self) private var services
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let account = services.account
        VStack(alignment: .leading, spacing: 8) {
            if account.isSignedIn {
                HStack {
                    Label("Signed in with Apple", systemImage: "person.crop.circle.badge.checkmark")
                    Spacer()
                    Button("Sign out") { Task { await account.signOut() } }
                }
            } else {
                Text("Optional. Signing in keeps your subscription and usage with you across devices. Your vocabulary syncs separately through iCloud.")
                    .font(.footnote).foregroundStyle(.secondary)
                SignInWithAppleButton(.signIn) { request in
                    account.configure(request)
                } onCompletion: { result in
                    Task { await account.handle(result) }
                }
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 44)
                .disabled(account.isWorking)
            }
            if let error = account.errorMessage {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
        }
    }
}

private struct UsageRow: View {
    @Environment(AppServices.self) private var services
    var body: some View {
        let resolver = services.subscriptions.resolver
        let limit = resolver.plan.dailyLimits[.rewindQuestion] ?? 0
        var ledger = services.preferences.ledger
        let _ = ledger.roll(to: Date())
        LabeledContent("Rewind questions today", value: "\(ledger.used(.rewindQuestion)) of \(limit)")
    }
}

struct SpeechModelsView: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let language = services.preferences.language
        let manager = services.speechModels
        let inactive = manager.releasableLocales(keeping: language)
        Form {
            Section {
                ModelStatusRow(localeIdentifier: language.configuration.speechLocaleIdentifier)
            } header: { Text(language.displayName) } footer: {
                Text("Live Rewind needs this model. Family replies work offline even when the model is unavailable.")
            }
            Section {
                ModelStatusRow(localeIdentifier: language.configuration.englishLocaleIdentifier)
            } header: { Text("English · Optional") } footer: {
                Text("Helps when you switch between languages. Your iPhone transcribes the audio locally.")
            }
            if !inactive.isEmpty {
                Section {
                    ForEach(inactive, id: \.identifier) { locale in
                        Button("Release \(Locale.current.localizedString(forIdentifier: locale.identifier) ?? locale.identifier)") {
                            Task { await manager.release(locale, keeping: language) }
                        }
                    }
                } header: { Text("Other speech models") } footer: {
                    Text("Release an unused model to free a slot. You may need to download it again when you switch back.")
                }
            }
        }
        .task(id: language) { await manager.refresh(for: language) }
        .navigationTitle("Speech Models")
    }
}

struct SiriCommandsView: View {
    var body: some View {
        List {
            Section {
                Text("These are example shortcuts. Start opens the app for consent. Availability and phrasing depend on Siri. Use the Rewind tab if a command fails.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Session") {
                Text("\u{201C}Start Languify\u{201D}")
                Text("\u{201C}Stop Languify\u{201D}")
            }
            Section("Questions") {
                Text("\u{201C}Ask Languify what that word meant\u{201D}")
                Text("\u{201C}Ask Languify what that sentence meant\u{201D}")
                Text("\u{201C}Ask Languify what was just said\u{201D}")
                Text("\u{201C}Ask Languify how to respond\u{201D}")
                Text("\u{201C}Tell Languify which word\u{201D} (after it asks you to choose)")
            }
            Section {
                ShortcutsLink()
            } footer: {
                Text("Only Spoken allows Siri to read conversation content. Siri controls its own audio route and may use the speaker. For privacy, use Silent and check the app.")
            }
        }
        .navigationTitle("Siri")
    }
}
