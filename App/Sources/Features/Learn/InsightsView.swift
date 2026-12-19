import Charts
import LanguifyKit
import SwiftData
import SwiftUI

/// Skill profile. Estimates (from everyday practice) and measured results
/// (from the optional assessment) are always shown separately.
struct InsightsView: View {
    @Environment(AppServices.self) private var services
    @Query private var entries: [VocabularyEntry]
    @Query private var reviews: [ReviewRecord]

    var body: some View {
        let profile = services.preferences.profile
        let language = services.preferences.language
        let mine = entries.filter { $0.languageCode == language.rawValue }
        let reviewCount = reviews.filter { $0.entry?.languageCode == language.rawValue }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card {
                    SectionHeader(title: "Skills", subtitle: "Bars estimate your skills from self-ratings and practice. The diamond shows listening answers from your Quick check. Speech recognition can mishear you.")
                    Chart {
                        ForEach(SkillDimension.allCases) { dimension in
                            let score = profile.score(dimension)
                            let measured = dimension == .listening ? score.verified : nil
                            BarMark(x: .value("Estimate", score.estimated), y: .value("Skill", dimension.label))
                                .foregroundStyle(.tint.opacity(0.7))
                                .accessibilityLabel(dimension.label)
                                .accessibilityValue("Estimated \(Int(score.estimated)) of 100\(measured.map { ", measured \(Int($0))" } ?? "")")
                            if let verified = measured {
                                PointMark(x: .value("Measured", verified), y: .value("Skill", dimension.label))
                                    .symbol(.diamond)
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                    .chartXScale(domain: 0...100)
                    .frame(height: 260)
                    HStack {
                        EstimateLabel()
                        Spacer()
                        Text("\(profile.scores.values.map(\.evidenceCount).reduce(0, +)) skill updates")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 12) {
                    StatCard(value: "\(mine.count)", label: "Words saved")
                    StatCard(value: "\(mine.filter { $0.status == .mastered }.count)", label: "Mastered")
                    StatCard(value: "\(reviewCount)", label: "Reviews")
                }

                if !services.preferences.replies.isEmpty {
                    Card {
                        SectionHeader(title: "\(language.displayName) replies", subtitle: "Your own check after trying a reply from memory.")
                        LabeledContent("On my own", value: "\(services.preferences.replies.values.filter { $0 == .onMyOwn }.count)")
                        LabeledContent("Try again", value: "\(services.preferences.replies.values.filter { $0 == .withHelp }.count)")
                    }
                }
                Card {
                    SectionHeader(title: "Focus next")
                    ForEach(profile.focusAreas.prefix(2)) { dimension in
                        Label("\(dimension.label): \(advice(dimension))", systemImage: "arrow.forward.circle")
                            .font(.subheadline)
                    }
                }
            }
            .padding()
        }
        .navigationTitle("Progress")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func advice(_ d: SkillDimension) -> String {
        switch d {
        case .listening: "keep asking about unfamiliar words during conversations"
        case .speaking: "try a conversation practice scenario"
        case .vocabulary: "review your flashcards daily"
        case .pronunciation: "say your saved words out loud"
        case .sentenceConstruction: "answer in full sentences in practice"
        case .grammar: "take a lesson focused on sentence patterns"
        }
    }
}

private struct StatCard: View {
    let value: String
    let label: String
    var body: some View {
        Card(padding: 14) {
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Only the listening quiz is scored. Speech transcription is a practice aid.
/// Reading ability is never assumed from either.
struct AssessmentView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .intro
    @State private var listeningQuestions: [QuizQuestion] = []
    @State private var speakingWords: [StarterWords.Word] = []
    @State private var index = 0
    @State private var listeningCorrect = 0
    @State private var attempted = 0
    @State private var revealWord = false
    @State private var heardText: String?
    @State private var played = false
    @State private var picked: Int?
    @State private var recorder: UtteranceRecorder?

    enum Phase { case intro, listening, speaking, done }

    var body: some View {
        let language = services.preferences.language
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch phase {
                case .intro:
                    Text("Try five everyday words").font(.largeTitle.bold())
                    if services.delivery.hasVoice(for: language) {
                        Text("Listen and choose meanings, then practise saying the words. Only the listening quiz is scored.")
                    } else {
                        Text("Try saying each word from memory, then reveal an example. This speaking practice is unscored.")
                        Label("This iPhone has no \(language.displayName) voice, so the listening part is skipped.", systemImage: "info.circle")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Begin") { begin() }.primaryAction()

                case .listening:
                    let q = listeningQuestions[index]
                    Text("Listening \(index + 1) of \(listeningQuestions.count)").font(.caption).foregroundStyle(.secondary)
                    Button {
                        services.delivery.pronounce(q.audioText ?? "", language: language)
                        played = true
                    } label: {
                        Label("Play word", systemImage: "speaker.wave.2.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                        Button {
                            guard picked == nil else { return }
                            picked = i
                            if i == q.correctIndex { listeningCorrect += 1 }
                        } label: {
                            HStack {
                                Text(option)
                                Spacer()
                                if picked != nil, i == q.correctIndex { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                            }
                            .padding(14)
                            .background(.background.secondary, in: .rect(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .disabled(!played)
                    }
                    if picked != nil {
                        Button("Next") { nextListening() }.primaryAction()
                    }

                case .speaking:
                    let word = speakingWords[index]
                    Text("Speaking \(index + 1) of \(speakingWords.count)").font(.caption).foregroundStyle(.secondary)
                    Text("How do you say \u{201C}\(word.english)\u{201D}?").font(.title2.weight(.semibold))
                    if revealWord {
                        if let heardText { LabeledContent("Your iPhone heard", value: heardText) }
                        Card {
                            SectionHeader(title: "One way to say it")
                            PhraseView(nativeScript: word.nativeScript, transliteration: word.transliteration, english: word.english) {
                                services.delivery.pronounce(word.nativeScript, language: language)
                            }
                        }
                        Button("Next") { nextSpeaking() }.primaryAction()
                    } else if let recorder {
                        RecordButton(recorder: recorder) { heard in
                            guard let text = heard?.text.nilIfBlank else { return }
                            attempted += 1
                            heardText = text
                            revealWord = true
                        }
                        Button("Show an example") { revealWord = true }
                            .buttonStyle(.bordered)
                            .disabled(recorder.state != .idle)
                    }

                case .done:
                    Text("Done").font(.largeTitle.bold())
                    if !listeningQuestions.isEmpty {
                        LabeledContent("Listening", value: "\(listeningCorrect) of \(listeningQuestions.count)")
                    }
                    LabeledContent("Words you tried", value: "\(attempted) of \(speakingWords.count)")
                    Text("Your iPhone compares speech with text. It can miss regional pronunciations and different ways of saying the same thing.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Close") { dismiss() }.primaryAction()
                }
            }
            .padding()
        }
        .navigationTitle("Quick Check")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if recorder == nil { recorder = UtteranceRecorder(services: services) } }
        .onDisappear { recorder?.cancel() }
    }

    private func begin() {
        let language = services.preferences.language
        let words = StarterWords.words(for: language)
        speakingWords = Array(words.shuffled().prefix(5))
        if services.delivery.hasVoice(for: language) {
            let cards = StarterWords.cards(for: language)
            var rng = SystemRandomNumberGenerator()
            listeningQuestions = cards.shuffled(using: &rng).prefix(5).compactMap {
                QuizGenerator().makeQuestion(type: .listening, card: $0, pool: cards, rng: &rng)
            }
        }
        index = 0
        phase = listeningQuestions.isEmpty ? .speaking : .listening
    }

    private func nextListening() {
        picked = nil
        played = false
        if index + 1 < listeningQuestions.count {
            index += 1
        } else {
            services.preferences.profile.recordAssessment(.listening, result: Double(listeningCorrect) / Double(listeningQuestions.count) * 100, at: Date())
            index = 0
            phase = .speaking
        }
    }

    private func nextSpeaking() {
        heardText = nil
        revealWord = false
        if index + 1 < speakingWords.count {
            index += 1
        } else {
            phase = .done
        }
    }
}
