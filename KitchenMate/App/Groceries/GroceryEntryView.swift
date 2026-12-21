import KitchenMateKit
import SwiftUI

struct GroceryEntryView: View {
    let id: UUID

    @Environment(SyncEngine.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var entry: GroceryEntry?
    @State private var picking = false
    @State private var error: String?

    var body: some View {
        Form {
            if let entry {
                Section {
                    Stepper("Buy \(entry.buyCount)", value: Binding(
                        get: { entry.buyCount },
                        set: { count in Task { await sync.setBuyCount(count, entry: id) } }), in: GroceryEntry.buyCounts)
                    Toggle("Ticked", isOn: Binding(
                        get: { entry.ticked },
                        set: { ticked in Task { await sync.setTicked(ticked, entry: id) } }))
                    if let sent = entry.quantityLastSent {
                        LabeledContent("Last sent", value: "\(sent)")
                    }
                }
                if entry.itemId == nil {
                    Section { Button("Choose Item") { picking = true } }
                }
                if !entry.sources.isEmpty {
                    Section("From") {
                        ForEach(entry.sources) { source in
                            LabeledContent(source.title, value: source.amountText ?? "")
                        }
                    }
                }
                Section {
                    Button("Remove from list", role: .destructive) {
                        Task { await sync.removeEntry(id); dismiss() }
                    }
                }
            }
        }
        .navigationTitle(entry?.name ?? "Entry")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $picking) {
            ItemPickerSheet(phrase: entry?.name ?? "") { item in
                Task { _ = await attempt($error) { try await sync.resolveEntry(id, to: item) } }
            }
        }
        .itemErrorAlert($error)
        .task(id: sync.revision) {
            let found = await sync.groceryList().entry(id)
            // Cleared, removed or merged into another entry.
            if found == nil, entry != nil { dismiss() }
            entry = found
        }
    }
}

private extension GrocerySource {
    var title: String {
        if let label { return label }
        return switch kind {
        case .recipe: recipeRemoved ? "Removed recipe" : "Recipe"
        case .reminder: "Reminders"
        case .cookidoo: "Cookidoo"
        case .assistant: "Assistant"
        case .manual: "Added by you"
        }
    }
}
