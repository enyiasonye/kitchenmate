import KitchenMateKit
import SwiftUI

/// The Add to groceries review: one row per Item, confirmed onto the Grocery List. Never Sends.
struct AddToGroceriesView: View {
    @State var review: ReviewSheet
    let source: GrocerySource.Kind

    @Environment(SyncEngine.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @State private var catalog: ItemCatalog?
    @State private var showUsuallyHave = false
    @State private var picking: ReviewRow?
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        let rows = catalog.map { review.rows(in: $0) } ?? []
        let ticked = rows.filter(\.ticked).count
        List {
            ForEach(ReviewSection.allCases, id: \.self) { section in
                let found = rows.filter { $0.section == section }
                // Both sides of the flag stay visible, so there is always somewhere to drag to.
                if !found.isEmpty || section != .needsItem {
                    Section {
                        if section != .usuallyHave || showUsuallyHave {
                            ForEach(found) { row($0) }
                                .dropDestination(for: String.self) { ids, _ in move(ids, to: section, from: rows) }
                        }
                    } header: {
                        header(section, count: found.count)
                            .dropDestination(for: String.self) { ids, _ in
                                move(ids, to: section, from: rows)
                                return true
                            }
                    }
                }
            }
        }
        .disabled(saving)
        .overlay { if saving { ProgressView() } }
        .navigationTitle("Add to groceries")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }.disabled(saving)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add \(ticked)") { confirm() }.disabled(saving || ticked == 0)
            }
        }
        .interactiveDismissDisabled()
        .sheet(item: $picking) { row in
            ItemPickerSheet(phrase: row.name) { review.assign($0, to: row) }
        }
        .itemErrorAlert($error)
        .task(id: sync.revision) { catalog = await sync.itemCatalog() }
    }

    @ViewBuilder
    private func header(_ section: ReviewSection, count: Int) -> some View {
        if section == .usuallyHave {
            Button {
                withAnimation { showUsuallyHave.toggle() }
            } label: {
                HStack {
                    Text("Usually have (\(count))")
                    Spacer()
                    Image(systemName: showUsuallyHave ? "chevron.down" : "chevron.right")
                }
                .contentShape(.rect)
            }
        } else {
            Text(section == .needsItem ? "Needs an Item" : "To buy")
        }
    }

    private func row(_ row: ReviewRow) -> some View {
        HStack(spacing: 12) {
            Button {
                review.setTicked(!row.ticked, for: row)
            } label: {
                Image(systemName: row.ticked ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
            }
            .accessibilityLabel(row.ticked ? "Leave out \(row.name)" : "Add \(row.name)")

            VStack(alignment: .leading) {
                Text(row.name)
                if !row.amounts.isEmpty {
                    Text(row.amounts.joined(separator: " + ")).font(.caption).foregroundStyle(.secondary)
                }
                if row.itemId == nil {
                    Button("Choose Item") { picking = row }.font(.caption)
                }
            }
            Spacer()
            Text("×\(row.buyCount)").foregroundStyle(.secondary)
            Stepper("Buy count for \(row.name)", value: Binding(
                get: { row.buyCount }, set: { review.setBuyCount($0, for: row) }), in: GroceryEntry.buyCounts)
                .labelsHidden()
        }
        .buttonStyle(.borderless)
        .draggable(row.id)
        // The same move as dragging, for VoiceOver and a collapsed section.
        .swipeActions {
            if row.itemId != nil {
                let to: ReviewSection = row.section == .toBuy ? .usuallyHave : .toBuy
                Button(to == .usuallyHave ? "Usually have" : "To buy") { setSection(to, for: row) }
            }
        }
    }

    private func move(_ ids: [String], to section: ReviewSection, from rows: [ReviewRow]) {
        for row in rows where ids.contains(row.id) && row.section != section { setSection(section, for: row) }
    }

    /// Sets or clears the Item's Usually have flag. An unmatched row has no Item to flag.
    private func setSection(_ section: ReviewSection, for row: ReviewRow) {
        guard let item = row.itemId, section != .needsItem else { return }
        review.resetTick(for: row)
        Task { await sync.setUsuallyHave(section == .usuallyHave, item: item) }
    }

    private func confirm() {
        saving = true
        Task {
            if await attempt($error, { try await sync.addToGroceries(review, from: source) }) { dismiss() }
            saving = false
        }
    }
}
