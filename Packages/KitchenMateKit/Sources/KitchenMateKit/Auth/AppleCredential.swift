import CryptoKit
import Foundation
import Security

/// An Apple identity token plus the raw nonce its request was hashed from.
public struct AppleCredential: Equatable, Sendable {
    public let idToken: String
    public let rawNonce: String

    public init(idToken: String, rawNonce: String) {
        self.idToken = idToken
        self.rawNonce = rawNonce
    }
}

public enum AppleNonce {
    /// A fresh random nonce; send `hashed(raw)` in the Apple request and the raw value to Supabase.
    public static func random() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess)
        return hex(bytes)
    }

    public static func hashed(_ raw: String) -> String {
        hex(Array(SHA256.hash(data: Data(raw.utf8))))
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
