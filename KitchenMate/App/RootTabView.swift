import KitchenMateKit
import SwiftUI

struct RootTabView: View {
    var body: some View {
        TabView {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    ContentUnavailableView(tab.title, systemImage: tab.systemImage)
                        .navigationTitle(tab.title)
                }
                .tabItem { Label(tab.title, systemImage: tab.systemImage) }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
