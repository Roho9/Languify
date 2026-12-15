import LanguifyKit
import SwiftUI

struct LiveRewindView: View {
    @Environment(AppServices.self) private var services
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showAskSheet = false
    @State private var askDraft = AskDraft()
    @State private var showPaywall = false
    @Namespace private var glass

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    sessionCard
                    if services.listening.state.isSessionActive {
                        questionControls
                    }
                    if services.rewind.isWorking {
                        ProcessingCard(stage: services.rewind.stage ?? "Working")
                    }
                    if let outcome = services.rewind.latestOutcome, !services.rewind.isWorking {
                        OutcomeView(outcome: outcome, onAsk: ask, onUpgrade: { showPaywall = true }, onRefine: { draft in
                            askDraft = draft
                            showAskSheet = true
                        })
                    }
                    if services.suggestions.isAnalyzing {
                        ProcessingCard(stage: "Finding words from the last window")
                    }
                    if !services.suggestions.pending.isEmpty {
                        SuggestionsCard()
                    }
                    recentAnswers
                    if !services.listening.state.isSessionActive {
                        SiriTipCard()
                        RecordingConsentNote()
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Live Rewind")
            .sheet(isPresented: $showAskSheet) {
                AskSheet(draft: askDraft) { query in
                    showAskSheet = false
                    ask(query)
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .task(id: services.preferences.language) {
                await services.speechModels.refresh(for: services.preferences.language)
            }
        }
        .id(services.rewind.sessionID)
        .onChange(of: services.rewind.sessionID) {
            showAskSheet = false
            askDraft = AskDraft()
        }
    }

    // MARK: Session

    private var sessionCard: some View {
        let listening = services.listening
        @Bindable var prefs = services.preferences
        return Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle(listening.state)).font(.title2.weight(.semibold))
                    Text(statusDetail(listening)).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if listening.state.isCapturing {
                    Image(systemName: "mic.fill")
                        .foregroundStyle(.orange)
                        .accessibilityLabel("Microphone on")
                }
            }
            if !reduceMotion {
                WaveformView(levels: listening.levels, isActive: listening.state.isCapturing)
                    .frame(height: 64)
                    .padding(.vertical, 4)
            }

            if listening.state.isSessionActive {
                // The buffer is not observable, so sample it once a second while visible.
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Gauge(value: min(listening.bufferedSeconds, listening.rewindSeconds), in: 0...listening.rewindSeconds) {
                        Text("Rewind buffer")
                    } currentValueLabel: {
                        Text("\(Int(listening.bufferedSeconds))s of \(Int(listening.rewindSeconds))s kept")
                    }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            Picker("Rewind window", selection: $prefs.preferences.rewindDuration) {
                ForEach(RewindDuration.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    if listening.state.isSessionActive {
                        if !listening.state.isCapturing {
                            Button { listening.resume() } label: { Label("Resume", systemImage: "play.fill") }
                                .secondaryAction()
                                .glassEffectID("pause", in: glass)
                        } else if listening.state.isCapturing {
                            Button { listening.pause() } label: { Label("Pause", systemImage: "pause.fill") }
                                .secondaryAction()
                                .glassEffectID("pause", in: glass)
                        }
                        Button(role: .destructive) {
                            Task { await listening.stop() }
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .primaryAction()
                        .tint(.red)
                        .glassEffectID("main", in: glass)
                        .accessibilityIdentifier("rewind.stop")
                    } else {
                        StartListeningButton(identifier: "rewind.start")
                            .glassEffectID("main", in: glass)
                    }
                }
            }
            if listening.state.isSessionActive, services.suggestions.isEnabled {
                Button("Stop and suggest words") {
                    Task { await listening.stop(suggestWords: true) }
                }
                .buttonStyle(.bordered)
                Text("Shares the final window as text for suggestions. Choose Stop above to discard it.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if services.audioSession.needsBluetoothConfirmation,
               prefs.preferences.responseMode == .adaptive || prefs.preferences.responseMode == .headphonesOnly {
                Text("Bluetooth speakers and headphones can look alike to iOS. Answers stay on screen until you confirm the output.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("I’m wearing \(services.audioSession.outputName)") {
                    services.audioSession.confirmHeadphones()
                }
                .buttonStyle(.bordered)
            }
            if let error = listening.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if AppConfiguration.apiBaseURL == nil {
                Text("This build supports local transcripts. AI explanations need a configured service.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !services.speechModels.isReady(for: services.preferences.language) {
                ModelMissingNote()
            }
        }
        .sensoryFeedback(.start, trigger: listening.state == .listening)
    }

    private var questionControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Ask about what you just heard")
            GlassEffectContainer(spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach([RewindQuestionKind.word, .sentence, .gist, .respond, .expression, .grammar], id: \.self) { kind in
                        Button {
                            ask(RewindQuery(question: question(for: kind), kind: kind))
                        } label: {
                            Label(kind.label, systemImage: kind.symbolName)
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.glass)
                        .disabled(services.rewind.isWorking)
                        .accessibilityIdentifier("rewind.ask.\(kind.rawValue)")
                    }
                }
            }
            Button {
                askDraft = AskDraft()
                showAskSheet = true
            } label: {
                Label("Ask something else\u{2026}", systemImage: "text.bubble")
            }
            .buttonStyle(.borderless)
            .disabled(services.rewind.isWorking)
        }
    }

