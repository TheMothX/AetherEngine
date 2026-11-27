// CRIVID FORK, change 3 (CRIVID-CHANGES.md): the host can ask how often a live source was cut and
// refused. A round is a live refusal (403/429/509, or a text notice) followed by an accepted live
// answer. The reader is driven against a loopback origin that serves a body, refuses, and serves
// again, the shape measured on an Xtream panel at its cap.
import Foundation
import Testing
@testable import AetherEngine

@Suite("CRIVID FORK: live refusal rounds are counted", .offCooperativePool, .timeLimit(.minutes(2)))
struct CrividLiveDenialRoundTests {

    private static let packets = 800
    private static let body = CrividScriptedLiveOrigin.ts(packets: packets)

    /// Serves `middle` between two TS bodies, then TS for every later request. Reads through the
    /// first body and well into the next accepted one; the rounds counted for the origin.
    private static func rounds(_ middle: [CrividScriptedLiveOrigin.Response]) throws -> (rounds: Int, read: Int) {
        let origin = try #require(CrividScriptedLiveOrigin { index in
            if index >= 1, index <= middle.count { return middle[index - 1] }
            return .init(status: 200, body: body)
        })
        defer { origin.stop() }
        let reader = CrividScriptedLiveOrigin.liveReader(origin.url)
        defer { reader.markClosed(); reader.close() }
        try reader.open()
        let want = packets * 188 + 64 * 1024
        let read = CrividScriptedLiveOrigin.drain(reader, bytes: want)
        #expect(read >= want, "the reader did not get past the refusal: \(read) B")
        return (AetherEngine.recentLiveDenials(for: origin.url, within: 60), read)
    }

    @Test("a 403 mid-stream followed by an accepted answer is one round")
    func refusalThenAcceptIsOneRound() throws {
        #expect(try Self.rounds([.init(status: 403)]).rounds == 1)
    }

    @Test("several refusals in one outage are still one round")
    func outageIsOneRound() throws {
        #expect(try Self.rounds([.init(status: 403), .init(status: 509)]).rounds == 1)
    }

    @Test("a text notice (AE#925) is a refusal, and is not taken as the accept that closes the round")
    func textNoticeIsARefusalNotAnAccept() throws {
        // Without the notice counted: 0. With the notice's 200 taken as an accept: 2.
        #expect(try Self.rounds([.capNotice]).rounds == 1)
        #expect(try Self.rounds([.init(status: 403), .capNotice]).rounds == 1)
    }

    @Test("a 503 (a server down) is not a round")
    func serverDownIsNotARound() throws {
        #expect(try Self.rounds([.init(status: 503)]).rounds == 0)
    }

    @Test("an accepted answer with no refusal before it is not a round")
    func noRefusalIsNoRound() throws {
        #expect(try Self.rounds([]).rounds == 0)
    }

    @Test("the statuses that count")
    func denialStatuses() {
        #expect(AVIOReader.isLiveDenialStatus(403))
        #expect(AVIOReader.isLiveDenialStatus(429))
        #expect(AVIOReader.isLiveDenialStatus(509))
        #expect(!AVIOReader.isLiveDenialStatus(503))
        #expect(!AVIOReader.isLiveDenialStatus(200))
    }
}
