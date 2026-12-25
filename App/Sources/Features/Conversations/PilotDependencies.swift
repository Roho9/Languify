#if DEBUG
import Foundation
import LanguifyKit

@MainActor
protocol PilotTransport: AnyObject {
    var changed: (PilotSnapshot) -> Void { get set }
    var audio: (Data) -> Void { get set }
    var failed: () -> Void { get set }
    var congested: () -> Void { get set }
    func connect(_ url: URL, token: String)
    func send(_ command: PilotCommand)
    func send(_ frame: Data)
    func close()
}

@MainActor
protocol PilotAudio: AnyObject {
    var analysisNotice: String? { get }
    func start(language: HeritageLanguage, analyze: Bool,
               send: @escaping @MainActor (Data) -> Void,
               turn: @escaping @MainActor (ConversationCapture) -> Void,
               interrupted: @escaping @MainActor () -> Void) async throws
    func play(_ frame: Data)
    func markGap()
    func setMuted(_ value: Bool)
    func silence()
    func finish() async
    func stop()
}

extension ConversationAudio: PilotAudio {}
extension PilotLink: PilotTransport {}
#endif
