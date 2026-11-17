// PROTOTYPE — throwaway. Groceries tab variants + shared sheets for issue #25.
import SwiftUI

// MARK: Shared row + sheets

struct PushBadge: View {
    var e: Entry
    var body: some View {
        switch (e.item, e.push) {
        case (nil, _): Label("Needs an Item", systemImage: "questionmark.circle").foregroundStyle(.orange)
        case (_, .failed): Label("Failed — retry on Send", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
        case (_, .pending): Label("Not sent", systemImage: "circle.dashed").foregroundStyle(.secondary)
        case (_, .sent): Label("Sent", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        }
    }
}

struct EntryRow: View {
    @Binding var e: Entry
    var showAisle = false
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button { e.ticked.toggle() } label: { Image(systemName: e.ticked ? "checkmark.circle.fill" : "circle").font(.title3) }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(e.text).strikethrough(e.ticked).fontWeight(.medium)
                    if e.count > 1 { Text("×\(e.count)").foregroundStyle(.secondary) }
                }
                if let p = e.displayProduct { Text(p + (e.oneTimeProduct != nil ? " · this time" : "")).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                HStack(spacing: 8) {
                    PushBadge(e: e)
                    if let c = e.inCart, c != e.count { Text("In cart: \(c)").foregroundStyle(.blue) }
                    if e.fromRemoved { Text("From removed recipe").foregroundStyle(.purple) }
                    if showAisle, let a = e.aisle { Text("Aisle \(a)") }
                }.font(.caption2)
            }
            Spacer()
        }.opacity(e.ticked ? 0.55 : 1)
    }
}

struct AddToGroceriesSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var slotIDs: [Slot.ID]
    @State private var rows: [SheetRow] = []
    @State private var haveOpen = false
    var body: some View {
        NavigationStack {
            List {
                let unmatched = rows.indices.filter { rows[$0].item == nil }
                if !unmatched.isEmpty {
                    Section { ForEach(unmatched, id: \.self) { i in
                        HStack {
                            Toggle("", isOn: $rows[i].ticked).labelsHidden().toggleStyle(CheckToggle())
                            VStack(alignment: .leading) { Text(rows[i].name); Text(rows[i].amounts.joined()).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Menu("Pick Item") { ForEach(["Garam masala", "Cotija cheese", "New Item…"], id: \.self) { n in Button(n) { rows[i].item = n; rows[i].name = n } } }.font(.caption)
                        }
                    } } header: { Text("Needs an Item") } footer: { Text("Ticked rows without an Item are added as unresolved entries.") }
                }
                Section("To buy") {
                    ForEach(rows.indices.filter { rows[$0].item != nil && !rows[$0].usuallyHave }, id: \.self) { i in row(i) }
                        .onMove { _, _ in }
                }
                Section(isExpanded: $haveOpen) {
                    ForEach(rows.indices.filter { rows[$0].usuallyHave }, id: \.self) { i in row(i) }
                } header: { Text("Usually have (\(rows.filter(\.usuallyHave).count))") }
            }
            .listStyle(.sidebar)
            .navigationTitle("Add to groceries").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(rows.filter(\.ticked).count)") { store.confirm(rows: rows, slotIDs: slotIDs); dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { Text("Adds to the Grocery List. Nothing goes to HEB until you Send.").font(.caption).foregroundStyle(.secondary).padding(8) }
        }
        .onAppear { rows = store.sheetRows(for: slotIDs) }
    }
    func row(_ i: Int) -> some View {
        HStack {
            Toggle("", isOn: $rows[i].ticked).labelsHidden().toggleStyle(CheckToggle())
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(rows[i].name); if let n = rows[i].onList { Text("On list ×\(n)").font(.caption2).padding(.horizontal, 5).background(.green.opacity(0.2), in: Capsule()) } }
                Text(rows[i].amounts.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Stepper("\(rows[i].count)", value: $rows[i].count, in: 1...20).fixedSize()
        }
        .swipeActions {
            Button(rows[i].usuallyHave ? "Need it" : "Usually have") {
                rows[i].usuallyHave.toggle(); rows[i].ticked = !rows[i].usuallyHave
                if rows[i].usuallyHave { store.usuallyHave.insert(rows[i].name) } else { store.usuallyHave.remove(rows[i].name) }
            }.tint(.gray)
        }
    }
}

