import KitchenMateKit
import SwiftUI

struct RootTabView: View {
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        TabView {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    ScrollView {
                        ContentUnavailableView(tab.title, systemImage: tab.systemImage)
                    }
                    .refreshable { await sync.refresh() }
                    .navigationTitle(tab.title)
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
