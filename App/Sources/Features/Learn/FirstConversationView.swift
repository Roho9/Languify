import LanguifyKit
import SwiftUI

/// Short family exchanges that work before microphone, network or account
/// setup. The displayed question is a written example, never a live result.
struct FirstConversationView: View {
    @Environment(AppServices.self) private var services
    @State private var index = 0

    var body: some View {
        let language = services.preferences.language
        let examples = ReplyPractice.examples(in: language)
        ScrollView {
            if examples.indices.contains(index) {
                ReplyExerciseView(example: examples[index], language: language) {
                    Button(index + 1 == examples.count ? "Start again" : "Next conversation") {
                        index = (index + 1) % examples.count
                    }
                    .primaryAction()
                    .accessibilityIdentifier("reply.next")
                }
                .id(examples[index].question)
                .padding()
            }
        }
        .id(index)
        .navigationTitle("Family replies")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReplyExerciseView<Next: View>: View {
    let example: ReplyPractice
    let language: HeritageLanguage
    @ViewBuilder let next: () -> Next
    @Environment(AppServices.self) private var services
    @State private var puzzle: SentenceTiles?
    @State private var revealed = false
    @State private var saved = false
    @State private var saveFailed = false
    @State private var checked = false
    @AccessibilityFocusState private var focus: Focus?

    enum Focus { case meaning, answer }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(title: example.scene, subtitle: "An offline example in \(language.displayName). The microphone stays off for this exercise.")
            Card {
                Label("A relative asks", systemImage: "bubble.left").font(.subheadline.weight(.medium))
                PhraseView(nativeScript: example.question.nativeScript, transliteration: example.question.transliteration, english: "", size: .large)
            }
            if let puzzle {
                meaning
                if revealed {
                    answer(puzzle)
                    next()
                } else {
                    buildReply(puzzle)
                }
            } else {
                Button("What does “\(example.focus.transliteration)” mean?") {
                    var rng = SystemRandomNumberGenerator()
                    puzzle = SentenceTiles(example.reply.transliteration, using: &rng)
                    focus = .meaning
                }
                .primaryAction()
                .accessibilityIdentifier("reply.explain")
            }
        }
    }

    private var meaning: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(example.question.english)
                .font(.title2.weight(.semibold))
                .accessibilityFocused($focus, equals: .meaning)
            PhraseView(nativeScript: example.focus.nativeScript, transliteration: example.focus.transliteration, english: example.focus.english)
            Text(example.note).foregroundStyle(.secondary)
            if saved {
                Label("Saved to Vocabulary", systemImage: "checkmark.circle")
                    .accessibilityIdentifier("reply.saved")
            } else {
                Button { save() } label: {
                    Label("Save “\(example.focus.transliteration)”", systemImage: "bookmark")
                }
                .buttonStyle(.bordered).controlSize(.large)
                .accessibilityIdentifier("reply.save")
                if saveFailed { Text("Couldn’t save this word. Please try again.").font(.footnote) }
            }
            Divider()
        }
    }

    private func buildReply(_ state: SentenceTiles) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Try saying it first", subtitle: "Then tap the words in order to build a reply.")
            Text(example.reply.english).font(.title3.weight(.medium))
            Card {
                Text(state.selection.isEmpty ? "Your reply" : state.answer)
                    .foregroundStyle(state.selection.isEmpty ? .secondary : .primary)
                    .accessibilityIdentifier("reply.selection")
                if !state.selection.isEmpty {
                    Button("Undo last word", systemImage: "arrow.uturn.backward") { puzzle?.undo() }
                        .frame(minHeight: 44)
                }
            }
            ForEach(state.choices, id: \.self) { i in
                Button {
                    puzzle?.select(i)
                } label: {
                    HStack {
                        Text(state.words[i])
                        Spacer()
                        if state.selection.contains(i) {
                            Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 32)
                }
                .buttonStyle(.bordered)
                .disabled(state.selection.contains(i))
                .accessibilityIdentifier("reply.tile.\(i)")
            }
            Button(state.isComplete ? "Compare my reply" : "Show one way to reply") {
                if state.isComplete && !checked && services.preferences.preferences.hasCompletedOnboarding {
                    services.preferences.profile.record(.quizAnswered(dimension: .sentenceConstruction, correct: state.matchesExample))
                    checked = true
                }
                revealed = true
                focus = .answer
            }
            .secondaryAction()
            .accessibilityIdentifier("reply.compare")
        }
    }

    private func answer(_ state: SentenceTiles) -> some View {
        Card {
            Text(state.matchesExample ? "You matched the example" : "One way to reply")
                .font(.headline)
                .accessibilityFocused($focus, equals: .answer)
                .accessibilityIdentifier("reply.result")
            if state.isComplete && !state.matchesExample {
                LabeledContent("Your reply", value: state.answer)
                Text("Other word orders may work too. Compare yours with this example.").font(.subheadline)
            }
            PhraseView(nativeScript: example.reply.nativeScript, transliteration: example.reply.transliteration, english: example.reply.english)
            Text("Look away and try the whole reply out loud.").foregroundStyle(.secondary)
            Button("Try again") {
                puzzle?.reset()
                revealed = false
            }
            .buttonStyle(.bordered).controlSize(.large)
        }
    }

    private func save() {
        let word = example.focus
        let key = VocabularyKey.make(language: language, nativeScript: word.nativeScript, transliteration: word.transliteration)
        let repo = services.repository
        if repo.entry(key: key) != nil {
            saved = true
            return
        }
        let explanation = VocabularyExplanation(
            nativeScript: word.nativeScript, transliteration: word.transliteration,
            englishMeaning: word.english, contextualMeaning: example.note,
            pronunciationHint: "", example: example.reply
        )
        let question = example.question
        let sentence = HeardUtterance(nativeScript: question.nativeScript, transliteration: question.transliteration, englishNatural: question.english)
        saved = !repo.save([explanation], language: language, heard: sentence, fallbackContext: nil, source: .lesson).isEmpty
        saveFailed = !saved
    }
}
