import KitchenMateKit
import SwiftUI

struct RootTabView: View {
    @Environment(SyncEngine.self) private var sync

    var body: some View {
        TabView {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    content(for: tab)
                        .navigationTitle(tab.title)
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .reviewsSharedLists()
    }

    @ViewBuilder private func content(for tab: AppTab) -> some View {
        if tab == .settings {
            SettingsView()
        } else if tab == .groceries {
            GroceriesView()
        } else {
            ScrollView {
                ContentUnavailableView(tab.title, systemImage: tab.systemImage)
            }
            .refreshable { await sync.refresh() }
        }
    }
}
