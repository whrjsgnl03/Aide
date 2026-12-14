import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Testing
@testable import AideCore

private struct Vectors: Decodable {
    struct Frame: Decodable { let role: String; let seq: UInt64; let nonceHex: String; let plainUtf8: String; let frameB64: String }
    struct Msg: Decodable { let json: String; let kind: String }
    let secretB64: String, roomId: String, macToken: String, phoneToken: String, keyHex: String
    let frame: Frame
    let messages: [Msg]
    static func load() throws -> Vectors {
        let url = Bundle.module.url(forResource: "Fixtures/remote-vectors", withExtension: "json")!
        return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
    }
}

private func hex(_ s: String) -> Data {
    var d = Data(); var i = s.startIndex
    while i < s.endIndex { let j = s.index(i, offsetBy: 2); d.append(UInt8(s[i..<j], radix: 16)!); i = j }
    return d
}

private let relay = URL(string: "wss://relay.example.dev")!

@Suite struct RemoteProtocolTests {
    @Test func qrRoundTrip() throws {
        let p = RemotePairing.generate(relay: relay)
        #expect(p.secret.count == 32)
        #expect(RemotePairing(qr: p.qr) == p)
        #expect(p.qr.hasPrefix("aide://pair?v=1&k="))
        #expect(RemotePairing(qr: p.qr.replacingOccurrences(of: "v=1", with: "v=2")) == nil)
        #expect(RemotePairing(qr: "aide://pair?v=1&k=!!!&r=wss://x") == nil)
        #expect(RemotePairing(qr: "https://pair?v=1") == nil)
    }

    @Test func derivationMatchesVectors() throws {
        let v = try Vectors.load()
        let p = RemotePairing(secret: Data(base64Encoded: v.secretB64)!, relay: relay)
        #expect(p.roomId == v.roomId)
        #expect(p.macToken == v.macToken)
        #expect(p.phoneToken == v.phoneToken)
        #expect(p.key.withUnsafeBytes { Data($0) } == hex(v.keyHex))
    }

    @Test func openFixedVector() throws {
        let v = try Vectors.load()
        let key = SymmetricKey(data: hex(v.keyHex))
        let o = try RemoteCrypto.open(Data(base64Encoded: v.frame.frameB64)!, key: key)
        #expect(String(decoding: o.plain, as: UTF8.self) == v.frame.plainUtf8)
        #expect(o.sender == .phone)
        #expect(o.seq == v.frame.seq)
        let resealed = try RemoteCrypto.seal(Data(v.frame.plainUtf8.utf8), key: key, sender: .phone, seq: v.frame.seq,
                                             nonce: hex(v.frame.nonceHex))
        #expect(resealed.base64EncodedString() == v.frame.frameB64)
    }

    @Test func sealOpenRoundTrip() throws {
        let key = SymmetricKey(size: .bits256)
        let f = try RemoteCrypto.seal(Data("hello".utf8), key: key, sender: .mac, seq: 42)
        let o = try RemoteCrypto.open(f, key: key)
        #expect(o.plain == Data("hello".utf8))
        #expect(o.sender == .mac)
        #expect(o.seq == 42)
    }

    @Test func openRejectsTamper() throws {
        let key = SymmetricKey(size: .bits256)
        var f = try RemoteCrypto.seal(Data("hello".utf8), key: key, sender: .mac, seq: 1)
        var g = f
        g[g.count - 1] ^= 0x01
        #expect(throws: (any Error).self) { try RemoteCrypto.open(g, key: key) }
        f[0] = 1   // claim to be the phone
        #expect(throws: (any Error).self) { try RemoteCrypto.open(f, key: key) }
        #expect(throws: (any Error).self) { try RemoteCrypto.open(Data([0, 1, 2]), key: key) }
    }

    @Test func messagesDecodeVectorsAndRoundTrip() throws {
        let v = try Vectors.load()
        let expected: [String: RemoteMessage] = [
            "ask": .ask(id: "a1", text: "안녕", spoken: true),
            "fileEnd": .fileEnd(id: "f1", chunks: 3, sha256: "ab"),
            "fileChunk": .fileChunk(id: "f1", index: 0, data: Data([0, 1, 2])),
            "history": .history(messages: [.init(id: "m1", role: "user", text: "hi", date: 1_796_980_000_000)]),
        ]
        for m in v.messages {
            let decoded = try RemoteMessage.decode(Data(m.json.utf8))
            #expect(decoded == expected[m.kind])
            #expect(try RemoteMessage.decode(decoded.encoded()) == decoded)
        }
    }

