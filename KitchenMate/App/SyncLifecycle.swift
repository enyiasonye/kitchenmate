import KitchenMateKit
import Observation
import SwiftUI

/// Ties the sync engine to sign-in state, foreground/background and connectivity.
@MainActor @Observable
final class SyncLifecycle {
    let engine: SyncEngine?
    private let connectivity = ConnectivityMonitor()
    private var signedIn = false

    init(engine: SyncEngine?) { self.engine = engine }

    /// Runs the first download (blocking) and keeps data fresh while signed in.
    func setSignedIn(_ value: Bool, phase: ScenePhase) async {
        signedIn = value
        guard let engine else { return }
        guard value else {
            engine.stopRealtime()
            connectivity.stop()
            return
        }
        await engine.start()
        if phase == .active { engine.startRealtime() } // a cold launch never fires an .active transition
        connectivity.start { Task { @MainActor in await engine.refresh() } }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        guard signedIn, let engine else { return }
        if phase == .active {
            engine.startRealtime()
            Task { await engine.refresh() }
        } else {
            engine.stopRealtime()
        }
    }
}
