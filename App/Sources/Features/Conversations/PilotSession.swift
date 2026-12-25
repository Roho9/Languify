#if DEBUG
import AVFAudio
import Foundation
import LanguifyKit
import Observation
import UIKit

@MainActor @Observable
final class PilotSession {
    static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("-conversations") }
    private let services: AppServices
    private let audio: any PilotAudio
    private let link: any PilotTransport
    private let permission: () async -> Bool
    private let simulated: Bool
    let language: HeritageLanguage
    private let privacy: UUID
    var address = ""
    var token = ""
    var secret = ""
    var adult = false
    var helper = false
    var coaching = false
    var goal = ConversationGoal.restaurant {
        didSet { if goal != oldValue { hint = false } }
    }
    var role = ConversationRole.booking {
        didSet { if role != oldValue { hint = false } }
    }
    var hint = false {
        didSet { if hint && !sawHint { hintedTasks.append(task) } }
    }
    // Switching away and back or hiding the hint cannot erase the assistance.
    private var hintedTasks: [ConversationTask] = []
    var sawHint: Bool { hintedTasks.contains(task) }

    private func clearHints() {
        hint = false
        hintedTasks.removeAll()
    }
    private(set) var seeking = false
    private(set) var accepting = false
    var keyReady: Bool { Data(base64Encoded: secret)?.count == 32 }
    var notice: String?
    private(set) var waiting = false
    private(set) var state: PilotSnapshot?
    private(set) var live = false
    private(set) var muted = false
    private(set) var ended = false
    private(set) var modelFocus: String?
    private(set) var reviewing = false
    private(set) var review: ConversationReview?
    private(set) var saved = false
    private(set) var history: PilotHistory.Profile = [:]
    private(set) var signal: PilotSnapshot.Signal?
    private var identity = ""
    private var scope: ConversationScope?
    private var media: PilotMedia?
    private var started: Task<Void, Never>?
    private var drain: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var model: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var generation = UUID()
    private var acceptedRoom: String?
    private var joinedRoom: String?
    private var consent = false
    private var assisted = false

    private var ending: PilotCommand.Action?
    private var turns: [ConversationTurn] = []
    var task: ConversationTask { .init(language: language, goal: goal, role: role) }
    var analysisNotice: String? { audio.analysisNotice }
    var progress: ConversationProgress { history[language.rawValue] ?? .init(language: language) }
    var canReview: Bool { state?.phase == .finished && scope != nil && !helper && consent }
    var inScope: Bool {
        (Self.enabled || simulated) && services.preferences.language == language &&
        services.preferences.privacyRevision == privacy && !services.isDeleting &&
        !services.requiresLocalRelaunch
    }

    init(_ services: AppServices, transport: (any PilotTransport)? = nil,
         audio: (any PilotAudio)? = nil,
         permission: @escaping () async -> Bool = { await AVAudioApplication.requestRecordPermission() }) {
        self.link = transport ?? PilotLink()
        self.audio = audio ?? ConversationAudio(services: services)
        self.permission = permission
        // An isolated test may drive the coordinator using doubles only.
        simulated = AppConfiguration.isRunningTests && transport != nil && audio != nil &&
            !(transport is PilotLink) && !(audio is ConversationAudio)
        self.services = services
        language = services.preferences.language
        privacy = services.preferences.privacyRevision
        link.changed = { [weak self] in self?.apply($0) }
        link.failed = { [weak self] in self?.offline() }
        link.audio = { [weak self] in self?.receive($0) }
        link.congested = { [weak self] in self?.audio.markGap() }
    }

    func connect() {
        guard inScope, adult, !waiting, state == nil, simulated || !AppConfiguration.isRunningTests,
              let url = PilotLink.endpoint(address),
              token.utf8.count == 64, token.allSatisfy({ $0.isHexDigit && !$0.isUppercase }),
              secret.isEmpty || keyReady else {
            notice = "Use the private wss address ending in /pilot, your invitation and the separate pair key."
            return
        }
        identity = PilotHistory.owner(endpoint: url, token: token)
        notice = nil
        waiting = true
        link.connect(url, token: token)
    }

    func seek() {
        guard !seeking, keyReady, ending == nil else { return }
        if state?.phase == .finished { clearHints() }
        reset()
        seeking = true
        notice = nil
        assisted = sawHint
        send(.seek)
    }

    func accept() {
        guard state?.phase == .offer, state?.mine == false, !accepting, ending == nil else { return }
        accepting = true
        acceptedRoom = state?.room
        consent = coaching
        send(.accept)
    }

    func join() async {
        guard keyReady, ending == nil, let before = state, [.ready, .reconnect].contains(before.phase),
              !before.mine, before.peerOnline, !waiting, inScope else { return }
        waiting = true
        let id = generation
        defer { if generation == id { waiting = false } }
        if !simulated && before.coaching && !helper { await services.speechModels.refresh(for: language) }
        guard generation == id, state?.ticket == before.ticket, inScope else { return }
        let granted = await permission()
        guard id == generation, state?.ticket == before.ticket, inScope else { return }
        guard granted, simulated || UIApplication.shared.applicationState == .active else {
            end(.discard)
            notice = "Microphone unavailable. Allow it in Settings or try Family replies offline."
            return
        }
        joinedRoom = before.room
        send(.ready)
    }

    private func send(_ action: PilotCommand.Action) {
        guard let state, inScope else { return }
        link.send(PilotCommand(action, state: state, task: task, helper: helper, coaching: coaching))
    }

    private func apply(_ next: PilotSnapshot) {
        guard inScope, !next.expired else { close(); notice = "Session expired. Connect again."; return }
        if seeking && next.room == state?.room && [.lobby, .finished, .discarded].contains(next.phase) { return }
        seeking = false
        if next.phase != .offer || next.mine { accepting = false }
        let previous = state
        state = next
        if previous == nil {
            waiting = false
            do {
                history = try PilotHistory.read(identity)
            } catch { notice = "Speaking history unavailable. Unlock the device and retry." }
        }
        expiry?.cancel()
        if next.expires > 0 {
            expiry = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(0, next.deadline.timeIntervalSinceNow))) }
                catch { return }
                guard let self, self.state?.room == next.room else { return }
                self.close()
                self.notice = "Time’s up. Microphone off. Connect again when ready."
            }
        }
        if [.blocked, .deleted, .discarded].contains(next.phase) {
            let action = ending
            if scope != nil || previous?.phase == .finished { clearHints() }
            reset()
            if action == .delete && next.phase != .deleted {
                notice = "Deletion wasn’t confirmed. Check with the invitation coordinator."
            } else if next.phase == .deleted {
                let owner = identity
                close()
                do { try PilotHistory.update(owner, profile: nil); notice = "Pilot access deleted." }
                catch { notice = "Pilot access deleted. Clear local history in Profile." }
            } else if next.phase == .blocked {
                notice = action == .report ? "Pairing blocked. Confirm your report with the invitation coordinator." : "This pairing is blocked."
            } else if notice == nil { notice = "Session closed. No feedback kept." }
            return
        }
        // A cancelled repeat returns only its requester to the lobby.
        if next.phase == .lobby && ending == .discard {
            reset()
            notice = "Invitation cancelled."
            return
        }
        guard ending == nil else { return }
        if next.phase == .lobby { reset(); return }
        if next.phase == .offer && previous?.phase != .offer {
            coaching = false
        }
        if next.phase == .reconnect, previous?.phase != .reconnect {
            reset()
            guard next.language == language, let goal = next.goal, let role = next.role,
                  let helper = next.helper else { end(.discard); return }
            self.goal = goal
            self.role = role
            self.helper = helper
            acceptedRoom = next.room
            notice = "Connection interrupted. Both must join again. Coaching is off."
        }
        guard next.language == language, next.goal == goal, next.role == role,
              next.helper == helper, previous == nil || next.me == previous?.me else {
            end(.discard); return
        }
        if let request = next.signal { signal = request }
        switch next.phase {
        case .active:
            guard next.room == joinedRoom, next.room == acceptedRoom, next.peerOnline,
                  !next.coaching || consent, !ended else {
                if !ended { end(.discard) }
                return
            }
            if previous?.phase != .active {
                guard previous?.phase == .ready || previous?.phase == .reconnect else { end(.discard); return }
                start(next)
            } else if previous?.epoch != next.epoch || previous?.coaching != next.coaching {
                end(.discard)
            }
        case .finishing, .finished:
            guard joinedRoom == next.room, previous?.epoch == next.epoch,
                  previous?.coaching == next.coaching else { end(.discard); return }
            stopForReview()
            if next.phase == .finished && previous?.phase != .finished {
                let id = generation
                reviewing = true
                Task { [weak self] in
                    await self?.drain?.value
                    guard let self, self.generation == id, self.inScope else { return }
                    self.showReview()
                }
            }
        default: break
        }
    }

    private func start(_ snapshot: PilotSnapshot) {
        let id = generation
        let current = ConversationScope(account: identity, room: snapshot.room,
                                        revision: Int(snapshot.epoch), task: task)
        scope = current
        consent = consent && snapshot.coaching
        do { media = try PilotMedia(secret: secret, room: snapshot.room, me: snapshot.me, epoch: snapshot.epoch) }
        catch { end(.discard); return }
        started = Task { [weak self] in
            guard let self, self.generation == id, !self.ended, self.inScope else { return }
            do {
                try await self.audio.start(language: self.language, analyze: self.consent && !self.helper,
                    send: { [weak self] frame in
                        guard let self, self.generation == id else { return }
                        self.transmit(frame)
                    }, turn: { [weak self] capture in
                        guard let self, self.generation == id, self.scope == current, self.inScope,
                              self.consent, !self.helper, capture.reliable else { return }
                        let turn = ConversationTurn(scope: current, text: capture.text, confidence: capture.confidence,
                            assisted: self.assisted, isolated: true, alternatives: capture.alternatives,
                            startMS: capture.startMS, durationMS: capture.endMS - capture.startMS)
                        if self.turns.count == 12 { self.turns.removeFirst() }
                        self.turns.append(turn)
                    }, interrupted: { [weak self] in
                        guard let self, self.generation == id else { return }
                        self.end(.discard)
                        self.notice = "Audio was interrupted. Check your route before starting again."
                    })
                guard self.generation == id, !self.ended else { return }
                self.live = true
            } catch {
                guard self.generation == id else { return }
                self.end(.discard)
                self.notice = "Couldn’t start audio. Stop Rewind or practice and check the microphone route."
            }
        }
    }

    private func transmit(_ frame: Data) {
        guard live, !muted, !ended, state?.phase == .active, inScope else { return }
        do { if let sealed = try media?.seal(frame) { link.send(sealed) } }
        catch { end(.discard) }
    }

    private func receive(_ frame: Data) {
        guard !ended, state?.phase == .active, inScope else { return }
        do {
            if let pcm = try media?.open(frame) {
                if media?.hasGap == true { audio.markGap() }
                if live { audio.play(pcm) }
            }
        } catch { end(.discard); notice = "Couldn’t verify audio. Check the pair key." }
    }

    func toggleMute() {
        muted.toggle()
        audio.setMuted(muted)
    }

    func help(_ action: PilotCommand.Action?) {
        assisted = true
        if let action, action == .repeat || action == .slower { send(action) } else { hint = true }
    }

    func finish() {
        stopForReview()
        send(.finish)
    }

    private func stopForReview() {
        guard !ended else { return }
        audio.silence()
        ended = true
        live = false
        media = nil
        let id = generation
        drain = Task { [weak self] in
            guard let self, self.generation == id else { return }
            await self.audio.finish()
        }
    }

    private func showReview() {
        reviewing = false
        defer { turns.removeAll() }
        guard canReview, let scope else { return }
        let matches = turns.compactMap {
            ConversationCoach.review($0, current: scope, mutualConsent: consent, helper: helper)
        }
        guard let choice = matches.last(where: { !$0.assisted }) ?? matches.last else { return }
        review = choice
        guard !simulated else { return }
        let id = generation
        let previous = progress
        model = Task { [weak self] in
            let focus = await PilotCoach.shared.focus(for: choice, previous: previous)
            guard let self, self.generation == id, !Task.isCancelled,
                  self.canReview, self.review == choice, self.inScope else { return }
            self.modelFocus = focus
        }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if self?.generation == id && !Task.isCancelled { self?.model?.cancel() }
        }
    }

    func correct(_ text: String) {
        guard let scope, canReview, inScope else { return }
        if let review, progress.entries.contains(where: { $0.id == review.turnID }) {
            remove(review.turnID)
            guard !progress.entries.contains(where: { $0.id == review.turnID }) else { return }
        }
        model?.cancel()
        modelFocus = nil
        saved = false
        review = nil
        guard !text.isEmpty else { return }
        let edit = ConversationTurn(scope: scope, text: text, confidence: nil, assisted: true,
                                     isolated: false, edited: true)
        review = ConversationCoach.review(edit, current: scope, mutualConsent: consent, helper: helper)
    }

    func savePhrase() {
        guard let phrase = review?.alternative, canReview, inScope, !saved else { return }
        saved = services.repository.writeManual(nil, language: language, nativeScript: phrase.native,
            transliteration: phrase.reading, englishMeaning: phrase.meaning, topics: "Conversations, " + goal.title)
        if !saved { notice = services.repository.lastError }
    }

    func record() {
        guard let review, canReview, inScope else { return }
        var updated = progress
        updated.record(review, at: .now, consent: true)
        write(updated)
    }

    func remove(_ id: UUID) {
        var updated = progress
        updated.remove(turnID: id)
        write(updated)
    }

    private func write(_ value: ConversationProgress) {
        guard !identity.isEmpty, inScope else { return }
        do {
            var all = try PilotHistory.read(identity)
            all[language.rawValue] = value
            try PilotHistory.update(identity, profile: all)
            history = all
        } catch { notice = "Couldn’t change progress. Unlock this iPhone and try again." }
    }

    func end(_ action: PilotCommand.Action) {
        guard [.discard, .revoke, .block, .report, .delete].contains(action) else { return }
        if scope != nil { clearHints() }
        reset()
        ending = action
        send(action)
        let id = generation
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            guard let self, self.generation == id, self.ending != nil else { return }
            self.offline()
        }
    }

    private func reset() {
        generation = UUID()
        seeking = false
        accepting = false
        started?.cancel()
        drain?.cancel()
        model?.cancel()
        timeout?.cancel()
        audio.stop()
        media = nil
        turns.removeAll()
        live = false
        muted = false
        ended = false
        waiting = false
        reviewing = false
        signal = nil
        modelFocus = nil
        review = nil
        scope = nil
        saved = false
        acceptedRoom = nil
        joinedRoom = nil
        consent = false
        coaching = false
        assisted = false
        ending = nil
    }

    private func offline() {
        let uncertain = ending != nil
        close()
        notice = uncertain ? "Disconnected. Your request wasn’t confirmed. Reconnect and check before retrying."
            : "Unable to stay connected. Microphone off. Check your invitation and network, then reconnect."
    }

    func close() {
        reset()
        expiry?.cancel()
        link.close()
        state = nil
        history = [:]
        identity = ""
        token = ""
        secret = ""
        adult = false
        clearHints()
    }
}
#endif
