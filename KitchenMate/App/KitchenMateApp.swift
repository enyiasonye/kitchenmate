import KitchenMateKit
import SwiftUI

@main
struct KitchenMateApp: App {
    @State private var session: SessionController?
    @State private var lifecycle: SyncLifecycle?
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let session {
                    switch session.state {
                    case .loading: ProgressView()
                    case .signedIn: SyncGate(sync: lifecycle?.engine) { RootTabView() }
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
                lifecycle = SyncLifecycle(engine: SyncEngine.supabase(client: client))
                await controller.start()
            }
            .task(id: session?.state == .signedIn) {
                await lifecycle?.setSignedIn(session?.state == .signedIn, phase: scenePhase)
            }
            .onChange(of: scenePhase) { _, phase in lifecycle?.scenePhaseChanged(phase) }
        }
    }
}
