import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto   // swift-crypto: 윈도우·리눅스에서 같은 API
#endif

public enum RemoteRole: String, Codable, Sendable { case mac, phone }

/// 프레임 = [1B 역할 0=mac 1=phone][8B seq big-endian][12B nonce][암호문+16B 태그], AAD = 앞 9바이트.
public enum RemoteCrypto {
    public enum Failure: Error { case tooShort, badRole, auth }

    public static func seal(_ plain: Data, key: SymmetricKey, sender: RemoteRole, seq: UInt64) throws -> Data {
        try seal(plain, key: key, sender: sender, seq: seq, nonce: Data(AES.GCM.Nonce()))
    }

    static func seal(_ plain: Data, key: SymmetricKey, sender: RemoteRole, seq: UInt64, nonce: Data) throws -> Data {
        let head = header(sender, seq)
        let box = try AES.GCM.seal(plain, using: key, nonce: AES.GCM.Nonce(data: nonce), authenticating: head)
        return head + nonce + box.ciphertext + box.tag
    }

    public static func open(_ frame: Data, key: SymmetricKey) throws -> (plain: Data, sender: RemoteRole, seq: UInt64) {
        let f = Data(frame)
        guard f.count >= 9 + 12 + 16 else { throw Failure.tooShort }
        let sender: RemoteRole
        switch f[0] { case 0: sender = .mac; case 1: sender = .phone; default: throw Failure.badRole }
        let seq = f[1..<9].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        let nonce = f[9..<21], body = f[21..<(f.count - 16)], tag = f[(f.count - 16)...]
        do {
            let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonce), ciphertext: body, tag: tag)
            let plain = try AES.GCM.open(box, using: key, authenticating: f[0..<9])
            return (plain, sender, seq)
        } catch { throw Failure.auth }
    }

    private static func header(_ r: RemoteRole, _ seq: UInt64) -> Data {
        var d = Data([r == .mac ? 0 : 1])
        for i in (0..<8).reversed() { d.append(UInt8((seq >> (UInt64(i) * 8)) & 0xff)) }
        return d
    }
}
