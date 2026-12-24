import Foundation
import Testing
@testable import LanguifyKit

struct PilotMediaTests {
    let secret = Data(repeating: 43, count: 32).base64EncodedString()
    let room = UUID().uuidString
    let pcm = Data((0..<640).map { UInt8(truncatingIfNeeded: $0) })

    @Test func twoEndpoints() throws {
        var a = try PilotMedia(secret: secret, room: room, me: "a", epoch: 1)
        var b = try PilotMedia(secret: secret, room: room, me: "b", epoch: 1)
        for _ in 0..<250 {
            let data = try a.seal(pcm)
            #expect(data.count == 676)
            #expect(throws: (any Error).self) { try a.open(data) }
            #expect(try b.open(data) == pcm)
            #expect(throws: (any Error).self) { try b.open(data) }
            #expect(try a.open(b.seal(pcm)) == pcm)
        }
        #expect(!a.hasGap && !b.hasGap)
    }

    @Test func scopesAndGaps() throws {
        var a = try PilotMedia(secret: secret, room: room, me: "a", epoch: 1)
        var b = try PilotMedia(secret: secret, room: room, me: "b", epoch: 1)
        let data = try a.seal(pcm)
        var altered = data
        altered[7] = 100
        #expect(throws: (any Error).self) { try b.open(altered) }
        #expect(throws: (any Error).self) { try b.open(data.dropLast()) }
        var stale = try PilotMedia(secret: secret, room: room, me: "b", epoch: 2)
        var other = try PilotMedia(secret: secret, room: UUID().uuidString, me: "b", epoch: 1)
        #expect(throws: (any Error).self) { try stale.open(data) }
        #expect(throws: (any Error).self) { try other.open(data) }
        #expect(try b.open(a.seal(pcm)) == pcm)
        #expect(b.hasGap)
        #expect(throws: (any Error).self) { try b.open(data) }
    }
}
