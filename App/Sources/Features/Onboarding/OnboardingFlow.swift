import AVFoundation
import LanguifyKit
import SwiftUI

/// First-run setup for receptive bilinguals. No account is required.
/// The privacy model is explained before the microphone permission prompt.
struct OnboardingFlow: View {
    @Environment(AppServices.self) private var services
    @State private var step: Step = .welcome
    @State private var choseLanguage = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    enum Step: Int, CaseIterable {
        case welcome, language, abilities, goals, display, responses, privacy, setup
    }

    var body: some View {
        @Bindable var prefs = services.preferences
        VStack(spacing: 0) {
            if step != .welcome {
                let total = Step.allCases.count - 1
                HStack(spacing: 12) {
                    Text("Step \(step.rawValue) of \(total)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                    ProgressView(value: Double(step.rawValue), total: Double(total))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, DesignTokens.pageInset)
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
            ScrollView {
                Group {
                    switch step {
                    case .welcome: WelcomeStep()
                    case .language: LanguageStep(language: $prefs.preferences.language, choseLanguage: $choseLanguage)
                    case .abilities: AbilitiesStep(skills: $prefs.preferences.skills, rating: $prefs.preferences.selfRating)
                    case .goals: GoalsStep(goals: $prefs.preferences.goals)
                    case .display: DisplayStep(display: $prefs.preferences.scriptDisplay, showNative: $prefs.preferences.showNativeScript)
                    case .responses: ResponseStep(mode: $prefs.preferences.responseMode, duration: $prefs.preferences.rewindDuration)
                    case .privacy: PrivacyStep(cloudConsent: $prefs.preferences.cloudProcessingConsent)
                    case .setup: SetupStep()
                    }
                }
                .padding(DesignTokens.pageInset)
                .frame(maxWidth: DesignTokens.readingWidth)
                .frame(maxWidth: .infinity)
            }
            .id(step)
            .scrollBounceBehavior(.basedOnSize)
            footer
        }
        .animation(reduceMotion ? nil : .smooth, value: step)
    }

    private var footer: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if step != .welcome {
                Button("Back") { move(-1) }
                    .buttonStyle(.glass)
                    .controlSize(.large)
            }
            Button(step == .setup ? "Start using Languify" : step == .welcome ? "Get started" : "Continue") {
                if step == .setup {
                    services.preferences.completeOnboarding()
                } else {
                    move(1)
                }
            }
            .primaryAction()
            .disabled((step == .language && !choseLanguage) || (step == .goals && services.preferences.preferences.goals.isEmpty))
            .accessibilityIdentifier("onboarding.continue")
        }
        .padding(.horizontal, DesignTokens.pageInset)
        .padding(.vertical, 16)
    }

    private func move(_ delta: Int) {
        if let next = Step(rawValue: step.rawValue + delta) { step = next }
    }
}

private struct StepHeader: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.largeTitle.weight(.medium))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.body).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 12)
    }
}

private struct WelcomeStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(
                symbol: "bubble.left.and.text.bubble.right",
                title: "Find your reply.",
                subtitle: "You understand what they’re saying. When it’s your turn, you reach for English. Practise answering in a language you already know by ear."
            )
            VStack(alignment: .leading, spacing: 20) {
#if DEBUG
                if PilotSession.enabled {
                    Label("Meet your invited partner in Conversations on Home. Voice and private coaching are separate choices.", systemImage: "person.2")
                }
#endif
                Label("Choose from seven languages and try a conversation offline.", systemImage: "bubble.left.and.bubble.right")
                Label("Use Live Rewind with everyone’s permission to revisit a word you just heard.", systemImage: "waveform.badge.magnifyingglass")
                Label("Save words in context and practise saying them out loud.", systemImage: "character.book.closed")
            }
            .font(.body)
            .labelStyle(WelcomeLabel())
            Text("No account needed.").font(.footnote).foregroundStyle(.secondary)
        }
    }
}

private struct WelcomeLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            configuration.icon.font(.title3).foregroundStyle(.tint).frame(width: 30).accessibilityHidden(true)
            configuration.title
        }
    }
}

