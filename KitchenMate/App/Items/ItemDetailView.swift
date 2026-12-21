import KitchenMateKit
import SwiftUI

struct ItemDetailView: View {
    let id: UUID

    @Environment(SyncEngine.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var catalog = ItemCatalog()
    @State private var name = ""
    /// The last name read from the mirror, so a reload never overwrites what is being typed.
    @State private var savedName = ""
    @State private var addingAlias = false
    @State private var editing: Alias?
    @State private var moving: Alias?
    @State private var phrase = ""
    @State private var merging = false
    @State private var mergeTarget: Item?
    @State private var deleting = false
    @State private var error: String?

    var body: some View {
        Form {
            if let item = catalog.item(id) {
                Section("Name") {
                    TextField("Name", text: $name)
                        .onSubmit { Task { await rename() } }
                }
                Section {
                    Toggle("Usually have", isOn: Binding(
                        get: { item.usuallyHave },
                        set: { value in Task { await sync.setUsuallyHave(value, item: id) } }))
                } footer: {
                    Text("Starts unticked when adding to groceries.")
                }
                aliasSection
                Section {
                    Button("Merge into…") { merging = true }
                        .disabled(catalog.items.count < 2)
                    Button("Delete Item", role: .destructive) { deleting = true }
                }
                .disabled(sync.actionsInFlight > 0)
            }
        }
        .navigationTitle(catalog.item(id)?.name ?? "Item")
        .navigationBarTitleDisplayMode(.inline)
        .overlay { if sync.actionsInFlight > 0 { ProgressView() } }
        .task(id: sync.revision) { await reload() }
        .alert("New alias", isPresented: $addingAlias) {
            TextField("Phrase", text: $phrase)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                Task { _ = await attempt($error) { try await sync.addAlias(phrase, to: id) } }
            }
        }
        .alert("Edit alias", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
               presenting: editing) { alias in
            TextField("Phrase", text: $phrase)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                Task { _ = await attempt($error) { try await sync.editAlias(alias.id, phrase: phrase) } }
            }
        }
        .sheet(item: $moving) { alias in
            ItemChooser(title: "Move “\(alias.phrase)”", catalog: catalog, excluding: id) { target in
                Task { await sync.moveAlias(alias.id, to: target.id) }
            }
        }
        .sheet(isPresented: $merging) {
            ItemChooser(title: "Merge into", catalog: catalog, excluding: id) { mergeTarget = $0 }
        }
        .confirmationDialog(
            "Merge into \(mergeTarget?.name ?? "")?",
            isPresented: Binding(get: { mergeTarget != nil }, set: { if !$0 { mergeTarget = nil } }),
            titleVisibility: .visible, presenting: mergeTarget
        ) { target in
            Button("Merge") {
                Task { if await attempt($error, { try await sync.mergeItem(id, into: target.id) }) { dismiss() } }
            }
        } message: { target in
            Text("Aliases and Grocery List entries move to \(target.name). This Item is deleted.")
        }
        .confirmationDialog("Delete this Item?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete Item", role: .destructive) {
                Task { if await attempt($error, { try await sync.deleteItem(id) }) { dismiss() } }
            }
        } message: {
            Text("Its phrases become unresolved.")
        }
        .itemErrorAlert($error)
        .onDisappear { Task { await rename() } }
    }

    private var aliasSection: some View {
        Section("Aliases") {
            ForEach(catalog.aliases(of: id)) { alias in
                Button(alias.phrase) { phrase = alias.phrase; editing = alias }
                    .foregroundStyle(.primary)
                    .swipeActions {
                        Button("Delete", role: .destructive) { Task { await sync.deleteAlias(alias.id) } }
                        Button("Move") { moving = alias }
                    }
                    .contextMenu {
                        Button("Move to…", systemImage: "arrow.right") { moving = alias }
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Task { await sync.deleteAlias(alias.id) }
                        }
                    }
            }
            Button("Add alias", systemImage: "plus") { phrase = ""; addingAlias = true }
        }
    }

    private func reload() async {
        catalog = await sync.itemCatalog()
        guard let current = catalog.item(id)?.name, current != savedName else { return }
        if name == savedName { name = current }
        savedName = current
    }

    private func rename() async {
        // A merged or deleted Item has nothing left to rename.
        guard name != savedName, await sync.itemCatalog().item(id) != nil else { return }
        if await attempt($error, { try await sync.renameItem(id, to: name) }) {
            savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            name = savedName
        } else {
            name = savedName
        }
    }
}

/// Choose another Item, searchable by name or Alias.
private struct ItemChooser: View {
    let title: String
    let catalog: ItemCatalog
    let excluding: UUID
    let onPick: (Item) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(catalog.suggestions(for: "", matching: query).filter { $0.id != excluding }) { item in
                Button(item.name) { dismiss(); onPick(item) }
                    .foregroundStyle(.primary)
            }
            .searchable(text: $query)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }
}
