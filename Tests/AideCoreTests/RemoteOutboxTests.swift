import Foundation
import Testing
@testable import AideCore

@Suite struct RemoteOutboxTests {
    @Test func outboxDeliversOnceAfterReconnect() {
        var o = RemoteOutbox()
        o.enqueue(.done(id: "r1", text: "끝"))
        #expect(o.drain() == [.message(.done(id: "r1", text: "끝"))])
        #expect(o.drain().count == 1)          // ack 전에는 다시 연결해도 또 보냄
        o.ack("r1")
        #expect(o.drain().isEmpty)
    }

    @Test func deltasAreNotQueued() {
        var o = RemoteOutbox()
        o.enqueue(.status(id: "r1", phase: "thinking"))
        o.enqueue(.delta(id: "r1", text: "반"))
        o.enqueue(.busy(id: "r2"))
        o.enqueue(.error(id: "r3", message: "x"))
        #expect(o.drain() == [.message(.busy(id: "r2")), .message(.error(id: "r3", message: "x"))])
    }

    @Test func capKeepsNewest20() {
        var o = RemoteOutbox()
        for i in 0..<25 { o.enqueue(.done(id: "r\(i)", text: "\(i)")) }
        let d = o.drain()
        #expect(d.count == 20)
        #expect(d.first == .message(.done(id: "r5", text: "5")))
        #expect(d.last == .message(.done(id: "r24", text: "24")))
    }

    @Test func fileUnitStaysTogether() {
        var o = RemoteOutbox()
        let start = RemoteMessage.fileStart(id: "f1", name: "a.pdf", size: 10, mime: "application/pdf", caption: nil)
        let path = URL(fileURLWithPath: "/tmp/a.pdf")
        o.enqueueFile(start: start, path: path)
        o.enqueue(.fileChunk(id: "f1", index: 0, data: Data([1])))   // 조각은 따로 쌓지 않는다
        o.enqueue(.fileEnd(id: "f1", chunks: 1, sha256: "ab"))
        o.enqueue(.done(id: "r1", text: "보냈어요"))
        #expect(o.drain() == [.file(start: start, path: path), .message(.done(id: "r1", text: "보냈어요"))])
        o.ack("f1")
        #expect(o.drain() == [.message(.done(id: "r1", text: "보냈어요"))])
    }
}
