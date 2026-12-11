import Foundation
import CryptoKit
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
