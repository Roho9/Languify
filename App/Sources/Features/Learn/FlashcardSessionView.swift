import LanguifyKit
import SwiftData
import SwiftUI

/// Spaced-repetition review of saved words, scheduled with FSRS.
struct FlashcardSessionView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Query(sort: \VocabularyEntry.lastEncounteredAt, order: .reverse) private var entries: [VocabularyEntry]
    @State private var queue: [UUID] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var reviewed = 0
    @State private var loaded = false

    var body: some View {
        Group {
            if !loaded {
                ProgressView()
            } else if let entry = current {
                card(entry)
            } else {
                ContentUnavailableView {
                    Label(reviewed > 0 ? "Session complete" : "Nothing to review", systemImage: reviewed > 0 ? "checkmark.seal" : "rectangle.stack")
                } description: {
                    Text(reviewed > 0 ? "You completed \(reviewed) review\(reviewed == 1 ? "" : "s"). Your answers help schedule your next practice." : "New words from Live Rewind appear here. Words you know well are spaced further apart.")
                }
            }
        }
        .navigationTitle("Flashcards")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .onChange(of: services.preferences.language) {
            index = 0
            reviewed = 0
            revealed = false
            loaded = false
            load()
        }
    }

    private var current: VocabularyEntry? {
        guard index < queue.count else { return nil }
        return entries.first { $0.id == queue[index] }
    }

    private func load() {
        guard !loaded else { return }
        let language = services.preferences.language.rawValue
        let cards = entries.filter { $0.languageCode == language }.map(\.studyCard)
        queue = ReviewQueue.build(from: cards, now: Date()).map(\.id)
        loaded = true
    }

    private func card(_ entry: VocabularyEntry) -> some View {
        let prefs = services.preferences.preferences
        let display = !prefs.showNativeScript && prefs.scriptDisplay == .nativeScriptFirst ? ScriptDisplay.transliterationFirst : prefs.scriptDisplay
        return ScrollView {
            VStack(spacing: 20) {
                ProgressView(value: Double(index + 1), total: Double(queue.count))
                    .accessibilityLabel("Card \(index + 1) of \(queue.count)")
                Text(display == .englishFirst ? "How would you say this?" : "What does this mean?")
                    .font(.headline).foregroundStyle(.secondary)
                VStack(spacing: 16) {
                    if revealed {
                        PhraseView(nativeScript: entry.nativeScript, transliteration: entry.transliteration, english: entry.englishMeaning, size: .large) {
                            services.delivery.pronounce(entry.speakableText, language: entry.language)
                        }
                        if let sentence = entry.contextSentence {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(sentence).font(.subheadline)
                                if let translation = entry.contextTranslation { Text(translation).font(.subheadline).foregroundStyle(.secondary) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        NavigationLink {
                            PronunciationPracticeView(target: PracticeTarget(entry: entry))
                        } label: {
                            Label("Say it out loud", systemImage: "mic")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    } else {
                        Text(front(entry, display))
                            .font(.largeTitle.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                .padding(DesignTokens.pageInset)
                .frame(maxWidth: .infinity, minHeight: 220)
                .background(.background.secondary, in: .rect(cornerRadius: DesignTokens.surfaceRadius))
                .onTapGesture(perform: reveal)
                if revealed {
                    Text("How easily did you remember?").font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 230 : 134))], spacing: 12) {
                        ForEach(ReviewGrade.allCases) { grade in
                            Button { record(entry, grade) } label: {
                                Text(grade.label).frame(maxWidth: .infinity, minHeight: 36)
                            }
                            .buttonStyle(.glass)
                            .accessibilityIdentifier("grade.\(grade.label)")
                        }
                    }
                } else {
                    Button("Show answer", action: reveal)
                        .primaryAction()
                        .accessibilityIdentifier("flashcard.reveal")
                }
            }
            .padding()
        }
        .id(index)
        .sensoryFeedback(.selection, trigger: index)
    }

    private func reveal() {
        withAnimation(reduceMotion ? nil : .smooth) { revealed = true }
    }

    private func front(_ entry: VocabularyEntry, _ display: ScriptDisplay) -> String {
        switch display {
        case .englishFirst: entry.englishMeaning
        case .nativeScriptFirst: entry.nativeScript.isEmpty ? entry.transliteration : entry.nativeScript
        case .transliterationFirst: entry.transliteration.isEmpty ? entry.nativeScript : entry.transliteration
        }
    }

    private func record(_ entry: VocabularyEntry, _ grade: ReviewGrade) {
        services.repository.review(entry, grade: grade)
        guard services.repository.lastError == nil else { return }
        services.preferences.profile.record(.flashcardReviewed(grade))
        reviewed += 1
        if grade == .again { queue.append(entry.id) }
        revealed = false
        index += 1
    }
}
