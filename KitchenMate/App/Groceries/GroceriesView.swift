import KitchenMateKit
import SwiftUI

struct GroceriesView: View {
    @Environment(SyncEngine.self) private var sync
    @State private var list = GroceryList()
    @State private var adding = false
    @State private var newText = ""
    @State private var picking: GroceryEntry?
    @State private var detailEntry: UUID?
    @State private var finishing = false
    @State private var pasting = false
    @State private var error: String?

    var body: some View {
        List {
            ForEach(list.sections, id: \.section) { group in
                Section(group.section.title) {
                    ForEach(group.entries) { row($0) }
                }
            }
        }
        // One column, even unfolded.
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground))
        .overlay {
            if list.entries.isEmpty {
                ContentUnavailableView("Nothing to buy", systemImage: "cart", description: Text("Add what you need."))
                    .allowsHitTesting(false)
            }
            if sync.actionsInFlight > 0 { ProgressView() }
        }
        .refreshable { await sync.refresh() }
        .toolbar {
            Button("Add", systemImage: "plus") { adding = true }
            Menu("More", systemImage: "ellipsis") {
                Button("Paste Cookidoo list", systemImage: "doc.on.clipboard") { pasting = true }
                Button("Done shopping", systemImage: "checkmark.circle") { finishing = true }
                    .disabled(!list.entries.contains { $0.ticked || $0.pushState == .sent })
                Button("Remove unused", systemImage: "trash") { Task { await sync.removeUnused() } }
                    .disabled(list.unused.isEmpty)
            }
            .disabled(sync.actionsInFlight > 0)
        }
        .alert("Add to Grocery List", isPresented: $adding) {
            TextField("Milk", text: $newText)
            Button("Cancel", role: .cancel) { newText = "" }
            Button("Add") {
                // A failed add keeps the text for the next try.
                Task { if await attempt($error, { try await sync.addGroceryEntry(newText) }) { newText = "" } }
            }
        }
        .confirmationDialog("Done shopping?", isPresented: $finishing, titleVisibility: .visible) {
            Button("Clear ticked and sent") {
                Task { _ = await attempt($error) { try await sync.doneShopping() } }
            }
        } message: {
            Text("Your HEB cart is not changed.")
        }
        .sheet(isPresented: $pasting) { PasteCookidooSheet() }
        .sheet(item: $picking) { entry in
            ItemPickerSheet(phrase: entry.name) { item in
                Task { _ = await attempt($error) { try await sync.resolveEntry(entry.id, to: item) } }
            }
        }
        .navigationDestination(item: $detailEntry) { GroceryEntryView(id: $0) }
        .itemErrorAlert($error)
        .task(id: sync.revision) { list = await sync.groceryList() }
    }

    private func row(_ entry: GroceryEntry) -> some View {
        HStack(spacing: 12) {
            Button {
                Task { await sync.setTicked(!entry.ticked, entry: entry.id) }
            } label: {
                Image(systemName: entry.ticked ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
            }
            .accessibilityLabel(entry.ticked ? "Untick \(entry.name)" : "Tick \(entry.name)")

            Button {
                if entry.itemId == nil { picking = entry } else { detailEntry = entry.id }
            } label: {
                HStack {
                    VStack(alignment: .leading) {
                        Text(entry.name).strikethrough(entry.ticked)
                        ForEach(entry.notes, id: \.self) { note in
                            Text(note).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if entry.buyCount > 1 {
                        Text("×\(entry.buyCount)").foregroundStyle(.secondary)
                    }
                }
                .contentShape(.rect)
            }
            .foregroundStyle(.primary)
        }
        .buttonStyle(.borderless)
        .swipeActions {
            Button("Delete", role: .destructive) { Task { await sync.removeEntry(entry.id) } }
        }
        .contextMenu {
            Button("Details", systemImage: "info.circle") { detailEntry = entry.id }
        }
    }
}

private extension GrocerySection {
    var title: String {
        switch self {
        case .needsAttention: "Needs attention"
        case .ready: "Ready to send"
        case .sent: "Sent to HEB"
        }
    }
}

private extension GroceryEntry {
    var notes: [String] {
        var notes: [String] = []
        if itemId == nil { notes.append("Needs an Item") }
        if pushState == .failed { notes.append("Send failed") }
        if isFromRemovedRecipe { notes.append("From removed recipe") }
        if isFromCookidoo { notes.append("From Cookidoo") }
        return notes
    }
}
