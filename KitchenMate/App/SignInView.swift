import AuthenticationServices
import CryptoKit
import KitchenMateKit
import SwiftUI

struct SignInView: View {
    let session: SessionController
    @State private var nonce = ""

    private var title: String { session.state == .needsReauth ? "Sign in again" : "Welcome to KitchenMate" }
    private var message: String {
        session.state == .needsReauth
            ? "Your session expired. Sign in with Apple to keep your recipes and groceries in sync."
            : "Sign in with Apple to get started."
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "fork.knife").font(.system(size: 56)).foregroundStyle(.tint)
            Text(title).font(.title.bold())
            Text(message).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if let error = session.lastError {
                Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer()
            SignInWithAppleButton(.signIn) { request in
                nonce = Self.randomNonce()
                request.requestedScopes = []
                request.nonce = Self.sha256(nonce)
            } onCompletion: { result in
                guard case .success(let auth) = result,
                      let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                      let tokenData = credential.identityToken,
                      let idToken = String(data: tokenData, encoding: .utf8)
                else { return }
                let rawNonce = nonce
                Task { await session.signInWithApple(idToken: idToken, nonce: rawNonce) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
        }
        .padding(24)
    }

    private static func randomNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        precondition(SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
