import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto   // swift-crypto: 윈도우·리눅스에서 같은 API
#endif

/// 맥과 폰이 QR 한 번으로 나눠 가지는 비밀. 방 번호·토큰·암호 키는 모두 이 비밀에서 나온다.
public struct RemotePairing: Equatable, Sendable {
    public let secret: Data      // 32바이트
    public let relay: URL

    public init(secret: Data, relay: URL) {
        self.secret = secret
        self.relay = relay
    }

    public static func generate(relay: URL) -> RemotePairing {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return RemotePairing(secret: Data(bytes), relay: relay)
    }

    /// `aide://pair?v=1&k=<b64url>&r=<url-encoded relay>`
    public init?(qr: String) {
        guard let c = URLComponents(string: qr), c.scheme == "aide", c.host == "pair" else { return nil }
        let items = Dictionary((c.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        guard items["v"] == "1", let k = items["k"], let secret = Self.base64URLDecode(k), secret.count == 32,
              let r = items["r"], let relay = URL(string: r), relay.scheme == "wss" || relay.scheme == "ws"
        else { return nil }
        self.init(secret: secret, relay: relay)
    }

    public var qr: String {
        var c = URLComponents()
        c.scheme = "aide"; c.host = "pair"
        c.queryItems = [.init(name: "v", value: "1"),
                        .init(name: "k", value: Self.base64URLEncode(secret)),
                        .init(name: "r", value: relay.absoluteString)]
        // URLComponents 는 ':' '/' 를 쿼리에서 그대로 둔다 → 확실히 인코딩
        c.percentEncodedQuery = c.queryItems!.map { "\($0.name)=\(Self.formEncode($0.value ?? ""))" }.joined(separator: "&")
        return c.string!
    }

    public var roomId: String { Self.hex(derive("room").prefix(16)) }
    public var macToken: String { Self.hex(derive("mac").prefix(16)) }
    public var phoneToken: String { Self.hex(derive("phone").prefix(16)) }
    public var key: SymmetricKey { SymmetricKey(data: derive("key")) }

    private func derive(_ info: String) -> Data {
        let k = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret),
                                       salt: Data("aide-remote-v1".utf8),
                                       info: Data(info.utf8), outputByteCount: 32)
        return k.withUnsafeBytes { Data($0) }
    }

    static func hex<D: Sequence>(_ d: D) -> String where D.Element == UInt8 {
        d.map { String(format: "%02x", $0) }.joined()
    }
    static func base64URLEncode(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func base64URLDecode(_ s: String) -> Data? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }
    private static func formEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}
