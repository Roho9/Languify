import Foundation
import CryptoKit

/// A lab pair exchanges this random secret out of band. Never send it with the
/// invitation token. Only the relay-visible header is in clear inside WSS.
public struct PilotMedia: Sendable {
    public enum Failure: Error { case invalid }
    private let key: SymmetricKey
    private let epoch: UInt32
    private let outgoing: Data
    private let incoming: Data
    private var sent: UInt32 = 0
    private var received: UInt32 = 0
    public private(set) var hasGap = false

    public init(secret: String, room: String, me: String, epoch: UInt32) throws {
        guard let bytes = Data(base64Encoded: secret), bytes.count == 32,
              UUID(uuidString: room) != nil, me == "a" || me == "b" else { throw Failure.invalid }
        self.key = SymmetricKey(data: bytes)
        self.epoch = epoch
        let prefix = "Languify/pilot/1/\(room)/"
        outgoing = Data((prefix + me).utf8)
        incoming = Data((prefix + (me == "a" ? "b" : "a")).utf8)
    }

    public mutating func seal(_ pcm: Data) throws -> Data {
        guard pcm.count == 640, sent < UInt32.max else { throw Failure.invalid }
        sent += 1
        var header = withUnsafeBytes(of: epoch.bigEndian) { Data($0) }
        withUnsafeBytes(of: sent.bigEndian) { header.append(contentsOf: $0) }
        let box = try ChaChaPoly.seal(pcm, using: key, authenticating: outgoing + header)
        return header + box.combined
    }

    public mutating func open(_ frame: Data) throws -> Data {
        guard frame.count == 676 else { throw Failure.invalid }
        let header = frame.prefix(8)
        let (generation, sequence) = header.withUnsafeBytes {
            ($0.loadUnaligned(as: UInt32.self).bigEndian,
             $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self).bigEndian)
        }
        guard generation == epoch, sequence > received else { throw Failure.invalid }
        let box = try ChaChaPoly.SealedBox(combined: frame.dropFirst(8))
        let pcm = try ChaChaPoly.open(box, using: key, authenticating: incoming + header)
        hasGap = hasGap || sequence != received + 1
        received = sequence
        return pcm
    }
}
