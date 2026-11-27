// CRIVID FORK, change 2 (CRIVID-CHANGES.md): the host can ask what a live origin last refused with.
// Upstream stamps a live refusal as a witness with no status, so without the change every question
// here answers nil. The reader is driven against a loopback origin, so the wiring in AVIOReader is
// covered, not only the budget.
import Foundation
import Testing
@testable import AetherEngine

@Suite("CRIVID FORK: the status a live origin refused with", .offCooperativePool, .timeLimit(.minutes(2)))
struct CrividOriginRefusalTests {

    @Test("a live open refused with 509 leaves 509")
    func refusedOpenLeavesItsStatus() async throws {
        let origin = try #require(CrividScriptedLiveOrigin { _ in .init(status: 509) })
        defer { origin.stop() }
        let reader = CrividScriptedLiveOrigin.liveReader(origin.url)
        defer { reader.markClosed(); reader.close() }
        _ = try? reader.open()
        try await waitFor { AetherEngine.recentOriginRefusal(for: origin.url, within: 30) != nil }
        #expect(AetherEngine.recentOriginRefusal(for: origin.url, within: 30) == 509)
        #expect(AetherEngine.recentOriginRefusal(for: origin.url, within: -1) == nil, "outside the window")
    }

    @Test("a live text notice (AE#925) leaves 509")
    func textNoticeLeavesTheCapStatus() async throws {
        let origin = try #require(CrividScriptedLiveOrigin { _ in .capNotice })
        defer { origin.stop() }
        let reader = CrividScriptedLiveOrigin.liveReader(origin.url)
        defer { reader.markClosed(); reader.close() }
        _ = try? reader.open()
        try await waitFor { AetherEngine.recentOriginRefusal(for: origin.url, within: 30) != nil }
        #expect(AetherEngine.recentOriginRefusal(for: origin.url, within: 30) == 509)
    }

    @Test("an accepted live answer after the refusal clears the status")
    func acceptedAnswerClearsTheStatus() async throws {
        let origin = try #require(CrividScriptedLiveOrigin { index in
            index == 0 ? .init(status: 200, body: CrividScriptedLiveOrigin.ts(packets: 800))
                : index == 1 ? .init(status: 509)
                : .init(status: 200, body: CrividScriptedLiveOrigin.ts(packets: 800))
        })
        defer { origin.stop() }
        let reader = CrividScriptedLiveOrigin.liveReader(origin.url)
        defer { reader.markClosed(); reader.close() }
        try reader.open()
        // Through the first body, the refusal and into the third answer.
        let read = CrividScriptedLiveOrigin.drain(reader, bytes: 800 * 188 + 64 * 1024)
        #expect(read >= 800 * 188 + 64 * 1024, "the reader did not get past the refusal: \(read) B")
        #expect(origin.requestCount >= 3)
        #expect(AetherEngine.recentOriginRefusal(for: origin.url, within: 30) == nil)
    }
}

/// One HTTP/1.1 response per connection (Connection: close), scripted by request index. Shared by
/// the CRIVID FORK suites.
final class CrividScriptedLiveOrigin: @unchecked Sendable {
    struct Response {
        var status: Int
        var body = Data()
        var contentType = "video/mp2t"

        static let capNotice = Response(
            status: 200,
            body: Data("CONNECTION LIMIT REACHED\nThis account is already streaming on another device.\n".utf8),
            contentType: "text/plain; charset=utf-8")
    }

    let port: UInt16
    private let listener: LoopbackListener
    private let respond: @Sendable (Int) -> Response
    private let lock = NSLock()
    private var count = 0

    init?(respond: @escaping @Sendable (Int) -> Response) {
        self.respond = respond
        guard let listener = LoopbackListener(backlog: 16) else { return nil }
        self.listener = listener
        port = listener.port
        listener.start { [weak self] conn in
            guard let self else { close(conn); return false }
            Thread.detachNewThread { [weak self] in self?.serve(conn) }
            return true
        }
    }

    func stop() { listener.stop() }

    var requestCount: Int { lock.withLock { count } }

    var url: URL { URL(string: "http://127.0.0.1:\(port)/live/u/p/1.ts")! }

    static func liveReader(_ url: URL) -> AVIOReader {
        AVIOReader(url: url, label: "live", prefetchEnabled: true, isLive: true, backoffScale: 0.02)
    }

    /// TS packets with the sync byte, more than the 64 KiB a short live body is judged by (7.71.2).
    static func ts(packets: Int) -> Data {
        var data = Data(capacity: packets * 188)
        for packet in 0..<packets {
            var p = [UInt8](repeating: UInt8(truncatingIfNeeded: packet), count: 188)
            p[0] = 0x47
            data.append(contentsOf: p)
        }
        return data
    }

    /// Reads until `bytes` came through or the reader fails; how many came.
    static func drain(_ reader: AVIOReader, bytes: Int) -> Int {
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64 * 1024)
        defer { buf.deallocate() }
        var total = 0
        while total < bytes {
            let n = reader.read(into: buf, size: Int32(min(64 * 1024, bytes - total)))
            if n <= 0 { break }
            total += Int(n)
        }
        return total
    }

    private func serve(_ conn: Int32) {
        defer { close(conn) }
        var request = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while request.range(of: Data("\r\n\r\n".utf8)) == nil {
            let n = read(conn, &buf, buf.count)
            guard n > 0 else { return }
            request.append(contentsOf: buf[0..<n])
            if request.count > 64 * 1024 { return }
        }
        let index: Int = lock.withLock { count += 1; return count - 1 }
        let r = respond(index)
        let head = "HTTP/1.1 \(r.status) \(r.status == 200 ? "OK" : "Status")\r\nContent-Type: \(r.contentType)\r\n"
            + "Content-Length: \(r.body.count)\r\nConnection: close\r\n\r\n"
        _ = head.withCString { write(conn, $0, strlen($0)) }
        r.body.withUnsafeBytes { raw in
            var offset = 0
            while offset < raw.count {
                let n = write(conn, raw.baseAddress!.advanced(by: offset), raw.count - offset)
                guard n > 0 else { return }
                offset += n
            }
        }
    }
}
