import Auth
import Foundation
import Supabase

public struct SupabaseAuthBackend: AuthBackend {
    private let client: SupabaseClient

    public init(client: SupabaseClient) { self.client = client }

    public func hasStoredSession() async -> Bool {
        (try? await client.auth.session) != nil || client.auth.currentSession != nil
    }

    public func signInWithApple(idToken: String, nonce: String) async throws {
        _ = try await client.auth.signInWithIdToken(
            credentials: .init(provider: .apple, idToken: idToken, nonce: nonce))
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
