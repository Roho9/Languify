import LanguifyKit
import SwiftUI

/// Short family exchanges that work before microphone, network or account
/// setup. The displayed question is a written example, never a live result.
struct FirstConversationView: View {
    @Environment(AppServices.self) private var services
    @State private var index: Int
    @State private var listenFirst = false

    init(startAt index: Int = 0) {
        _index = State(initialValue: index)
    }

    var body: some View {
        let language = services.preferences.language
        let examples = ReplyPractice.examples(in: language)
        ScrollView {
            if examples.indices.contains(index) {
                VStack(alignment: .leading, spacing: 14) {
                    if services.delivery.hasVoice(for: language) {
                        Toggle("Listen before reading", isOn: $listenFirst)
                            .accessibilityIdentifier("reply.listenFirst")
                    }
                    ReplyExerciseView(example: examples[index], language: language, listenFirst: listenFirst) {
                        Button(index + 1 == examples.count ? "Start again" : "Next conversation") {
                            index = (index + 1) % examples.count
                        }
                        .primaryAction()
                        .accessibilityIdentifier("reply.next")
                    }
                    .id(examples[index].question)
                }
                .padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(examples.indices, id: \.self) { i in
                        let scene = examples[i].scene
                        let mark = services.preferences.replies[scene]
                        Button {
                            index = i
                        } label: {
                            Label(scene, systemImage: mark == .onMyOwn ? "checkmark.circle" : mark == .withHelp ? "arrow.clockwise" : "bubble.left")
                        }
                    }
                } label: {
                    Label("Choose a conversation", systemImage: "list.bullet")
                }
            }
        }
        .onChange(of: index) { services.delivery.stop() }
        .onDisappear { services.delivery.stop() }
        .id(index)
        .navigationTitle("Family replies")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReplyExerciseView<Next: View>: View {
    let example: ReplyPractice
    let language: HeritageLanguage
    let listenFirst: Bool
    @State private var showedQuestion = false
    @State private var recalled = false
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
            SectionHeader(title: example.scene, subtitle: "An offline example in \(language.displayName). This exercise uses no microphone.")
            Card {
                Label("A relative asks", systemImage: "bubble.left").font(.subheadline.weight(.medium))
                if listenFirst && !showedQuestion && puzzle == nil {
                    Text("Listen once. What would you say back?").font(.headline)
                    Button("Play question", systemImage: "speaker.wave.2.fill") {
                        services.delivery.pronounce(example.question.nativeScript, language: language)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    Button("Show the words") { showedQuestion = true }
                        .frame(minHeight: 44)
                } else {
                    PhraseView(nativeScript: example.question.nativeScript, transliteration: example.question.transliteration, english: "", size: .large, onPlay: playback(example.question))
                }
            }
            if let puzzle {
                meaning
                if revealed {
                    answer(puzzle)
                    next()
                } else {
                    buildReply(puzzle)
                }
            } else if !listenFirst || showedQuestion {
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

    private func playback(_ phrase: LocalizedPhrase) -> (() -> Void)? {
        guard services.delivery.hasVoice(for: language) else { return nil }
        return { services.delivery.pronounce(phrase.nativeScript, language: language) }
    }

    private var meaning: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(example.question.english)
                .font(.title2.weight(.semibold))
                .accessibilityFocused($focus, equals: .meaning)
            PhraseView(nativeScript: example.focus.nativeScript, transliteration: example.focus.transliteration, english: example.focus.english, onPlay: playback(example.focus))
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
            if !recalled && state.isComplete && !state.matchesExample {
                LabeledContent("Your reply", value: state.answer)
                Text("Other word orders may work too. Compare yours with this example.").font(.subheadline)
            }
            if !recalled {
                PhraseView(nativeScript: example.reply.nativeScript, transliteration: example.reply.transliteration, english: example.reply.english, onPlay: playback(example.reply))
                Button("Hide the reply and try from memory") { recalled = true }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityIdentifier("reply.hide")
            } else {
                Text("Say it your way").font(.headline)
                Text(example.reply.english)
                Text("How did it feel? This is your own check. Nothing is recorded.").font(.subheadline)
                Button("I needed a hint") { rate(.withHelp) }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityIdentifier("reply.hint")
                Button("I could reply on my own") { rate(.onMyOwn) }
                    .buttonStyle(.bordered).controlSize(.large)
                    .accessibilityIdentifier("reply.independent")
            }
            if let confidence = services.preferences.replies[example.scene] {
                Label(confidence == .withHelp ? "Marked for another try" : "You replied on your own", systemImage: confidence == .withHelp ? "arrow.clockwise" : "checkmark.circle")
                    .font(.subheadline).accessibilityIdentifier("reply.confidence")
            }
            Button("Try again") {
                recalled = false
                puzzle?.reset()
                revealed = false
            }
            .buttonStyle(.bordered).controlSize(.large)
        }
    }

    private func rate(_ confidence: ReplyConfidence) {
        guard language == services.preferences.language else { return }
        services.preferences.rateReply(example.scene, confidence: confidence)
        recalled = false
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
