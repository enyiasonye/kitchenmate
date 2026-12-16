import Foundation
import Testing
@testable import KitchenMateKit

private final class FakeBackend: AuthBackend, @unchecked Sendable {
    var stored = false
    var signInError: Error?
    private var continuation: AsyncStream<AuthBackendEvent>.Continuation?

    func hasStoredSession() async -> Bool { stored }
    func signInWithApple(_ credential: AppleCredential) async throws {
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
    await c.signInWithApple(AppleCredential(idToken: "t", rawNonce: "n"))
    #expect(c.state == .signedIn)
}

@MainActor @Test func failedSignInStaysSignedOutWithError() async {
    struct Boom: Error {}
    let backend = FakeBackend(); backend.signInError = Boom()
    let c = SessionController(backend: backend)
    await c.start()
    await c.signInWithApple(AppleCredential(idToken: "t", rawNonce: "n"))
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
    await c.signInWithApple(AppleCredential(idToken: "t", rawNonce: "n"))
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

@MainActor @Test func reportedFailureShowsOnSignInScreen() async {
    let c = SessionController(backend: FakeBackend())
    await c.start()
    c.reportSignInFailure("Apple sign-in failed")
    #expect(c.lastError == "Apple sign-in failed")
    #expect(c.state == .signedOut)
}

@Test func nonceHashIsSha256Hex() {
    #expect(AppleNonce.hashed("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    #expect(AppleNonce.random().count == 64)
    #expect(AppleNonce.random() != AppleNonce.random())
}

@Test func placeholderConfigIsRejected() {
    let bundle = Bundle(for: PlaceholderMarker.self)
    #expect(SupabaseConfig(bundle: bundle) == nil)
}
private final class PlaceholderMarker {}
