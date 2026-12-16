import AuthenticationServices
import KitchenMateKit
import SwiftUI

struct SignInView: View {
    let session: SessionController
    @State private var nonce = ""

    private var copy: (title: String, message: String) {
        session.state == .needsReauth
            ? ("Sign in again", "Your session expired. Sign in with Apple to keep your recipes and groceries in sync.")
            : ("Welcome to KitchenMate", "Sign in with Apple to get started.")
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "fork.knife").font(.system(size: 56)).foregroundStyle(.tint)
            Text(copy.title).font(.title.bold())
            Text(copy.message).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if let error = session.lastError {
                Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer()
            SignInWithAppleButton(.signIn) { request in
                nonce = AppleNonce.random()
                request.requestedScopes = []
                request.nonce = AppleNonce.hashed(nonce)
            } onCompletion: { result in
                switch result {
                case .failure(let error):
                    if (error as? ASAuthorizationError)?.code != .canceled {
                        session.reportSignInFailure(error.localizedDescription)
                    }
                case .success(let auth):
                    guard let apple = auth.credential as? ASAuthorizationAppleIDCredential,
                          let tokenData = apple.identityToken,
                          let idToken = String(data: tokenData, encoding: .utf8)
                    else { return session.reportSignInFailure("Apple did not return an identity token.") }
                    let credential = AppleCredential(idToken: idToken, rawNonce: nonce)
                    Task { await session.signInWithApple(credential) }
                }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
        }
        .padding(24)
    }
}
