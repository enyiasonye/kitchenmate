import KitchenMateKit
import SwiftUI

@main
struct KitchenMateApp: App {
    @State private var session: SessionController?

    var body: some Scene {
        WindowGroup {
            Group {
                if let session {
                    switch session.state {
                    case .loading: ProgressView()
                    case .signedIn: RootTabView()
                    case .signedOut, .needsReauth: SignInView(session: session)
                    }
                } else {
                    ContentUnavailableView(
                        "Supabase not configured", systemImage: "exclamationmark.triangle",
                        description: Text("Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in Config/Supabase.xcconfig."))
                }
            }
            .task {
                guard session == nil, let config = SupabaseConfig() else { return }
                let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String ?? ""
                let client = config.makeClient(role: .app, appIdentifierPrefix: prefix)
                let controller = SessionController(backend: SupabaseAuthBackend(client: client))
                session = controller
                await controller.start()
            }
        }
    }
}
