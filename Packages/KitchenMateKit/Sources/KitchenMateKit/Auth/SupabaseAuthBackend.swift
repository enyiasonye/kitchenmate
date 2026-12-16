import Auth
import Foundation
import Supabase

public struct SupabaseAuthBackend: AuthBackend {
    private let client: SupabaseClient

    public init(client: SupabaseClient) { self.client = client }

    public func hasStoredSession() async -> Bool {
        client.auth.currentSession != nil // local read; never needs the network, so offline launches stay signed in
    }

    public func signInWithApple(_ credential: AppleCredential) async throws {
        _ = try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: credential.idToken, nonce: credential.rawNonce))
    }

    public func signOut() async throws { try await client.auth.signOut() }

    public func events() -> AsyncStream<AuthBackendEvent> {
        let changes = client.auth.authStateChanges
        return AsyncStream { continuation in
            let task = Task {
                for await (event, _) in changes {
                    switch event {
                    case .signedIn: continuation.yield(.signedIn)
                    case .signedOut: continuation.yield(.signedOut)
                    default: break
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
