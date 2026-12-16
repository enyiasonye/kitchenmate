import Foundation
import Supabase

public enum ProcessRole: Sendable {
    /// The app: refreshes tokens.
    case app
    /// Share extension / App Intent: reads the shared session, never refreshes.
    case reader
}

public struct SupabaseConfig: Sendable {
    public let url: URL
    public let publishableKey: String

    public init(url: URL, publishableKey: String) {
        self.url = url
        self.publishableKey = publishableKey
    }

    /// Reads `SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY` from the bundle's Info.plist.
    public init?(bundle: Bundle = .main) {
        guard let urlString = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
              let url = URL(string: urlString), let host = url.host, !host.hasPrefix("YOUR-"),
              let key = bundle.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String,
              !key.isEmpty
        else { return nil }
        self.init(url: url, publishableKey: key)
    }

    /// Keychain access group shared by the app, the share extension and the App Intent.
    public static func keychainAccessGroup(appIdentifierPrefix: String) -> String {
        appIdentifierPrefix + SharedIdentifiers.keychainAccessGroupSuffix
    }

    /// What the share extension / App Intent finds in the shared Keychain session. Never refreshes.
    public func readSharedSession(appIdentifierPrefix: String) async -> SharedSession {
        let client = makeClient(role: .reader, appIdentifierPrefix: appIdentifierPrefix)
        let session = client.auth.currentSession
        return SharedSessionReader.resolve(
            accessToken: session?.accessToken,
            expiresAt: session.map { Date(timeIntervalSince1970: $0.expiresAt) })
    }

    public func makeClient(role: ProcessRole, appIdentifierPrefix: String) -> SupabaseClient {
        SupabaseClient(
            supabaseURL: url,
            supabaseKey: publishableKey,
            options: .init(auth: .init(
                storage: KeychainLocalStorage(accessGroup: Self.keychainAccessGroup(appIdentifierPrefix: appIdentifierPrefix)),
                autoRefreshToken: role == .app,
                emitLocalSessionAsInitialSession: true
            ))
        )
    }
}