private struct LanguageStep: View {
    @State private var showExample = false
    @Binding var language: HeritageLanguage
    @Binding var choseLanguage: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(symbol: "globe", title: "What do you want to speak more often?", subtitle: "Pick a language you understand. Switch anytime and keep separate progress in each language.")
            VStack(spacing: 0) {
                ForEach(HeritageLanguage.menuOrder) { lang in
                    let selected = choseLanguage && language == lang
                    Button {
                        language = lang
                        choseLanguage = true
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(lang.displayName).font(.headline)
                                Text(lang.configuration.nativeName).font(.body).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title2)
                                .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(selected ? Color.accentColor.opacity(0.1) : Color.clear)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("language.\(lang.rawValue)")
                    if lang != HeritageLanguage.menuOrder.last { Divider().padding(.leading, 16) }
                }
            }
            .background(.background.secondary, in: .rect(cornerRadius: 20))
            .clipShape(.rect(cornerRadius: 20))
            if choseLanguage {
                Text(language.varietyNote).font(.subheadline).foregroundStyle(.secondary)
                Button { showExample = true } label: {
                    Label("Try a \(language.displayName) reply", systemImage: "text.bubble")
                }
                .secondaryAction()
                .accessibilityIdentifier("onboarding.example")
                Text("Try an exchange before continuing. No microphone or internet needed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showExample) {
            NavigationStack {
                FirstConversationView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showExample = false }
                                .accessibilityIdentifier("onboarding.example.done")
                        }
                    }
            }
        }
    }
}

struct AbilitiesStep: View {
    @Binding var skills: Set<SkillFocus>
    @Binding var rating: SelfRating

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(symbol: "ear.and.waveform", title: "How do you use the language today?", subtitle: "Select all that apply. Understanding it well and reading it are different skills, and that's normal.")
            ForEach(SkillFocus.allCases) { skill in
                Toggle(skill.label, isOn: Binding(
                    get: { skills.contains(skill) },
                    set: { if $0 { skills.insert(skill) } else { skills.remove(skill) } }
                ))
                .toggleStyle(.switch)
            }
            Divider()
            RatingRow(title: "Understanding", detail: "How much of a family conversation you follow", value: $rating.comprehension)
            RatingRow(title: "Speaking", detail: "How easily you can reply in the language", value: $rating.speaking)
            RatingRow(title: "Reading the script", detail: "Optional. Speaking practice never requires it", value: $rating.reading)
        }
    }
}

private struct RatingRow: View {
    let title: String
    let detail: String
    @Binding var value: Int
    private let labels = ["Very little", "Some", "About half", "Most", "Nearly all"]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(labels[value - 1]).foregroundStyle(.secondary)
            }
            Text(detail).font(.footnote).foregroundStyle(.secondary)
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }), in: 1...5, step: 1)
                .accessibilityValue(labels[value - 1])
                .accessibilityLabel(title)
        }
    }
}