struct CheckToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: { Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square").font(.title3) }.buttonStyle(.plain)
    }
}

struct SendSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var done = false
    var body: some View {
        NavigationStack {
            List {
                if done {
                    Section("Written to your HEB cart") { ForEach(store.sendLog, id: \.self) { Text($0).font(.callout.monospaced()) } }
                } else {
                    Section { ForEach(store.pending) { e in
                        HStack { VStack(alignment: .leading) { Text(e.text); Text(e.displayProduct ?? "").font(.caption).foregroundStyle(.secondary) }
                            Spacer(); Text("+\(max(0, e.count - e.lastSent))").monospacedDigit() }
                    } } header: { Text("\(store.pending.count) items to send") } footer: {
                        Text("KitchenMate reads your cart first and adds only what isn't there yet.")
                    }
                    let unresolved = store.entries.filter { $0.item == nil }.count
                    if unresolved > 0 { Section { Label("\(unresolved) entry needs an Item and won't be sent", systemImage: "questionmark.circle").foregroundStyle(.orange) } }
                }
            }
            .navigationTitle("Send to HEB").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(done ? "Done" : "Cancel") { dismiss() } }
                if !done { ToolbarItem(placement: .confirmationAction) { Button("Send") { store.send(); done = true }.disabled(store.pending.isEmpty) } }
            }
        }.presentationDetents([.medium, .large])
    }
}

/// Product change prompt (Just this time / Always use this).
struct ProductPicker: View {
    @Binding var e: Entry
    @Environment(Store.self) private var store
    @State private var chosen: String?
    var body: some View {
        Section("Product") {
            ForEach(store.products[e.item ?? ""] ?? [e.product ?? "—"], id: \.self) { p in
                Button { chosen = p } label: { HStack { Text(p); Spacer(); if p == e.displayProduct { Image(systemName: "checkmark") } } }
            }
        }
        .confirmationDialog("Use \(chosen ?? "")", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } })) {
            Button("Just this time") { e.oneTimeProduct = chosen; if e.push == .sent { e.push = .pending } }
            Button("Always use this") { e.product = chosen; e.oneTimeProduct = nil; if e.push == .sent { e.push = .pending } }
        }
    }
}

struct EntryDetail: View {
    @Binding var e: Entry
    var body: some View {
        Form {
            Section { Text(e.text).font(.title2.weight(.semibold)); PushBadge(e: e) }
            Section { Stepper("Buy \(e.count)", value: $e.count, in: 1...20).onChange(of: e.count) { if e.push == .sent { e.push = .pending } }
                if let a = e.aisle { LabeledContent("Aisle", value: "\(a)") }
                if let c = e.inCart { LabeledContent("In cart", value: "\(c)") }
                LabeledContent("Last sent", value: "\(e.lastSent)") }
            if e.item == nil { Section("Needs an Item") { Button("Pick or create an Item…") {} } } else { ProductPicker(e: $e) }
            Section("From") { ForEach(e.sources, id: \.self) { Text($0) } }
        }.navigationTitle(e.text).navigationBarTitleDisplayMode(.inline)
    }
}

struct GroceryToolbar: ToolbarContent {
    @Environment(Store.self) private var store
    @Binding var sending: Bool
    var body: some ToolbarContent {
        ToolbarItem { Menu("More", systemImage: "ellipsis.circle") {
            Button("Done shopping", systemImage: "checkmark.circle") { withAnimation { store.doneShopping() } }
            Button("Remove unused", systemImage: "trash") { withAnimation { store.removeUnused() } }
        } }
        ToolbarItem { Button("Send \(store.pending.count)") { sending = true }.buttonStyle(.borderedProminent).disabled(store.pending.isEmpty) }
    }
}

// MARK: A — Aisle list (two panes unfolded)

