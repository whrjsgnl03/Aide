import Foundation
import Security

enum Keychain {
    private static var cached: String?

    /// security add-generic-password -a aide -s aide-gemini-key 로 넣은 Gemini 키
    static var geminiKey: String? {
        if let cached { return cached }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: "aide-gemini-key",
                                kSecAttrAccount as String: "aide",
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let d = out as? Data, let s = String(data: d, encoding: .utf8), !s.isEmpty else { return nil }
        cached = s
        return s
    }
}
