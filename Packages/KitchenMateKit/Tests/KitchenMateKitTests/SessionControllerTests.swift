import Foundation
import Testing
@testable import KitchenMateKit

private final class FakeBackend: AuthBackend, @unchecked Sendable {
    var stored = false
    var signInError: Error?
    private var continuation: AsyncStream<AuthBackendEvent>.Continuation?

    func hasStoredSession() async -> Bool { stored }
    func signInWithApple(idToken: String, nonce: String) async throws {
        if let signInError { throw signInError }
        stored = true
    }
    func signOut() async throws { stored = false; continuation?.yield(.signedOut) }
    func events() -> AsyncStream<AuthBackendEvent> {
        AsyncStream { continuation = $0 }
    }
    func emit(_ e: AuthBackendEvent) { continuation?.yield(e) }
}

@MainActor @Test func startsSignedInWhenSessionStored() async {
    let backend = FakeBackend(); backend.stored = true
    let c = SessionController(backend: backend)
    await c.start()
    #expect(c.state == .signedIn)
}

@MainActor @Test func startsSignedOutWithoutSession() async {
    let c = SessionController(backend: FakeBackend())
    await c.start()
    #expect(c.state == .signedOut)
}

@MainActor @Test func signInMovesToSignedIn() async {
    let c = SessionController(backend: FakeBackend())
    await c.start()
    await c.signInWithApple(idToken: "t", nonce: "n")
    #expect(c.state == .signedIn)
}

@MainActor @Test func failedSignInStaysSignedOutWithError() async {
    struct Boom: Error {}
    let backend = FakeBackend(); backend.signInError = Boom()
    let c = SessionController(backend: backend)
    await c.start()
    await c.signInWithApple(idToken: "t", nonce: "n")
    #expect(c.state == .signedOut)
    #expect(c.lastError != nil)
}

@MainActor @Test func backendDroppingSessionWhileSignedInNeedsReauth() async {
    let backend = FakeBackend(); backend.stored = true
    let c = SessionController(backend: backend)
    await c.start()
    c.handle(.signedOut)
    #expect(c.state == .needsReauth)
}

@MainActor @Test func userSignOutIsNotReauth() async {
    let backend = FakeBackend(); backend.stored = true
    let c = SessionController(backend: backend)
    await c.start()
    await c.signOut()
    #expect(c.state == .signedOut)
}

@MainActor @Test func signingInAgainClearsReauth() async {
    let backend = FakeBackend(); backend.stored = true
    let c = SessionController(backend: backend)
    await c.start()
    c.handle(.signedOut)
    await c.signInWithApple(idToken: "t", nonce: "n")
    #expect(c.state == .signedIn)
}

@Test func sharedSessionReaderDecisions() {
    let now = Date(timeIntervalSince1970: 1_000)
    #expect(SharedSessionReader.resolve(accessToken: nil, expiresAt: nil, now: now) == .none)
    #expect(SharedSessionReader.resolve(accessToken: "a", expiresAt: now.addingTimeInterval(600), now: now) == .valid(accessToken: "a"))
    #expect(SharedSessionReader.resolve(accessToken: "a", expiresAt: now.addingTimeInterval(10), now: now) == .expired)
    #expect(SharedSessionReader.resolve(accessToken: "a", expiresAt: now.addingTimeInterval(-5), now: now) == .expired)
}

@Test func keychainAccessGroupUsesTeamPrefix() {
    #expect(SupabaseConfig.keychainAccessGroup(appIdentifierPrefix: "2XF9ZJU79J.") == "2XF9ZJU79J.com.roehaus.kitchenmate.shared")
}
