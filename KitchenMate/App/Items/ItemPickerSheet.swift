import KitchenMateKit
import SwiftUI

/// Pick or create the Item an unresolved phrase names. The phrase is saved as an Alias.
struct ItemPickerSheet: View {
    let phrase: String
    var onPick: (UUID) -> Void = { _ in }

    @Environment(SyncEngine.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var catalog = ItemCatalog()
    @State private var query = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if !newName.isEmpty, catalog.match(newName) == nil {
                    Button("Create “\(newName)”", systemImage: "plus") {
                        finish { try await sync.createItem(named: newName, phrase: phrase) }
                    }
                }
                ForEach(catalog.suggestions(for: phrase, matching: query)) { item in
                    Button(item.name) {
                        finish {
                            // Text like "🎂" has nothing to remember as an Alias.
                            if !PhraseMatcher.normalize(phrase).isEmpty { try await sync.saveAlias(phrase, for: item.id) }
                            return item.id
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .disabled(saving)
            .searchable(text: $query, prompt: "Find or create an Item")
            .navigationTitle("“\(phrase)”")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .itemErrorAlert($error)
            .task(id: sync.revision) { catalog = await sync.itemCatalog() }
        }
    }

    /// What "Create" would call the new Item: the typed name, else the phrase itself.
    private var newName: String {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? phrase : typed
    }

    private func finish(_ pick: @escaping () async throws -> UUID) {
        saving = true
        Task {
            var picked: UUID?
            if await attempt($error, { picked = try await pick() }), let picked {
                onPick(picked)
                dismiss()
            }
            saving = false
        }
    }
}