struct GroceriesA: View {
    @Environment(Store.self) private var store
    @State private var selection: Entry.ID?
    @State private var sending = false
    var body: some View {
        @Bindable var store = store
        let aisles = Set(store.entries.map { $0.aisle ?? 0 }).sorted()
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(aisles, id: \.self) { a in
                    Section(a == 0 ? "No aisle" : "Aisle \(a)") {
                        ForEach($store.entries.filter { ($0.wrappedValue.aisle ?? 0) == a }) { $e in EntryRow(e: $e).tag(e.id) }
                            .onDelete { _ in }
                    }
                }
            }
            .navigationTitle("Groceries")
            .toolbar { GroceryToolbar(sending: $sending) }
        } detail: {
            if let id = selection, let i = store.entries.firstIndex(where: { $0.id == id }) { EntryDetail(e: $store.entries[i]) }
            else { ContentUnavailableView("Choose an item", systemImage: "cart") }
        }
        .sheet(isPresented: $sending) { SendSheet() }
    }
}

// MARK: B — Status buckets (sticky Send bar; wide single column)

struct GroceriesB: View {
    @Environment(Store.self) private var store
    @State private var sending = false
    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                bucket("Needs attention", $store.entries.filter { $0.wrappedValue.item == nil || $0.wrappedValue.push == .failed })
                bucket("Ready to send", $store.entries.filter { $0.wrappedValue.item != nil && $0.wrappedValue.push == .pending })
                bucket("Sent to HEB", $store.entries.filter { $0.wrappedValue.push == .sent })
            }
            .frame(maxWidth: 700).frame(maxWidth: .infinity)
            .navigationTitle("Groceries")
            .toolbar { ToolbarItem { Menu("More", systemImage: "ellipsis.circle") {
                Button("Done shopping") { withAnimation { store.doneShopping() } }
                Button("Remove unused") { withAnimation { store.removeUnused() } }
            } } }
            .navigationDestination(for: Entry.ID.self) { id in
                if let i = store.entries.firstIndex(where: { $0.id == id }) { EntryDetail(e: $store.entries[i]) }
            }
            .safeAreaInset(edge: .bottom) {
                Button { sending = true } label: { Text("Send \(store.pending.count) to HEB").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large).disabled(store.pending.isEmpty)
                    .padding().padding(.bottom, 44).background(.bar)
            }
        }
        .sheet(isPresented: $sending) { SendSheet() }
    }
    @ViewBuilder func bucket(_ title: String, _ items: [Binding<Entry>]) -> some View {
        if !items.isEmpty {
            Section("\(title) (\(items.count))") { ForEach(items) { $e in NavigationLink(value: e.id) { EntryRow(e: $e, showAisle: true) } } }
        }
    }
}

// MARK: C — List | In store (side by side unfolded)

struct GroceriesC: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var mode = 0
    @State private var sending = false
    var body: some View {
        NavigationStack {
            Group {
                if hSize == .regular {
                    HStack(spacing: 0) { editList; Divider(); inStore }
                } else {
                    VStack(spacing: 0) {
                        Picker("", selection: $mode) { Text("List").tag(0); Text("In store").tag(1) }.pickerStyle(.segmented).padding(.horizontal)
                        if mode == 0 { editList } else { inStore }
                    }
                }
            }
            .navigationTitle("Groceries")
            .toolbar { GroceryToolbar(sending: $sending) }
        }
        .sheet(isPresented: $sending) { SendSheet() }
    }
    var editList: some View {
        @Bindable var store = store
        return List {
            ForEach($store.entries) { $e in
                NavigationLink { EntryDetail(e: $e) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack { Text(e.text).fontWeight(.medium); Spacer(); Text("×\(e.count)").foregroundStyle(.secondary) }
                        PushBadge(e: e).font(.caption2)
                    }
                }
            }
        }.listStyle(.plain)
    }
    var inStore: some View {
        @Bindable var store = store
        return List {
            ForEach($store.entries.filter { $0.wrappedValue.item != nil }.sorted { ($0.wrappedValue.aisle ?? 99) < ($1.wrappedValue.aisle ?? 99) }) { $e in
                HStack(spacing: 14) {
                    Text(e.aisle.map(String.init) ?? "–").font(.title2.monospacedDigit().bold()).frame(width: 36).foregroundStyle(.secondary)
                    VStack(alignment: .leading) { Text(e.text).font(.title3); Text(e.displayProduct ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    Spacer()
                    Button { e.ticked.toggle() } label: { Image(systemName: e.ticked ? "checkmark.circle.fill" : "circle").font(.largeTitle) }.buttonStyle(.plain)
                }.padding(.vertical, 6).opacity(e.ticked ? 0.45 : 1)
            }
        }.listStyle(.plain)
    }
}
