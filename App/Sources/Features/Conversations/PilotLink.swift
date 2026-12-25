#if DEBUG
import Foundation
import LanguifyKit

enum PilotPhase: String, Codable {
    case lobby, waiting, offer, ready, reconnect, active, finishing, finished, discarded, blocked, deleted
}

struct PilotSnapshot: Decodable {
    let phase: PilotPhase
    let room, ticket, me: String
    let epoch: UInt32
    let expires: Int64
    let mine, peerOnline, peerHelper, coaching: Bool
    let language: HeritageLanguage?
    let goal: ConversationGoal?
    let role: ConversationRole?
    let helper: Bool?
    let signal: Signal?
    enum Signal: String, Codable { case `repeat`, slower }

    var deadline: Date { Date(timeIntervalSince1970: Double(expires) / 1000) }
    var expired: Bool { expires > 0 && deadline <= Date() }

    static func read(_ json: String) throws -> Self {
        let state = try LanguifyAPIClient.makeDecoder().decode(Self.self, from: Data(json.utf8))
        guard UUID(uuidString: state.room) != nil,
              ["a", "b"].contains(state.me),
              state.ticket.utf8.count == 32, state.ticket.allSatisfy(\.isHexDigit),
              state.expires >= 0 else { throw PilotMedia.Failure.invalid }
        return state
    }
}

struct PilotCommand: Encodable {
    enum Action: String, Encodable {
        case seek, accept, ready, `repeat`, slower, finish, discard, revoke, block, report, delete
    }
    let action: Action
    let room, ticket: String
    var coaching: Bool?
    var language: HeritageLanguage?
    var goal: ConversationGoal?
    var role: ConversationRole?
    var helper: Bool?

    init(_ action: Action, state: PilotSnapshot, task: ConversationTask, helper: Bool, coaching: Bool) {
        self.action = action
        room = state.room
        ticket = state.ticket
        if action == .accept { self.coaching = coaching }
        if action == .seek {
            language = task.language
            goal = task.goal
            role = task.role
            self.helper = helper
        }
    }
}

nonisolated private final class NoPilotRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One socket and one receive loop per authorization. No retry of commands,
/// requests, audio or consent. A manual reconnect gets a fresh socket grant.
@MainActor
final class PilotLink {
    private let makeSession: () -> URLSession

    init(makeSession: @escaping () -> URLSession = LanguifyAPIClient.makePrivateSession) {
        self.makeSession = makeSession
    }

    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var reader: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var outstanding = 0
    private var pong = Date()
    var changed: (PilotSnapshot) -> Void = { _ in }
    var audio: (Data) -> Void = { _ in }
    var failed: () -> Void = {}
    var congested: () -> Void = {}

    static func endpoint(_ address: String) -> URL? {
        guard let url = URL(string: address), url.scheme == "wss",
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.fragment == nil, url.query == nil, url.path == "/pilot" else { return nil }
        return url
    }

    func connect(_ url: URL, token: String) {
        close()
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        let session = makeSession()
        let task = session.webSocketTask(with: request)
        task.delegate = NoPilotRedirect()
        task.maximumMessageSize = 4096
        self.session = session
        socket = task
        task.resume()
        pong = Date()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, self.socket === task else { return }
                guard Date().timeIntervalSince(self.pong) < 7 else { self.lost(task); return }
                task.sendPing { [weak self] error in
                    Task { @MainActor in
                        guard let self, self.socket === task else { return }
                        if error != nil { self.lost(task) } else { self.pong = Date() }
                    }
                }
            }
        }
        reader = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    let message = try await task.receive()
                    guard let self, self.socket === task else { return }
                    switch message {
                    case .string(let json): self.changed(try PilotSnapshot.read(json))
                    case .data(let frame): self.audio(frame)
                    @unknown default: throw PilotMedia.Failure.invalid
                    }
                }
            } catch { self?.lost(task) }
        }
    }

    func send(_ command: PilotCommand) {
        guard let bytes = try? JSONEncoder().encode(command),
              let socket else { failed(); return }
        socket.send(.string(String(decoding: bytes, as: UTF8.self))) { [weak self] error in
            if error != nil { Task { @MainActor in self?.lost(socket) } }
        }
    }

    func send(_ frame: Data) {
        guard let socket else { return }
        guard outstanding < 8 else { congested(); return }
        outstanding += 1
        socket.send(.data(frame)) { [weak self] error in
            Task { @MainActor in
                guard let self, self.socket === socket else { return }
                self.outstanding -= 1
                if error != nil { self.lost(socket) }
            }
        }
    }

    private func lost(_ task: URLSessionWebSocketTask) {
        guard socket === task else { return }
        close()
        failed()
    }

    func close() {
        reader?.cancel()
        watchdog?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        outstanding = 0
    }
}
#endif
