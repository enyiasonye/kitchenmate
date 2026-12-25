import KitchenMateKit
import SwiftUI

struct ItemsView: View {
    @Environment(SyncEngine.self) private var sync
    @State private var catalog = ItemCatalog()
    @State private var query = ""
    @State private var adding = false
    @State private var newName = ""
    @State private var error: String?

    var body: some View {
        let shown = catalog.suggestions(for: "", matching: query)
        List(shown) { item in
            // The destination travels with the link: this screen is itself pushed from Settings, and a
            // value destination declared here did not resolve on device.
            NavigationLink {
                ItemDetailView(id: item.id)
            } label: {
                VStack(alignment: .leading) {
                    Text(item.name)
                    if item.usuallyHave {
                        Text("Usually have").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .overlay {
            if shown.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView("No Items", systemImage: "carrot", description: Text("Add the things you buy."))
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .navigationTitle("Items")
        .searchable(text: $query)
        .refreshable { await sync.refresh() }
        .toolbar {
            Button("Add Item", systemImage: "plus") { newName = ""; adding = true }
        }
        .alert("New Item", isPresented: $adding) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                Task { _ = await attempt($error) { try await sync.createItem(named: newName) } }
            }
        }
        .itemErrorAlert($error)
        .task(id: sync.revision) { catalog = await sync.itemCatalog() }
    }
}
