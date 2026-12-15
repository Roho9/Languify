import LanguifyKit
import SwiftUI

struct ConversationScenario: Hashable, Identifiable {
    let id: String
    let title: String
    let symbol: String
    let prompt: String

    static let all: [ConversationScenario] = [
        .init(id: "introductions", title: "Introducing yourself", symbol: "person.wave.2", prompt: "Meeting a relative for the first time and explaining where you live and what you enjoy doing"),
        .init(id: "parents", title: "Talking with your parents", symbol: "figure.2.and.child.holdinghands", prompt: "A parent asks the learner how their day went and what they ate"),
        .init(id: "grandparents", title: "Calling your grandparents", symbol: "phone", prompt: "A grandparent on a phone call asks about the learner's health, studies and when they will visit"),
        .init(id: "gathering", title: "Family gathering", symbol: "person.3", prompt: "An aunt or uncle at a family function asks what the learner is doing these days"),
        .init(id: "food", title: "Ordering food", symbol: "fork.knife", prompt: "Ordering at a small restaurant or tea shop in the home town"),
        .init(id: "day", title: "Describing your day", symbol: "sun.max", prompt: "Telling a family member what the learner did today, in order"),
        .init(id: "school", title: "School or work", symbol: "briefcase", prompt: "Explaining what the learner studies or works on to a relative who is curious"),
        .init(id: "opinion", title: "Sharing an opinion", symbol: "bubble.left.and.exclamationmark.bubble.right", prompt: "A family member asks what the learner thinks about a film they all watched"),
        .init(id: "festival", title: "Festivals and traditions", symbol: "sparkles", prompt: "Talking about preparations for a festival like Pongal or Onam"),
    ]
}

struct ConversationScenarioList: View {
    var body: some View {
        List(ConversationScenario.all) { scenario in
            NavigationLink(value: scenario) {
                Label(scenario.title, systemImage: scenario.symbol)
            }
        }
        .navigationTitle("Conversation")
        .navigationDestination(for: ConversationScenario.self) { ConversationPracticeView(scenario: $0) }
    }
}

/// Spoken conversation with the AI tutor. The learner's speech is transcribed
/// on device; only the text goes to the tutor.
struct ConversationPracticeView: View {
    let scenario: ConversationScenario
    @Environment(AppServices.self) private var services
    @State private var messages: [TutorMessage] = []
    @State private var feedback: [UUID: TutorTurnResponse] = [:]
    @State private var recorder: UtteranceRecorder?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pending: Task<Void, Never>?
    @State private var error: String?
    @State private var typed = ""
    @State private var readAloud = false

