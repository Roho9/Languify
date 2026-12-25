#if DEBUG
import LanguifyKit
import SwiftUI

struct ConversationEntry: View {
    @Environment(AppServices.self) private var services
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label("Conversations", systemImage: "person.2.wave.2")
        }
        .primaryAction()
        .accessibilityHint("Choose a five-minute task with an invited partner")
        .accessibilityIdentifier("pilot.open")
        .fullScreenCover(isPresented: $showing) {
            ConversationsView(services)
        }
    }
}

private struct PilotSafetyStyle: LabelStyle {
    let compact: Bool
    func makeBody(configuration: Configuration) -> some View {
        if compact { Label(configuration).labelStyle(.iconOnly) }
        else { configuration.title }
    }
}

struct ConversationsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppServices.self) private var services
    @State private var call: PilotSession
    @State private var edit = ""
    @State private var retry = false
    @State private var deleting = false
    @State private var prompt: PilotSnapshot.Signal?

    init(_ services: AppServices) { _call = State(initialValue: PilotSession(services)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let notice = call.notice {
                        Label(notice, systemImage: "info.circle").font(.callout)
                    }
                    if let state = call.state {
                        connected(state)
                    } else {
                        plan
                        access
                    }
                }
                .padding()
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .id(call.state?.phase)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if let state = call.state, [.offer, .ready, .active, .reconnect, .finishing].contains(state.phase) {
                    safetyBar(state)
                }
            }
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if call.state == nil || [.lobby, .discarded, .blocked, .finished].contains(call.state?.phase) {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { call.close(); dismiss() }
                    }
                }
            }
            .confirmationDialog("Delete this pilot account and its speaking history?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Delete pilot account", role: .destructive) { call.end(.delete) }
            } message: {
                Text("This permanently ends the pairing. Reports expire separately. Saved Vocabulary stays in your journal.")
            }
        }
        .overlay {
            if scene != .active { Color(uiColor: .systemBackground).ignoresSafeArea() }
        }
        .onDisappear { call.close() }
        .onChange(of: scene) { _, phase in
            if phase == .background || (phase != .active && call.live) { call.close() }
        }
        .onChange(of: services.preferences.privacyRevision) { call.close(); dismiss() }
        .onChange(of: call.state?.phase) {
            if call.state?.phase != .finished { retry = false; edit = "" }
            if call.state?.phase != .active { prompt = nil }
        }
    }

    @ViewBuilder
    private func planningChoice(_ title: String, value: String, @ViewBuilder picker: () -> some View) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Menu {
                    picker().pickerStyle(.inline)
                } label: {
                    HStack {
                        Text(value).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(title)
                .accessibilityValue(value)
                .accessibilityIdentifier("pilot.choice.\(title)")
            }
        } else {
            LabeledContent(title, content: picker)
        }
    }

    private var plan: some View {
        @Bindable var call = call
        @Bindable var prefs = services.preferences
        return Group {
            Text("Five minutes in \(call.language.displayName)")
                .font(.title.bold()).accessibilityAddTraits(.isHeader)
            Text(call.language.varietyNote).foregroundStyle(.secondary)
            Card {
                planningChoice("Situation", value: call.goal.title) {
                    Picker("Situation", selection: $call.goal) {
                        ForEach(ConversationGoal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden()
                }
                planningChoice("My role", value: call.role == .booking ? "Make a booking" : "Offer options") {
                    Picker("My role", selection: $call.role) {
                        Text("Make a booking").tag(ConversationRole.booking)
                        Text("Offer options").tag(ConversationRole.host)
                    }.labelsHidden()
                }
                Divider()
                Text("Your private objective").font(.caption.bold()).foregroundStyle(.secondary)
                Text(call.role == .booking ? call.task.objective :
                    "Listen to the request and offer alternatives. You’ll get the available times when you both accept.")
                    .font(.title3.weight(.medium))
                Button(call.hint ? "Hide phrase" : "Start with a hint") { call.hint.toggle() }
                    .buttonStyle(.bordered).accessibilityIdentifier("pilot.hint")
                if call.hint { phrase(call.task.hint) }
                if call.sawHint { Text("This attempt will count as assisted.").font(.footnote) }
                Toggle("I’m a fluent helper", isOn: $call.helper)
                DisclosureGroup("Reading and speaking comfort") {
                    VStack(alignment: .leading) {
                        WordDisplayOptions(language: call.language, display: $prefs.preferences.scriptDisplay,
                                           showNative: $prefs.preferences.showNativeScript)
                        Stepper("Speaking comfort · \(prefs.preferences.selfRating.speaking) of 5",
                                value: $prefs.preferences.selfRating.speaking, in: 1...5)
                        Text("Your private self-rating. Only the course variety above is supported in this test.")
                            .font(.footnote)
                    }
                }
            }
        }
    }

    private var access: some View {
        @Bindable var call = call
        return Group {
            Card {
                Label("Private invitation", systemImage: "lock.shield").font(.headline)
                Text("Two invited adults, invented details only. Arrange a time together. The private relay sees your connection, account, course, roles, choices and timing. No open matching.")
                Group {
                    TextField("wss://host:8790/pilot", text: $call.address).keyboardType(.URL)
                    SecureField("Personal invitation", text: $call.token)
                    SecureField("Separate pair key", text: $call.secret)
                }
                .autocorrectionDisabled().textInputAutocapitalization(.never).textFieldStyle(.roundedBorder)
                Toggle("I’m 18 or older and invited by the operator", isOn: $call.adult)
                if call.waiting { ProgressView("Connecting securely…") }
                Button("Connect to private room") { call.connect() }
                    .primaryAction().disabled(!call.adult || call.waiting)
                Text("Keep your invitation private. Exchange the pair key directly with your partner. Neither is saved. Leave the pair key blank for account or safety actions. Contact the person who issued your invitation for help or to appeal.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .disabled(call.waiting)
            Button("Practise offline instead") {
                call.close()
                services.selectedTab = .learn
                dismiss()
            }.secondaryAction()
            Text("Choose Family replies in Learn. No invitation or microphone needed.").font(.footnote)
        }
    }

    @ViewBuilder private func connected(_ state: PilotSnapshot) -> some View {
        @Bindable var call = call
        switch state.phase {
        case .lobby, .discarded:
            plan.disabled(call.seeking)
            Label(state.peerOnline ? "Invited partner connected" : "Partner offline", systemImage: "person.2")
            Text("Choose the same situation and language, with different roles. One of you must be a learner. Wait up to two minutes.")
            if !call.keyReady { SecureField("Separate pair key", text: $call.secret).textFieldStyle(.roundedBorder) }
            Button("Find my partner") { call.seek() }.primaryAction().disabled(!call.keyReady || call.seeking)
            progress
            accountActions
        case .waiting:
            Text("Waiting for a compatible partner").font(.title2.bold())
            countdown(state)
            Text("No match yet for \(call.goal.title) in \(call.language.displayName). Check your planned time and roles. You can cancel and try Family replies offline.")
            Button("Cancel invitation") { call.end(.discard) }.secondaryAction()
            accountActions
        case .offer:
            Label("Your partner is here", systemImage: "person.2.fill").font(.title2.bold())
            Text("You both chose \(call.goal.title) in \(call.language.displayName). Your partner will \(call.role == .booking ? "offer options" : "make a booking") as \(state.peerHelper ? "a fluent helper" : "a learner").")
            Text("Both of you must accept and then join. Each of you can hear live voice after that. Anyone nearby must agree. Your partner could record externally.")
            Text("Reporting immediately blocks this pairing. Your coordinator can review the report date and account for 30 days, without a recording.").font(.footnote)
            if state.mine || call.accepting {
                ProgressView("Waiting for acceptance")
            } else {
                Card {
                    Toggle("Agree to on-device coaching", isOn: $call.coaching)
                    Text("Only if both agree. Each learner needs a headset for their own coaching. Each learner’s iPhone can briefly transcribe its own outgoing turns and use local AI to choose a practice focus. Helpers get no assessment. No external AI or stored transcript.")
                    Text("Enable only while wearing a wired or Bluetooth headset. Leave to discard both pending reviews. Already heard speech and delivered results can’t be withdrawn.")
                }
                Button("Accept invitation") { call.accept() }.primaryAction()
            }
            countdown(state)
        case .ready, .reconnect:
            Text("Ready to speak?").font(.title.bold())
            Text(call.task.objective)
            Label(state.coaching ? "Both agreed to local coaching" : "Voice only · coaching off", systemImage: "lock")
            Text("Your microphone starts when both join. Your invited partner will hear you. Confirm everyone present agrees.")
            if !call.keyReady { SecureField("Separate pair key", text: $call.secret).textFieldStyle(.roundedBorder) }
            if state.mine || !state.peerOnline { ProgressView("Waiting for your partner") }
            else {
                Button("Everyone agrees · Join voice") { Task { await call.join() } }
                    .primaryAction().disabled(call.waiting || !call.keyReady)
            }
            countdown(state)
        case .active:
            Label(call.ended ? "Microphone off" : call.live ? (call.muted ? "Muted" : "Microphone on") : "Starting audio…",
                  systemImage: call.live && !call.muted ? "mic.fill" : "mic.slash")
                .font(.headline).foregroundStyle(.tint)
            Text(state.coaching && !call.helper && call.analysisNotice == nil ? "Local coaching enabled" : "Voice only")
                .font(.subheadline)
            countdown(state)
            if let signal = call.signal {
                Text(signal == .slower ? "Your partner asks you to slow down." : "Your partner asks you to repeat.")
                    .font(.headline)
            }
            Text(call.task.objective).font(.title2.weight(.medium))
            if let message = call.analysisNotice { Text(message).font(.footnote) }
            if call.live {
                Button("Please repeat") { call.help(.repeat); prompt = .repeat }.secondaryAction()
                Button("Slower") { call.help(.slower); prompt = .slower }.secondaryAction()
                if let prompt { phrase(prompt == .repeat ? call.task.repeatRequest : call.task.slowerRequest) }
                if call.hint { phrase(call.task.hint) }
                else { Button("Show a phrase hint") { call.help(nil) }.secondaryAction() }
                if state.coaching {
                    Button("Withdraw coaching and leave", role: .destructive) { call.end(.revoke) }
                        .frame(minHeight: 44)
                }
            }
        case .finishing:
            Text("Microphone off").font(.title2.bold())
            if state.mine { ProgressView("Waiting for your partner to finish") }
            else { Text("Your partner finished. Choose whether to keep the agreed private review or discard.") }
            countdown(state)
        case .finished:
            if state.coaching {
                Button("Withdraw coaching for both", role: .destructive) { call.end(.revoke) }
                    .frame(minHeight: 44)
                Text("Stops pending reviews for both people. Already delivered results and deliberate saves can’t be withdrawn.")
                    .font(.footnote)
            }
            finished
            countdown(state)
            accountActions
        case .blocked:
            Text("No further calls with this partner").font(.title2.bold())
            Text("Contact your invitation coordinator for support or an appeal. Reports contain a date and the reporting account, without audio.")
            accountActions
        case .deleted: Text("Pilot access deleted.")
        }
    }

    private func countdown(_ state: PilotSnapshot) -> some View {
        HStack {
            Text("Time remaining")
            Text(timerInterval: Date.distantPast...state.deadline, countsDown: true)
                .monospacedDigit()
        }.font(.subheadline).foregroundStyle(.secondary)
    }

    private func safetyBar(_ state: PilotSnapshot) -> some View {
        VStack(spacing: 4) {
            if state.phase == .active || state.phase == .finishing {
                HStack {
                    if call.live {
                        Button(call.muted ? "Unmute" : "Mute") { call.toggleMute() }.frame(minHeight: 44)
                    }
                    if state.phase == .active && call.live || state.phase == .finishing && !state.mine {
                        Button("Finish and review") { call.finish() }.frame(minHeight: 44)
                    }
                }
            }
            HStack {
                Button(role: .destructive) { call.end(.discard) } label: {
                    Label(state.phase == .offer ? "Decline" : "Leave and discard", systemImage: "phone.down.fill")
                        .frame(minWidth: 44, minHeight: 44)
                }
                Spacer(minLength: 0)
                Button(role: .destructive) { call.end(.block) } label: {
                    Label("Block", systemImage: "nosign").frame(minWidth: 44, minHeight: 44)
                }
                Button(role: .destructive) { call.end(.report) } label: {
                    Label("Report", systemImage: "flag.fill").frame(minWidth: 44, minHeight: 44)
                }
            }
            .labelStyle(PilotSafetyStyle(compact: typeSize.isAccessibilitySize))
        }
        .buttonStyle(.bordered)
        .padding(.horizontal)
        .background(.bar)
    }

    private var accountActions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Report also blocks this pair. The operator can check account and report date for 30 days. No call recording. For urgent help contact the invitation coordinator directly.")
                .font(.footnote)
            Button("Report and block", role: .destructive) { call.end(.report) }
            if call.state?.phase != .blocked {
                Button("Block this partner", role: .destructive) { call.end(.block) }
            }
            Button("Delete pilot account", role: .destructive) { deleting = true }
        }.buttonStyle(.bordered).controlSize(.large)
    }

    @ViewBuilder private var finished: some View {
        Text("Your private review").font(.title.bold())
        if call.reviewing { ProgressView("Checking your own turns…") }
        else if retry {
            Text(call.review?.retry ?? call.task.retry).font(.title2)
            if let focus = call.modelFocus { Text(focus).font(.headline) }
            Text("Say it out loud without looking. The microphone is off.")
            Button("I tried it · show my review") { retry = false }.primaryAction()
        } else {
            if let review = call.review {
                Card {
                    Label(review.sourceLabel, systemImage: "quote.bubble").font(.headline)
                    Text(review.quote).frame(maxWidth: .infinity, alignment: call.language == .arabic ? .trailing : .leading)
                    Text(review.strength)
                    Divider()
                    Text("One way to reply").font(.headline)
                    Text("From a matching practice example").font(.caption).foregroundStyle(.secondary)
                    phrase(review.alternative)
                    Text(review.why)
                    Text(review.register).font(.footnote)
                    if let focus = call.modelFocus {
                        Text("On-device AI practice focus").font(.headline)
                        Text(focus)
                    }
                    Button(call.saved ? "Saved to Vocabulary" : "Save phrase to Vocabulary") { call.savePhrase() }
                        .secondaryAction().disabled(call.saved)
                    Text("Saves the example for spaced review. Your journal’s sync settings apply.").font(.footnote)
                    if !review.edited {
                        let recorded = call.progress.entries.contains { $0.id == review.turnID }
                        Button(recorded ? "Remove from progress" : "Keep in my speaking history") {
                            if recorded { call.remove(review.turnID) } else { call.record() }
                        }.secondaryAction()
                        Text("Optional · keep task, date, local reference and help used on this device for 30 days, cleared on next access. Includes the skill used. No words or recording.").font(.footnote)
                    }
                    Button("Dismiss and remove evidence") { call.correct(""); edit = "" }.frame(minHeight: 44)
                }
            } else {
                Text(call.helper ? "Thanks for helping. Helpers aren’t graded." :
                     call.canReview ? "No reliable match for this task. Many different answers can work." :
                        "No assessment. Coaching was off or the signal was unreliable.")
            }
            if call.canReview {
                DisclosureGroup("Misheard? Try your own wording") {
                    Text("Editing removes the observation. Edits are only for private practice.")
                    TextField("What you meant", text: $edit, axis: .vertical)
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                    Button("Check edited wording") { call.correct(edit); edit = "" }
                        .disabled(edit.isEmpty || edit.utf8.count > 1024).frame(minHeight: 44)
                }
            }
            Button("Hide the answer and try again") { retry = true; edit = "" }.primaryAction()
            if !call.helper { progress }
            Button("Invite again for this task") { call.seek() }.secondaryAction().disabled(call.seeking)
        }
    }

    private var progress: some View {
        Card {
            Text("Speaking · \(call.language.displayName)").font(.headline)
            Text(call.progress.level)
            Text("\(call.progress.independent) without hints · \(call.progress.assisted) with help")
            Text("Next · \(call.progress.suggestion(at: .now).title)").font(.headline)
            Text("These are examples you accepted. Your speaking level, pronunciation and timing are still unverified.")
                .font(.footnote)
            if !call.progress.entries.isEmpty {
                DisclosureGroup("Review or delete evidence") {
                    ForEach(call.progress.entries) { entry in
                        Button("Remove \(entry.goal.title) · \(entry.date.formatted())", role: .destructive) {
                            call.remove(entry.id)
                        }.frame(minHeight: 44)
                    }
                }
            }
            if !call.history.isEmpty, let data = try? JSONEncoder().encode(call.history) {
                ShareLink("Export my speaking history", item: String(decoding: data, as: UTF8.self))
                    .frame(minHeight: 44)
            }
        }
    }

    private func phrase(_ phrase: ConversationPhrase) -> some View {
        PhraseView(nativeScript: phrase.native, transliteration: phrase.reading, english: phrase.meaning,
                   language: call.language)
    }
}
#endif
