import KitchenMateKit
import SwiftUI

struct SettingsView: View {
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        List {
            NavigationLink { ItemsView() } label: { Label("Items", systemImage: "carrot") }
        }
        .refreshable { await sync.refresh() }
    }
}
