// Standalone macOS test target. No app trust changes or microphone access.
import Foundation
import Security
import CryptoKit
import LanguifyKit

private final class LoopbackTrust: NSObject, URLSessionDelegate {
    let root: SecCertificate
    init(_ root: SecCertificate) { self.root = root }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.host == "127.0.0.1", let trust = space.serverTrust,
              SecTrustSetAnchorCertificates(trust, [root] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

@MainActor
private final class Endpoint {
    let link: PilotLink
    let task: ConversationTask
    var latest: PilotSnapshot?
    var channel: PilotMedia?
    var received = 0
    var failed = false
    let outgoing: Data
    let expected: Data

    // Distinguishable signed PCM test patterns. No speaker or mic opened.
    static func samples(_ amplitude: Int16) -> Data {
        (0..<320).map { $0 % 16 < 8 ? amplitude : -amplitude }.withUnsafeBytes { Data($0) }
    }

    init(_ role: ConversationRole, _ cert: SecCertificate) {
        outgoing = Self.samples(role == .booking ? 700 : 1300)
        expected = Self.samples(role == .booking ? 1300 : 700)
        task = .init(language: .spanish, goal: .restaurant, role: role)
        link = PilotLink {
            URLSession(configuration: .ephemeral, delegate: LoopbackTrust(cert), delegateQueue: nil)
        }
        link.changed = { [weak self] in self?.latest = $0 }
        link.failed = { [weak self] in self?.failed = true }
        link.audio = { [weak self] frame in
            guard let self, let pcm = try? self.channel?.open(frame), pcm == self.expected else {
                self?.failed = true
                return
            }
            self.received += 1
        }
    }

    func wait(_ phase: PilotPhase, count: Int = 0) async throws {
        for _ in 0..<500 {
            if failed { throw CheckError.disconnected }
            if latest?.phase == phase && received >= count { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw CheckError.timeout
    }

    func send(_ action: PilotCommand.Action) {
        link.send(PilotCommand(action, state: latest!, task: task, helper: false, coaching: true))
    }

    func review(_ text: String) throws -> ConversationReview {
        guard let latest, latest.phase == .finished, latest.coaching else { throw CheckError.review }
        let scope = ConversationScope(account: latest.me, room: latest.room, revision: Int(latest.epoch), task: task)
        let fixture = ConversationTurn(scope: scope, text: text, confidence: 1, assisted: false, isolated: true)
        guard let card = ConversationCoach.review(fixture, current: scope, mutualConsent: latest.coaching, helper: false),
              card.quote == text, !card.retry.isEmpty else { throw CheckError.review }
        return card
    }
}

enum CheckError: Error { case disconnected, timeout, review, setup }

@main struct Loopback {
    @MainActor static func main() async {
        do { try await run() }
        catch { print("Loopback check failed", error); exit(1) }
    }

    @MainActor static func run() async throws {
        guard let port = readLine().flatMap(Int.init),
              let url = PilotLink.endpoint("wss://127.0.0.1:\(port)/pilot"),
              let der = readLine().flatMap({ Data(base64Encoded: $0) }),
              let cert = SecCertificateCreateWithData(nil, der as CFData) else { throw CheckError.setup }
        let a = Endpoint(.booking, cert), b = Endpoint(.host, cert)
        defer { a.link.close(); b.link.close() }
        let both = [a, b]
        for endpoint in both {
            guard let token = readLine() else { throw CheckError.setup }
            endpoint.link.connect(url, token: token)
            try await endpoint.wait(.lobby)
        }
        for (phase, action) in [(PilotPhase.lobby, PilotCommand.Action.seek), (.offer, .accept), (.ready, .ready)] {
            for endpoint in both {
                try await endpoint.wait(phase)
                endpoint.send(action)
            }
        }
        let pairKey = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
        for endpoint in both {
            try await endpoint.wait(.active)
            let snapshot = endpoint.latest!
            endpoint.channel = try PilotMedia(secret: pairKey, room: snapshot.room, me: snapshot.me, epoch: snapshot.epoch)
        }
        for _ in 0..<100 {
            for endpoint in both { endpoint.link.send(try endpoint.channel!.seal(endpoint.outgoing)) }
            try await Task.sleep(for: .milliseconds(20))
        }
        for endpoint in both { try await endpoint.wait(.active, count: 100) }
        for endpoint in both { endpoint.send(.finish) }
        for endpoint in both { try await endpoint.wait(.finished) }
        let guest = try a.review("A las ocho está bien. ¿Afuera?")
        let host = try b.review("A las siete ya no hay lugar. ¿Seis u ocho?")
        guard guest.scope.account != host.scope.account, guest.retry != host.retry else { throw CheckError.review }
        a.send(.seek)
        try await a.wait(.waiting)
        a.send(.discard)
        try await a.wait(.lobby)
        guard b.latest?.phase == .finished, b.latest?.coaching == true else { throw CheckError.review }
        a.send(.seek)
        try await a.wait(.waiting)
        b.send(.revoke)
        for endpoint in both {
            try await endpoint.wait(.discarded)
            guard endpoint.latest?.coaching == false else { throw CheckError.review }
        }
        print("PASS · Two Swift clients, 200 encrypted PCM packets, mutual finish, separate synthetic text reviews and retries, repeat cancellation and mutual withdrawal")
    }
}
