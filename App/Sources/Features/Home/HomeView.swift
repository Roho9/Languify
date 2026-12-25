import LanguifyKit
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppServices.self) private var services
    @Query(sort: \VocabularyEntry.lastEncounteredAt, order: .reverse) private var entries: [VocabularyEntry]

    var body: some View {
        let language = services.preferences.language
        let mine = entries.filter { $0.languageCode == language.rawValue }
        let due = ReviewQueue.dueCount(in: mine.map(\.studyCard), now: Date())

        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if !services.listening.state.isSessionActive {
                        Text("Practising \(language.displayName)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("home.currentLanguage")
                    }
#if DEBUG
                    if PilotSession.enabled && !services.listening.state.isSessionActive {
                        Card {
                            Label("Speak with your partner", systemImage: "person.2.fill")
                                .font(.title2.bold())
                            Text("Choose a five-minute task. Listen for a change and work out a plan together.")
                            ConversationEntry()
                        }
                    }
#endif
                    listeningCard

                    if !services.suggestions.pending.isEmpty {
                        SuggestionsCard()
                    }

                    HStack(spacing: 12) {
                        StatTile(value: "\(mine.count)", label: "Words saved", symbol: "character.book.closed")
                        StatTile(value: "\(due)", label: "Ready to review", symbol: "rectangle.stack")
                    }

                    if due > 0 {
                        NavigationLink {
                            FlashcardSessionView()
                        } label: {
                            Label("Review \(due) word\(due == 1 ? "" : "s")", systemImage: "rectangle.stack")
                        }
                        .primaryAction()
                    }

                    if mine.isEmpty {
                        Card {
                            Label("Your first conversation", systemImage: "bubble.left.and.bubble.right")
                                .font(.headline)
                            Text("Try a family exchange in \(language.displayName). You can practise without a microphone or an internet connection.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            NavigationLink { FirstConversationView() } label: {
                                Label("Try a conversation", systemImage: "play.circle")
                            }
                            .secondaryAction()
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "Recently learned")
                            ForEach(mine.prefix(5)) { entry in
                                NavigationLink {
                                    VocabularyDetailView(entry: entry)
                                } label: {
                                    Card(padding: 14) {
                                        HStack {
                                            PhraseView(nativeScript: entry.nativeScript, transliteration: entry.transliteration, english: entry.englishMeaning, size: .compact)
                                            StatusBadge(status: entry.status)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !mine.isEmpty { NextStepCard() }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle(greeting(language))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    @Bindable var prefs = services.preferences
                    Menu {
                        Picker("Practice language", selection: $prefs.preferences.language) { LanguageOptions() }
                    } label: {
                        Label(language.displayName, systemImage: "globe")
                    }
                    .accessibilityLabel("Switch language, currently \(language.displayName)")
                    .accessibilityIdentifier("home.language")
                }
            }
        }
    }

    private var listeningCard: some View {
        let listening = services.listening
        return Card {
            HStack(spacing: 14) {
                Image(systemName: listening.state.isSessionActive ? "waveform" : "waveform.slash")
                    .font(.title)
                    .foregroundStyle(listening.state.isCapturing ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .symbolEffect(.variableColor.iterative, isActive: listening.state.isCapturing && !reduceMotion)
                    .frame(width: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sessionTitle)
                        .font(.headline)
                    Text(listening.state.isSessionActive ? "Open Live Rewind to ask about recent speech." : "With everyone’s agreement, keep the last \(services.preferences.preferences.rewindDuration.label) of speech in memory.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if listening.state.isSessionActive {
                Button("Open Live Rewind") { services.selectedTab = .rewind }
                    .secondaryAction()
            } else {
                StartListeningButton(identifier: "home.start")
                if let message = listening.lastError {
                    Label(message, systemImage: "exclamationmark.triangle").font(.footnote)
                }
            }
        }
    }

    private var sessionTitle: String {
        switch services.listening.state {
        case .listening, .processing: "Listening for \(services.preferences.language.displayName)"
        case .interrupted: "Listening interrupted"
        case .paused: "Listening paused"
        case .requestingPermission: "Waiting for permission"
        default: "Ready when you are"
        }
    }

    private func greeting(_ language: HeritageLanguage) -> String {
        let config = language.configuration
        let prefs = services.preferences.preferences
        if prefs.showNativeScript && prefs.scriptDisplay == .nativeScriptFirst { return config.sampleGreetingNative }
        let greeting = config.sampleGreetingTransliteration
        return greeting.prefix(1).uppercased() + greeting.dropFirst()
    }
}

private struct StatTile: View {
    let value: String
    let label: String
    let symbol: String
    var body: some View {
        Card(padding: 14) {
            Image(systemName: symbol).foregroundStyle(.tint).accessibilityHidden(true)
            Text(value).font(.title.weight(.semibold)).monospacedDigit()
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Recommends one next learning action from the weakest skill estimate.
private struct NextStepCard: View {
    @Environment(AppServices.self) private var services

    var body: some View {
        let focus = services.preferences.profile.focusAreas.first ?? .speaking
        Card {
            HStack {
                Text("Suggested next").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                EstimateLabel()
            }
            if AppConfiguration.apiBaseURL == nil || !services.preferences.preferences.cloudProcessingConsent {
                Text("Try a reply out loud").font(.headline)
                Text("Read the family question, say your answer, then compare it with a sample reply.")
                    .font(.subheadline).foregroundStyle(.secondary)
                NavigationLink("Practise offline") { FirstConversationView() }.buttonStyle(.bordered)
            } else {
                Text(title(focus)).font(.headline)
                Text(detail(focus)).font(.subheadline).foregroundStyle(.secondary)
                Button("Go to Learn") { services.selectedTab = .learn }
                    .buttonStyle(.bordered)
            }
        }
    }

    private func title(_ d: SkillDimension) -> String {
        switch d {
        case .speaking, .sentenceConstruction: "Practise a short conversation"
        case .pronunciation: "Practise saying your saved words"
        case .vocabulary: "Review your words"
        case .listening: "Take the listening quiz"
        case .grammar: "Try a lesson on sentence patterns"
        }
    }

    private func detail(_ d: SkillDimension) -> String {
        "\(d.label) looks like your biggest opportunity right now, based on your practice so far."
    }
}
