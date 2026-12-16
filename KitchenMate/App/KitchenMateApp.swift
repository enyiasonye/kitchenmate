import KitchenMateKit
import SwiftData
import SwiftUI

@main
struct KitchenMateApp: App {
    @State private var session: SessionController?
    @State private var sync: SyncEngine?
    @State private var connectivity = ConnectivityMonitor()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let session {
                    switch session.state {
                    case .loading: ProgressView()
                    case .signedIn: SyncGate(sync: sync) { RootTabView() }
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
                if let container = try? SyncStoreFactory.makeContainer() {
                    sync = SyncEngine(store: SwiftDataSyncStore(modelContainer: container), remote: SupabaseRemote(client: client))
                }
                await controller.start()
            }
            .task(id: session?.state == .signedIn) {
                guard session?.state == .signedIn, let sync else { return }
                await sync.bootstrapAndStart()
                if scenePhase == .active { sync.startRealtime() } // cold launch is already .active
                connectivity.start { Task { @MainActor in await sync.refresh() } }
            }
            .onChange(of: scenePhase) { _, phase in
                guard session?.state == .signedIn, let sync else { return }
                if phase == .active {
                    sync.startRealtime()
                    Task { await sync.refresh() }
                } else {
                    sync.stopRealtime()
                }
            }
        }
    }
}
