import LanguifyKit
import SwiftUI

/// A short AI lesson. The learner previews the exact words and meanings
/// before sending. Neither saved context nor practice attempts leave here.
struct LessonView: View {
    @Environment(AppServices.self) private var services
    @State private var lesson: Lesson?
    @State private var error: String?
    @State private var pending: Task<Void, Never>?
    @State private var recorder: UtteranceRecorder?
    @State private var attempts: [Int: String] = [:]
    @State private var activeStep: Int?
    @State private var useSavedWords = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if pending != nil {
                    ProgressView("Building your lesson…").frame(maxWidth: .infinity).padding(.top, 60)
                } else if let lesson {
                    Text(lesson.title).font(.largeTitle.bold())
                    Text(lesson.goal).foregroundStyle(.secondary)
                    ForEach(Array(lesson.steps.enumerated()), id: \.offset) { i, step in
                        exercise(step, index: i)
                    }
                } else {
                    preview
                    if let error { Text(error) }
                }
            }
            .padding()
        }
        .navigationTitle("Lesson")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if recorder == nil { recorder = UtteranceRecorder(services: services) } }
        .onChange(of: services.preferences.privacyRevision) { reset() }
        .onDisappear { reset() }
    }

    @ViewBuilder private var preview: some View {
        let prefs = services.preferences.preferences
        let language = prefs.language
        let focus = services.preferences.profile.focusAreas.first(where: { $0 != .listening }) ?? .speaking
        let saved = services.repository.entries(language: language).map(\.studyCard)
        let cards = !useSavedWords || saved.isEmpty ? StarterWords.cards(for: language) : saved
        if !saved.isEmpty {
            Toggle("Use words from my journal", isOn: $useSavedWords)
        }
        let request = PracticeRequests.lesson(preferences: prefs, focus: focus, cards: cards)
        if let request {
            Card {
                SectionHeader(title: "Words to share")
                ForEach(Array(request.words.enumerated()), id: \.offset) { _, word in
                    LabeledContent(word.transliteration, value: word.english)
                }
            }
        }
        if request == nil && prefs.cloudProcessingConsent {
            Text("These entries are too long for a lesson. Try switching to starter words.")
        } else {
            PracticeDisclosure(
                title: "Practise \(focus.label.lowercased())",
                detail: "Share the words and meanings above, your language, focus and self-ratings to create a lesson. Saved sentences and your practice attempts stay out of this request.",
                actionTitle: "Share and create lesson"
            ) {
                if let request { load(request) }
            }
        }
    }

    private func exercise(_ step: LessonStep, index: Int) -> some View {
        let language = services.preferences.language
        return Card {
            Text("Step \(index + 1)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(step.prompt).font(.headline)
            if let model = step.model {
                PhraseView(nativeScript: model.nativeScript, transliteration: model.transliteration, english: model.english) {
                    services.delivery.pronounce(model.nativeScript.isEmpty ? model.transliteration : model.nativeScript, language: language)
                }
            }
            if let tip = step.tip { NoteRow(symbol: "lightbulb", text: tip) }
            if step.kind != .explain, let recorder {
                if activeStep == index {
                    RecordButton(recorder: recorder) { heard in
                        guard let heard else { return }
                        attempts[index] = heard.text
                        activeStep = nil
                        if step.kind == .listenAndRepeat, let model = step.model {
                            let score = PronunciationScorer().score(target: model.transliteration, heard: heard.text, language: language, nativeScript: model.nativeScript)
                            services.preferences.profile.record(.pronunciationAttempt(similarity: score.similarity))
                        }
                    }
                } else {
                    Button("Practise step \(index + 1)") { activeStep = index }
                        .buttonStyle(.bordered)
                        .disabled(recorder.state != .idle)
                }
                if let attempt = attempts[index] {
                    LabeledContent("Your iPhone heard", value: attempt).font(.subheadline)
                }
            }
        }
    }

    private func reset() {
        pending?.cancel()
        pending = nil
        lesson = nil
        attempts.removeAll()
        activeStep = nil
        error = nil
        recorder?.cancel()
    }

    private func load(_ request: LessonRequest) {
        let preferences = services.preferences
        let revision = preferences.privacyRevision
        guard preferences.preferences.cloudProcessingConsent, request.language == preferences.language,
              pending == nil, services.subscriptions.resolver.has(.personalizedLessons) else { return }
        error = nil
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            guard !Task.isCancelled, preferences.privacyRevision == revision else { return }
            do {
                let response = try await services.api.lesson(request)
                guard !Task.isCancelled, preferences.privacyRevision == revision else { return }
                lesson = response
                preferences.ledger.record(.lessonGeneration, at: Date())
            } catch {
                guard !Task.isCancelled, preferences.privacyRevision == revision else { return }
                self.error = (error as? APIError)?.userMessage ?? "Couldn't build a lesson right now."
            }
        }
    }
}
