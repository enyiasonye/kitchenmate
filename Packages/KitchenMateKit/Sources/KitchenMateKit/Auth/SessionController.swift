import Foundation
import Observation

/// What the owner sees: signed in, signed out, or "Sign in again" after the app could not refresh.
public enum SessionState: Equatable, Sendable {
    case loading
    case signedOut
    case signedIn
    case needsReauth
}

public enum AuthBackendEvent: Equatable, Sendable {
    case signedIn
    /// The backend dropped the session. Also fires when a refresh fails permanently.
    case signedOut
}

/// Seam over Supabase Auth so session logic is testable without a network.
public protocol AuthBackend: Sendable {
    /// Whether a session is stored locally (no network).
    func hasStoredSession() async -> Bool
    func signInWithApple(idToken: String, nonce: String) async throws
    func signOut() async throws
    func events() -> AsyncStream<AuthBackendEvent>
}

/// Owns the signed-in state in the app. Only the app refreshes; the extension never builds one of these.
@MainActor @Observable
public final class SessionController {
    public private(set) var state: SessionState = .loading
    public private(set) var lastError: String?

    private let backend: any AuthBackend
    private var userInitiatedSignOut = false
    private var listener: Task<Void, Never>?

    public init(backend: any AuthBackend) {
        self.backend = backend
    }

    /// Restores the stored session and starts listening for backend events.
    public func start() async {
        let stream = backend.events()
        listener = Task { [weak self] in
            for await event in stream { self?.handle(event) }
        }
        state = await backend.hasStoredSession() ? .signedIn : .signedOut
    }

    public func signInWithApple(idToken: String, nonce: String) async {
        lastError = nil
        do {
            try await backend.signInWithApple(idToken: idToken, nonce: nonce)
            state = .signedIn
        } catch {
            lastError = error.localizedDescription
            if state != .needsReauth { state = .signedOut }
        }
    }

    public func signOut() async {
        userInitiatedSignOut = true
        defer { userInitiatedSignOut = false }
        try? await backend.signOut()
        state = .signedOut
    }

    func handle(_ event: AuthBackendEvent) {
        switch event {
        case .signedIn:
            state = .signedIn
        case .signedOut:
            if userInitiatedSignOut || state != .signedIn {
                state = .signedOut
            } else {
                state = .needsReauth
            }
        }
    }
}