    var body: some View {
        let language = services.preferences.language
        Group {
            if messages.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if pending != nil {
                            ProgressView("Starting conversation…")
                        } else {
                            PracticeDisclosure(
                                title: "Start in \(language.displayName)",
                                detail: "Share this scenario and your self-ratings with the AI tutor. Each time you tap Send, it also receives your reply and up to six recent messages from this practice. Review any transcript before sending.",
                                actionTitle: "Share and begin"
                            ) { send("") }
                            if let error { Text(error) }
                        }
                    }
                    .padding()
                }
            } else {
                history(language)
                    .safeAreaInset(edge: .bottom) { composer(language) }
            }
        }
        .navigationTitle(scenario.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if recorder == nil { recorder = UtteranceRecorder(services: services) }
        }
        .onChange(of: services.preferences.privacyRevision) { reset() }
        .onDisappear { reset() }
    }

    private func history(_ language: HeritageLanguage) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if services.delivery.hasVoice(for: language) {
                        Toggle("Read replies aloud when answer settings allow", isOn: $readAloud)
                            .font(.footnote)
                            .onChange(of: readAloud) { if !readAloud { services.delivery.stop() } }
                    }
                    ForEach(messages) { message in
                        MessageBubble(message: message, feedback: feedback[message.id], language: language)
                            .id(message.id)
                    }
                    if pending != nil { ProgressView("Waiting for a reply…") }
                }
                .padding()
            }
            .onChange(of: messages.last?.id) { _, id in
                if let id {
                    withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(id, anchor: .bottom) }
                }
            }
        }
    }

    private func composer(_ language: HeritageLanguage) -> some View {
        VStack(spacing: 8) {
            if let error { Text(error).font(.footnote) }
            if let recorder, typed.nilIfBlank == nil {
                RecordButton(recorder: recorder) { heard in
                    if let heard { typed = heard.text }
                }
                .disabled(pending != nil)
            }
            if typed.utf16.count > PracticeRequests.textLimit {
                Text("Shorten your reply before sending.").font(.footnote)
            }
            HStack {
                TextField("Type or review your reply", text: $typed, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .disabled(pending != nil || recorder?.state != .idle)
                Button("Send") {
                    if let text = typed.nilIfBlank { send(text) }
                }
                .disabled(typed.nilIfBlank == nil || typed.utf16.count > PracticeRequests.textLimit || pending != nil || recorder?.state != .idle)
            }
        }
        .padding()
        .background(.bar)
    }

    private func reset() {
        pending?.cancel()
        pending = nil
        messages.removeAll()
        feedback.removeAll()
        typed = ""
        readAloud = false
        error = nil
        recorder?.cancel()
        services.delivery.stop()
    }

    private func send(_ utterance: String) {
        let preferences = services.preferences
        let revision = preferences.privacyRevision
        guard pending == nil, services.subscriptions.resolver.has(.conversationPractice),
              let request = PracticeRequests.tutor(
                preferences: preferences.preferences, scenario: scenario.prompt, messages: messages, text: utterance
              ) else { return }
        error = nil
        pending = Task {
            defer { if !Task.isCancelled { pending = nil } }
            guard !Task.isCancelled, revision == preferences.privacyRevision else { return }
            do {
                let response = try await services.api.tutorTurn(request)
                guard !Task.isCancelled, revision == preferences.privacyRevision else { return }
                let reply = TutorMessage(role: .tutor, transliteration: response.reply.transliteration, nativeScript: response.reply.nativeScript, english: response.reply.english)
                if !utterance.isEmpty {
                    let message = TutorMessage(role: .learner, transliteration: utterance)
                    messages.append(message)
                    feedback[message.id] = response
                    preferences.profile.record(.tutorTurn(fluency: response.assessment.fluency, grammar: response.assessment.grammar, completeSentence: response.assessment.completeSentence))
                    typed = ""
                }
                messages.append(reply)
                preferences.ledger.record(.tutorTurn, at: Date())
                if readAloud {
                    services.delivery.pronounceAutomatically(reply.nativeScript.isEmpty ? reply.transliteration : reply.nativeScript, language: request.language)
                }
            } catch {
                guard !Task.isCancelled, revision == preferences.privacyRevision else { return }
                self.error = (error as? APIError)?.userMessage ?? "The tutor didn't respond. Try again."
            }
        }
    }
}

private struct MessageBubble: View {
    let message: TutorMessage
    let feedback: TutorTurnResponse?
    let language: HeritageLanguage
    @Environment(AppServices.self) private var services

    var body: some View {
        let isTutor = message.role == .tutor
        VStack(alignment: isTutor ? .leading : .trailing, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                if isTutor {
                    PhraseView(nativeScript: message.nativeScript, transliteration: message.transliteration, english: message.english, size: .compact) {
                        services.delivery.pronounce(message.nativeScript.isEmpty ? message.transliteration : message.nativeScript, language: language)
                    }
                } else {
                    Text(message.transliteration)
                }
            }
            .padding(12)
            .background(isTutor ? AnyShapeStyle(.background.secondary) : AnyShapeStyle(.tint.opacity(0.18)), in: .rect(cornerRadius: 18))

            if let feedback {
                if let correction = feedback.correction {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("More natural", systemImage: "wand.and.stars").font(.caption.weight(.semibold))
                        Text(correction.natural.transliteration).font(.subheadline.weight(.medium))
                        Text(correction.explanation).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(.yellow.opacity(0.12), in: .rect(cornerRadius: 14))
                }
                Text(feedback.encouragement).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: isTutor ? .leading : .trailing)
    }
}