    @Test func chunksStayUnderFrameLimit() throws {
        let data = Data((0..<(1024 * 1024)).map { UInt8($0 & 0xff) })
        let parts = RemoteChunker.chunks(of: data)
        #expect(parts.reduce(Data(), +) == data)
        let key = SymmetricKey(size: .bits256)
        for (i, p) in parts.enumerated() {
            let frame = try RemoteCrypto.seal(RemoteMessage.fileChunk(id: "f", index: i, data: p).encoded(), key: key, sender: .mac, seq: UInt64(i))
            #expect(frame.count < RemoteChunker.maxFrame)
        }
    }
}

@Suite struct SendToPhoneTests {
    private func tmp() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("aide-stp-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    @Test func sendToPhoneRejectsMissing() {
        let e = AideTools.validateSendToPhone(path: "/nope/없는파일.pdf")
        #expect(e == "파일이 없어요: /nope/없는파일.pdf")
    }

    @Test func sendToPhoneRejectsFolder() {
        let d = tmp()
        #expect(AideTools.validateSendToPhone(path: d.path) == "폴더는 못 보내요. 압축해서 보내 주세요")
    }

    @Test func sendToPhoneRejectsOver100MB() throws {
        let f = tmp().appendingPathComponent("big.bin")
        FileManager.default.createFile(atPath: f.path, contents: nil)
        let h = try FileHandle(forWritingTo: f)
        try h.truncate(atOffset: UInt64(150 * 1024 * 1024))
        try h.close()
        #expect(AideTools.validateSendToPhone(path: f.path) == "100MB 가 넘어서 못 보내요 (150MB)")
    }

    @Test func sendToPhoneAcceptsScreenshotLiteral() throws {
        #expect(AideTools.validateSendToPhone(path: "screenshot") == nil)
        let f = tmp().appendingPathComponent("a.txt")
        try Data("hi".utf8).write(to: f)
        #expect(AideTools.validateSendToPhone(path: f.path) == nil)
        #expect(AideTools.validateSendToPhone(path: "상대/경로.txt") != nil)
    }

    @Test func allToolsIncludesSendToPhone() {
        #expect(ChromeMCP.allTools.contains { $0["name"] as? String == "aide_send_to_phone" })
    }

    @Test func sendToPhoneGoesToHubAfterValidation() throws {
        var forwarded: [String] = []
        let call: (String, [String: Any]) -> ChromeMCP.CallResult = { n, _ in forwarded.append(n); return .init(text: "보냈어요", isError: false) }
        let bad = #"{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"aide_send_to_phone","arguments":{"path":"/nope/x"}}}"#
        let r1 = ChromeMCP.handle(line: bad, call: call) ?? ""
        #expect(forwarded.isEmpty)
        #expect(r1.contains("파일이 없어요"))
        let ok = #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"aide_send_to_phone","arguments":{"path":"screenshot"}}}"#
        let r2 = ChromeMCP.handle(line: ok, call: call) ?? ""
        #expect(forwarded == ["aide_send_to_phone"])
        #expect(r2.contains("보냈어요"))
    }
}

@Suite struct RemoteScreenTests {
    @Test func screenshotUnavailableReason() {
        #expect(RemoteScreen.unavailableReason(hasDisplay: true, hasPermission: true) == nil)
        let noPerm = RemoteScreen.unavailableReason(hasDisplay: true, hasPermission: false) ?? ""
        #expect(noPerm.contains("화면 기록") || noPerm.contains("Screen Recording"))
        let lid = RemoteScreen.unavailableReason(hasDisplay: false, hasPermission: true) ?? ""
        #expect(lid.contains("뚜껑") || lid.contains("lid"))
        #expect(lid.contains("파일") || lid.contains("files"))
    }

    @Test func seqStartsAboveAnyEarlierConnection() {
        var a = RemoteSeq(now: Date(timeIntervalSince1970: 1000))
        let first = a.next(); _ = a.next()
        var b = RemoteSeq(now: Date(timeIntervalSince1970: 1001))
        let second = b.next()
        #expect(second > first + 1)
        var r = RemoteReplayGuard()
        let results = [r.accept(5), r.accept(5), r.accept(4), r.accept(9)]
        #expect(results == [true, false, false, true])
    }
}