    @ViewBuilder
    private var recentAnswers: some View {
        let answers = services.rewind.recentAnswers
        if !answers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "This session", subtitle: "Cleared when you stop. Saved words stay in your journal.")
                ForEach(answers) { answer in
                    NavigationLink {
                        ExplanationDetailView(answer: answer)
                    } label: {
                        CompactAnswerRow(answer: answer)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Actions

    private func ask(_ query: RewindQuery) {
        var query = query
        query.askedAt = ProcessInfo.processInfo.systemUptime
        if query.sessionID == nil { query.sessionID = services.rewind.sessionID }
        Task {
            _ = await services.rewind.ask(query)
        }
    }

    private func question(for kind: RewindQuestionKind) -> String {
        kind == .respond ? "How would I respond in \(services.preferences.language.displayName)?" : kind.defaultQuestion
    }

    private func statusTitle(_ state: ListeningSessionState) -> String {
        switch state {
        case .idle: "Not listening"
        case .requestingPermission: "Waiting for permission"
        case .starting: "Starting\u{2026}"
        case .listening: "Listening"
        case .processing: "Listening \u{00B7} thinking"
        case .paused: "Paused"
        case .interrupted: "Microphone in use by iOS"
        case .failed: "Couldn't start"
        case .stopping: "Stopping\u{2026}"
        }
    }

    private func statusDetail(_ listening: ListeningSessionManager) -> String {
        let route = "Mic: \(services.audioSession.inputName) \u{00B7} Answers: \(services.audioSession.outputName)"
        switch listening.state {
        case .idle, .failed: return "Start a session before a conversation. Only the last \(services.preferences.preferences.rewindDuration.label) are kept."
        case .interrupted: return "Recording is interrupted. You can ask about earlier speech or tap Resume when ready."
        default: return route
        }
    }
}

struct AskDraft: Equatable {
    var question = ""
    var soundsLike = ""
    var context = ""
    var reuse: RewindQuery?
}

private struct ProcessingCard: View {
    let stage: String
    var body: some View {
        Card {
            HStack(spacing: 12) {
                ProgressView()
                Text(stage).font(.headline)
                Spacer()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ModelMissingNote: View {
    @Environment(AppServices.self) private var services
    var body: some View {
        let language = services.preferences.language
        VStack(alignment: .leading, spacing: 8) {
            Label("Live Rewind needs on-device \(language.displayName) recognition. English is optional.", systemImage: "arrow.down.circle")
                .font(.footnote)
            ForEach(services.speechModels.requiredLocales(for: language), id: \.self) { ModelStatusRow(localeIdentifier: $0) }
            NavigationLink("Practise a family reply offline") { FirstConversationView() }
                .buttonStyle(.bordered)
        }
        .foregroundStyle(.secondary)
    }
}

private struct SiriTipCard: View {
    var body: some View {
        Card {
            Label("Try a Shortcut", systemImage: "mic.badge.plus")
                .font(.headline)
            Text("After you start listening here, try asking Siri, “Ask Languify what that word meant.” You may need to unlock your phone. Siri can interrupt the mic.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text("Only Spoken mode lets Siri read an answer aloud. Otherwise, open Rewind for the result. You can always tap a question in the app.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct CompactAnswerRow: View {
    let answer: RewindAnswer
    var body: some View {
        Card(padding: 14) {
            HStack(alignment: .top) {
                Image(systemName: answer.query.kind.symbolName).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(answer.query.question).font(.caption).foregroundStyle(.secondary)
                    Text(answer.explanation.spokenSummary).font(.subheadline).lineLimit(3)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
    }
}

/// Home and Rewind share the same one-session participant notice.
struct StartListeningButton: View {
    let identifier: String
    @Environment(AppServices.self) private var services
    @State private var confirming = false

    var body: some View {
        let listening = services.listening
        Button {
            confirming = true
        } label: {
            Label("Start Listening", systemImage: "waveform")
        }
        .primaryAction()
        .disabled(listening.state == .requestingPermission || listening.state == .starting)
        .accessibilityIdentifier(identifier)
        .alert("Does everyone agree?", isPresented: $confirming) {
            Button("Everyone agrees. Start listening") {
                Task {
                    await listening.startAfterParticipantConsent()
                    if listening.state.isCapturing || listening.lastError != nil { services.selectedTab = .rewind }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(notice)
        }
    }

    private var notice: String {
        let prefs = services.preferences.preferences
        var notice = "Tell everyone before you start. Languify records up to \(prefs.rewindDuration.label) at a time in memory and transcribes on this iPhone. It may keep listening when locked. Stop if anyone withdraws."
        if prefs.cloudProcessingConsent {
            notice += " Explain that questions share recent text with Languify and its AI provider."
            if services.suggestions.isEnabled {
                notice += " Stop and suggest words shares text from the final window."
            }
        }
        notice += " Saved words can include a sentence."
        if prefs.autoSaveVocabulary { notice += " Automatic saving is on." }
        if services.usesCloudStore { notice += " Saved text can sync to iCloud." }
        return notice
    }
}
