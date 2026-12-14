import Foundation
import Testing
@testable import AideCore

/// 윈도우·리눅스판 폰 연결: 중계 서버와의 WebSocket 은 창(Electron)이, 암호·대화 규칙은 aide-core 가 (맥 RemoteBridge 와 같음)
@MainActor @Suite struct CoreRemoteTests {
    typealias Rig = CoreAutomationTests.Rig
    let pairing = RemotePairing(secret: Data(repeating: 7, count: 32), relay: URL(string: "wss://relay.example")!)

    func setUp(_ r: Rig) {
        r.server.handle(line: #"{"t":"remote","qr":"\#(pairing.qr)"}"#)
        r.server.handle(line: #"{"t":"relayOpen"}"#)
    }
    func phone(_ r: Rig, _ m: RemoteMessage, seq: UInt64) throws {
        let f = try RemoteCrypto.seal(try m.encoded(), key: pairing.key, sender: .phone, seq: seq)
        r.server.handle(line: #"{"t":"relayIn","b64":"\#(f.base64EncodedString())"}"#)
    }
    /// 창이 중계로 보낸 암호 프레임들을 열어 본다
    func toPhone(_ r: Rig) throws -> [RemoteMessage] {
        try r.of("relayOut").map {
            let o = try RemoteCrypto.open(Data(base64Encoded: $0["b64"] as! String)!, key: pairing.key)
            #expect(o.sender == .mac)
            return try RemoteMessage.decode(o.plain)
        }
    }

    @Test func pairingTellsTheWindowWhereToConnect() throws {
        let r = Rig()
        setUp(r)
        let c = try #require(r.of("relayConnect").last)
        #expect(c["url"] as? String == "wss://relay.example/v1/room/\(pairing.roomId)?role=mac")
        #expect(c["auth"] as? String == "Bearer \(pairing.macToken)")
        #expect(r.of("relaySend").contains { ($0["text"] as? String)?.contains("presence") == true })
    }

    @Test func phoneQuestionIsAnsweredOverTheRelayAndNotReadAloud() throws {
        let r = Rig()
        setUp(r)
        try phone(r, .hello(lastSeen: nil), seq: 1)
        #expect(try toPhone(r).contains { if case .history = $0 { return true }; return false })
        try phone(r, .ask(id: "p1", text: "오늘 날씨", spoken: false), seq: 2)
        #expect(r.b.sent.last?.contains("오늘 날씨") == true)
        r.b.emit(.messageStarted); r.b.emit(.textDelta("맑아요. 기온은 20도예요.")); r.b.emit(.turnFinished)
        #expect(try toPhone(r).contains { if case .done(let id, let t) = $0 { return id == "p1" && t.contains("맑아요") }; return false })
        #expect(r.of("speak").isEmpty)   // 폰 턴은 PC 에서 소리 없음 (맥과 같음)
        #expect(r.of("relaySend").contains { ($0["text"] as? String)?.contains("notify") == true })   // 폰이 밖이면 푸시
        #expect(r.of("remoteState").last?["phone"] as? Bool == true)
    }

    @Test func replayedOrForeignFramesAreDropped() throws {
        let r = Rig()
        setUp(r)
        try phone(r, .ask(id: "p1", text: "한 번", spoken: false), seq: 5)
        r.b.emit(.messageStarted); r.b.emit(.textDelta("응")); r.b.emit(.turnFinished)
        let before = r.b.sent.count
        try phone(r, .ask(id: "p2", text: "되풀이", spoken: false), seq: 5)   // 같은 순번
        let other = RemotePairing(secret: Data(repeating: 9, count: 32), relay: pairing.relay)
        let f = try RemoteCrypto.seal(try RemoteMessage.ask(id: "p3", text: "남의 열쇠", spoken: false).encoded(), key: other.key, sender: .phone, seq: 99)
        r.server.handle(line: #"{"t":"relayIn","b64":"\#(f.base64EncodedString())"}"#)
        #expect(r.b.sent.count == before)
    }

    @Test func newPairingIsMadeByTheCoreAndScreenshotsGoThroughTheWindow() throws {
        let r = Rig()
        r.server.handle(line: #"{"t":"pairNew","relay":"wss://relay.example"}"#)
        let qr = try #require(r.of("pairing").last?["qr"] as? String)
        let p = try #require(RemotePairing(qr: qr))
        #expect(r.of("relayConnect").last?["auth"] as? String == "Bearer \(p.macToken)")
        r.server.handle(line: #"{"t":"relayOpen"}"#)
        let f = try RemoteCrypto.seal(try RemoteMessage.screenshotRequest(id: "s1").encoded(), key: p.key, sender: .phone, seq: 1)
        r.server.handle(line: #"{"t":"relayIn","b64":"\#(f.base64EncodedString())"}"#)
        #expect(r.of("phoneShot").last?["id"] as? String == "s1")
        let jpg = Data(repeating: 0xAB, count: 200 * 1024)   // 조각 두 개
        r.server.handle(line: #"{"t":"phoneFile","id":"s1","name":"screen.jpg","mime":"image/jpeg","b64":"\#(jpg.base64EncodedString())"}"#)
        let sent = try RemotePairing(qr: qr).map { k in try r.of("relayOut").map { try RemoteMessage.decode(RemoteCrypto.open(Data(base64Encoded: $0["b64"] as! String)!, key: k.key).plain) } } ?? []
        #expect(sent.contains { if case .fileStart(let id, _, let size, _, _) = $0 { return id == "s1" && size == jpg.count }; return false })
        #expect(sent.filter { if case .fileChunk = $0 { return true }; return false }.count == 2)
        #expect(sent.contains { if case .fileEnd(let id, let n, _) = $0 { return id == "s1" && n == 2 }; return false })
    }

    @Test func unpairClosesTheConnection() {
        let r = Rig()
        setUp(r)
        r.server.handle(line: #"{"t":"remote","qr":null}"#)
        #expect(!r.of("relayClose").isEmpty)
    }
}
