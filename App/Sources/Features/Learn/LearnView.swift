import LanguifyKit
import SwiftData
import SwiftUI

struct LearnView: View {
    @Environment(AppServices.self) private var services
    @Query private var entries: [VocabularyEntry]
    @State private var showPaywall = false

    var body: some View {
        let language = services.preferences.language
        let mine = entries.filter { $0.languageCode == language.rawValue }
        let due = ReviewQueue.dueCount(in: mine.map(\.studyCard), now: Date())
        let resolver = services.subscriptions.resolver
        let examples = ReplyPractice.examples(in: language)
        let retry = examples.firstIndex { services.preferences.replies[$0.scene] == .withHelp }

        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    SectionHeader(title: "Practise in \(language.displayName)", subtitle: recommendation(due: due))
#if DEBUG
                    if PilotSession.enabled { ConversationEntry() }
#endif
                    LearnLink(title: "Family replies", detail: "Hear or read a question, then build your own answer", symbol: "text.bubble", locked: false) {
                        FirstConversationView()
                    }
                    .accessibilityIdentifier("learn.replies")
                    if let retry {
                        LearnLink(title: "Try again from memory", detail: examples[retry].scene, symbol: "arrow.clockwise", locked: false) {
                            FirstConversationView(startAt: retry)
                        }
                        .accessibilityIdentifier("learn.retry")
                    }
                    LearnLink(title: "Flashcards", detail: due > 0 ? "\(due) ready to review" : mine.isEmpty ? "Save a word in Family replies to get started" : "All caught up for now", symbol: "rectangle.stack", locked: false) {
                        FlashcardSessionView()
                    }
                    .accessibilityIdentifier("learn.flashcards")
                    LearnLink(title: "Quiz", detail: mine.count >= 4 ? "Meaning, recall and context questions" : "Try a quiz with everyday starter words", symbol: "checklist", locked: false) {
                        QuizView()
                    }
                    .accessibilityIdentifier("learn.quiz")
                    LearnLink(title: "Say it out loud", detail: "Pronunciation practice with on-device feedback", symbol: "mic", locked: !resolver.has(.pronunciationCoaching)) {
                        PronunciationListView()
                    }
                    .accessibilityIdentifier("learn.pronunciation")

                    SectionHeader(title: "Speaking practice", subtitle: "Start with words you recognise. Try one reply in your own words.")
                        .padding(.top, 8)
                    if AppConfiguration.apiBaseURL != nil && (AppConfiguration.storeEnabled || resolver.has(.conversationPractice) || resolver.has(.personalizedLessons)) {
                        onlinePractice(resolver)
                    } else {
                        Text("Try Family replies offline. Speaking feedback needs a supported speech model. Online tutoring and AI lessons are unavailable in this build.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }

                    SectionHeader(title: "Your progress").padding(.top, 8)
                    LearnLink(title: "Skills", detail: "Estimates from practice and a listening check", symbol: "chart.bar", locked: false) {
                        InsightsView()
                    }
                    .accessibilityIdentifier("learn.progress")
                    LearnLink(title: "Quick check", detail: "Optional listening and speaking practice", symbol: "gauge.with.dots.needle.33percent", locked: false) {
                        AssessmentView()
                    }
                    .accessibilityIdentifier("learn.check")
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Learn")
            .sheet(isPresented: $showPaywall) { PaywallView() }
        }
    }

    private func recommendation(due: Int) -> String {
        if due > 0 {
            return "Start with your due flashcards. Say each word before checking the answer."
        }
        let goals = services.preferences.preferences.goals
        if goals.contains(.pronunciation) {
            return "Try Say it out loud. Compare one familiar word with what your iPhone hears."
        }
        if goals.contains(.buildSentences) {
            return "Build a sentence in Family replies, then try again without looking."
        }
        if goals.contains(.understandUncommonWords) {
            return "Start with a quiz. Say what each word means before you look at the choices."
        }
        if goals.contains(.speakWithGrandparents) {
            return "Try the visit in Family replies. Practise telling a grandparent when you’ll come."
        }
        if goals.contains(.culturalConversations) {
            return "Try the dinner table in Family replies, then swap in a dish you eat at home."
        }
        return "Start with Family replies. Try answering a relative before you check the words."
    }

    @ViewBuilder
    private func onlinePractice(_ resolver: EntitlementResolver) -> some View {
        gated(.conversationPractice) {
            LearnLink(title: "Conversation practice", detail: "Talk with an AI partner in everyday family situations", symbol: "bubble.left.and.bubble.right", locked: !resolver.has(.conversationPractice)) {
                ConversationScenarioList()
            }
        }
        gated(.personalizedLessons) {
            LearnLink(title: "Today's lesson", detail: "Practise with starter words or share selected vocabulary", symbol: "sparkles", locked: !resolver.has(.personalizedLessons)) {
                LessonView()
            }
        }
    }

    /// Locked Premium items open the paywall instead of navigating.
    @ViewBuilder
    private func gated<Content: View>(_ feature: Feature, @ViewBuilder content: () -> Content) -> some View {
        if services.subscriptions.resolver.has(feature) {
            content()
        } else if AppConfiguration.storeEnabled {
            Button { showPaywall = true } label: {
                LearnRow(title: feature == .conversationPractice ? "Conversation practice" : "Today's lesson",
                         detail: "Premium", symbol: feature == .conversationPractice ? "bubble.left.and.bubble.right" : "sparkles", locked: true)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct LearnLink<Destination: View>: View {
    let title: String
    let detail: String
    let symbol: String
    let locked: Bool
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            LearnRow(title: title, detail: detail, symbol: symbol, locked: locked)
        }
        .buttonStyle(.plain)
    }
}

private struct LearnRow: View {
    let title: String
    let detail: String
    let symbol: String
    let locked: Bool

    var body: some View {
        Card(padding: 16) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: locked ? "lock.fill" : "chevron.right")
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(locked ? "Premium feature" : "")
    }
}