private struct GoalsStep: View {
    @Binding var goals: Set<LearningGoal>

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepHeader(symbol: "target", title: "What would you like to do?", subtitle: "Languify shapes your practice around these.")
            ForEach(LearningGoal.allCases) { goal in
                let selected = goals.contains(goal)
                Button {
                    if selected { goals.remove(goal) } else { goals.insert(goal) }
                } label: {
                    HStack {
                        Text(goal.label)
                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }
                    .padding(16)
                    .background(.background.secondary, in: .rect(cornerRadius: 18))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

private struct DisplayStep: View {
    @Binding var display: ScriptDisplay
    @Binding var showNative: Bool
    @Environment(AppServices.self) private var services

    var body: some View {
        let config = services.preferences.language.configuration
        VStack(alignment: .leading, spacing: 20) {
            let language = services.preferences.language
            StepHeader(symbol: "textformat", title: "How should words look?", subtitle: config.isLatinScript
                ? "Choose whether to see the original \(language.displayName) spelling or its English meaning first."
                : "\(language.readingLabel) uses Latin letters to help you speak before you can read \(config.scriptName).")
            WordDisplayOptions(language: language, display: $display, showNative: $showNative)
                .pickerStyle(.inline)
            Card {
                Text("Preview").font(.caption).foregroundStyle(.secondary)
                PhraseView(nativeScript: config.sampleGreetingNative, transliteration: config.sampleGreetingTransliteration, english: "hello")
            }
        }
    }
}

private struct ResponseStep: View {
    @Binding var mode: ResponseMode
    @Binding var duration: RewindDuration

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(symbol: "airpods.pro", title: "How should Languify answer?", subtitle: "Choose how Live Rewind delivers answers. For Bluetooth audio, confirm your headphones in Rewind first.")
            ForEach(ResponseMode.allCases) { option in
                Button {
                    mode = option
                } label: {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(option.label).font(.headline)
                            Text(option.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: mode == option ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(mode == option ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }
                    .padding(16)
                    .background(.background.secondary, in: .rect(cornerRadius: 18))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(mode == option ? .isSelected : [])
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Rewind window").font(.headline)
                Text("How much recent audio Languify keeps in memory. Older audio is erased continuously.").font(.footnote).foregroundStyle(.secondary)
                Picker("Rewind window", selection: $duration) {
                    ForEach(RewindDuration.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
            }
        }
    }
}

private struct PrivacyStep: View {
    @Binding var cloudConsent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            StepHeader(symbol: "lock.shield", title: "Before you listen", subtitle: "Live Rewind starts only when you choose to listen.")
            Card {
                Label("Ask everyone first. Tap Start Listening, then use Rewind when a word is unfamiliar.", systemImage: "mic.badge.plus")
                Label("Only your chosen window of 30 seconds to 2 minutes stays in memory. Stopping clears the rolling buffer.", systemImage: "clock.arrow.circlepath")
                Label("Your iPhone turns speech into text. Languify never uploads or saves the audio.", systemImage: "iphone")
                Label("Explained words and a sentence are saved to your journal by default. You can turn off automatic saving in Profile.", systemImage: "character.book.closed")
            }
            .font(.subheadline)
            Text(AppConfiguration.aiDisclosure).font(.subheadline)
            Toggle(isOn: $cloudConsent) {
                Text("Allow AI explanations").font(.headline)
            }
            .disabled(AppConfiguration.apiBaseURL == nil || AppConfiguration.isRunningTests)
            .accessibilityIdentifier("onboarding.cloudConsent")
            Text("When you ask, share the recent transcript, your question, language, self-ratings and recent vocabulary for context. AI lessons and conversation practice ask before sharing. Change this in Profile under Privacy & consent.")
                .font(.footnote).foregroundStyle(.secondary)
            RecordingConsentNote()
        }
    }
}

struct RecordingConsentNote: View {
    var body: some View {
        Card {
            Label("Let people know", systemImage: "person.2.wave.2")
                .font(.headline)
            Text("Tell everyone what Languify hears, which text it may share and what you save. Get everyone’s agreement before starting, ask again if someone joins and stop if anyone changes their mind. Follow local recording laws. Microphone access alone doesn’t give you anyone else’s permission.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct SetupStep: View {
    @Environment(AppServices.self) private var services
    @State private var micStatus = AVAudioApplication.shared.recordPermission
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let language = services.preferences.language
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(symbol: "checklist", title: "Set up listening", subtitle: "Optional for now. Family replies, quizzes and flashcards work without a microphone.")
            Card {
                HStack {
                    Label("Microphone", systemImage: "mic")
                        .font(.headline)
                    Spacer()
                    switch micStatus {
                    case .granted:
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .denied:
                        Button("Open Settings") { openSettings() }
                    default:
                        Button("Allow") {
                            Task {
                                _ = await AVAudioApplication.requestRecordPermission()
                                micStatus = AVAudioApplication.shared.recordPermission
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("onboarding.allowMic")
                    }
                }
                Text("Needed to listen during sessions you start.").font(.footnote).foregroundStyle(.secondary)
            }
            Card {
                Label("Speech recognition", systemImage: "waveform")
                    .font(.headline)
                ForEach(services.speechModels.requiredLocales(for: language), id: \.self) { id in
                    ModelStatusRow(localeIdentifier: id)
                }
                Text("Model availability depends on your iPhone and language. Installed models transcribe speech on this device.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("You can return to Speech models in Profile at any time.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .task(id: language) { await services.speechModels.refresh(for: language) }
        .onChange(of: scenePhase) {
            if scenePhase == .active { micStatus = AVAudioApplication.shared.recordPermission }
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

struct ModelStatusRow: View {
    let localeIdentifier: String
    @Environment(AppServices.self) private var services

    var body: some View {
        let state = services.speechModels.state(for: localeIdentifier)
        HStack {
            Text(Locale.current.localizedString(forIdentifier: localeIdentifier) ?? localeIdentifier)
            Spacer()
            switch state {
            case .installed:
                Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .downloading(let progress):
                ProgressView(value: progress).frame(width: 90)
            case .unsupported:
                Text("Not supported on this device").foregroundStyle(.secondary)
            case .failed(let message):
                Text(message).font(.caption).foregroundStyle(.secondary)
                Button("Retry") { Task { await services.speechModels.install(localeIdentifier: localeIdentifier) } }
            case .unknown:
                Text("Checking availability…").foregroundStyle(.secondary)
            case .notInstalled:
                Button("Download") { Task { await services.speechModels.install(localeIdentifier: localeIdentifier) } }
                    .buttonStyle(.bordered)
            }
        }
        .font(.subheadline)
    }
}
