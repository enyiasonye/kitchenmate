// PROTOTYPE — throwaway. Issue #25 "Weekly plan and grocery list UX".
// One floating pill switches BOTH tabs between three structurally different variants (persisted with @AppStorage).
// Run in the iPhone Duo simulator; fold/unfold.
//   Plan      A Pick list    — compact rows, swipe actions; two panes unfolded (list + recipe preview)
//             B Week board   — big photo cards with inline Swap/Replace/Remove; 1 column folded, 2×2 unfolded
//             C One at a time — paged pick cards (keep / swap), then the plan; unfolded: cards + plan side by side
//   Groceries A Aisle list   — one list grouped by aisle, push state per row; two panes unfolded (list + entry detail)
//             B Status buckets — Needs attention / Ready to send / Sent; sticky Send bar; wide single column unfolded
//             C List | In store — edit mode and an aisle checklist; side by side unfolded
// Shared by all variants: Add to groceries sheet, Send review sheet, Product change prompt.
import SwiftUI

@main struct PlanGroceryProtoApp: App {
    @State private var store = Store()
    var body: some Scene { WindowGroup { Root().environment(store) } }
}

struct Root: View {
    @AppStorage("variant") private var variant = "A"
    var body: some View {
        TabView {
            Tab("Recipes", systemImage: "book") { Text("Recipes — see #18 prototype").foregroundStyle(.secondary) }
            Tab("Plan", systemImage: "calendar") {
                Group { switch variant { case "B": PlanB(); case "C": PlanC(); default: PlanA() } }.id("p" + variant)
            }
            Tab("Groceries", systemImage: "cart") {
                Group { switch variant { case "B": GroceriesB(); case "C": GroceriesC(); default: GroceriesA() } }.id("g" + variant)
            }
            Tab("Fold probe", systemImage: "rectangle.portrait.on.rectangle.portrait") { FoldProbe() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .overlay(alignment: .bottom) { VariantSwitcher(variant: $variant).padding(.bottom, 90) }
    }
}

struct VariantSwitcher: View {
    @Binding var variant: String
    let keys = ["A", "B", "C"]
    let names = ["A": "Pick list · Aisle list", "B": "Week board · Buckets", "C": "One at a time · In store"]
    var body: some View {
        HStack(spacing: 14) {
            Button { cycle(-1) } label: { Image(systemName: "chevron.left") }
            Text("\(variant) (\(names[variant] ?? ""))").font(.caption.monospaced())
            Button { cycle(1) } label: { Image(systemName: "chevron.right") }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.black, in: Capsule()).foregroundStyle(.yellow).shadow(radius: 6)
    }
    func cycle(_ d: Int) { let i = keys.firstIndex(of: variant) ?? 0; variant = keys[(i + d + keys.count) % keys.count] }
}

// MARK: - Shared bits

struct Photo: View {
    var color: Color
    var body: some View {
        LinearGradient(colors: [color.opacity(0.9), color.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { Image(systemName: "fork.knife").font(.title).foregroundStyle(.white.opacity(0.6)) }
    }
}

/// Header shared by plan variants: draft vs accepted, Accept, Pick now, Add to groceries.
struct PlanHeader: View {
    @Environment(Store.self) private var store
    @Binding var adding: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.picksAccepted ? "Weekly Plan" : "Weekly Picks — draft").font(.caption.weight(.semibold)).foregroundStyle(store.picksAccepted ? Color.green : Color.orange)
            Text(store.weekLabel).font(.system(.title2, design: .serif, weight: .semibold))
            HStack {
                if store.picksAccepted {
                    Button("Add to groceries", systemImage: "cart.badge.plus") { adding = true }.buttonStyle(.borderedProminent)
                } else {
                    Button("Accept plan", systemImage: "checkmark") { store.picksAccepted = true }.buttonStyle(.borderedProminent)
                    Button("Pick again") { store.pickNow() }.buttonStyle(.bordered)
                }
            }
        }
    }
}

struct PlanToolbar: ToolbarContent {
    @Binding var addingRecipe: Bool
    var body: some ToolbarContent {
        ToolbarItem { Button("Add recipe", systemImage: "plus") { addingRecipe = true } }
    }
}

struct RecipePicker: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var onPick: (Recipe.ID) -> Void
    var body: some View {
        NavigationStack {
            List(store.recipes) { r in
                Button { onPick(r.id); dismiss() } label: {
                    HStack { Photo(color: r.color).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 6)); Text(r.title); Spacer(); if r.favorite { Image(systemName: "heart.fill").foregroundStyle(.pink) } }
                }.buttonStyle(.plain)
            }.navigationTitle("Choose a recipe").toolbar { Button("Cancel") { dismiss() } }
        }
    }
}

struct SlotMenu: View {
    @Environment(Store.self) private var store
    var slot: Slot
    @Binding var replacing: Slot.ID?
    var body: some View {
        Menu {
            Button("Swap", systemImage: "shuffle") { withAnimation { store.swap(slot.id) } }
            Button("Replace with…", systemImage: "arrow.left.arrow.right") { replacing = slot.id }
            Button("Snooze recipe…", systemImage: "moon.zzz") {}
            Button("Remove", systemImage: "trash", role: .destructive) { withAnimation { store.remove(slot.id) } }
        } label: { Image(systemName: "ellipsis.circle").font(.title3) }
    }
}

extension View {
    func planSheets(adding: Binding<Bool>, addingRecipe: Binding<Bool>, replacing: Binding<Slot.ID?>) -> some View {
        modifier(PlanSheets(adding: adding, addingRecipe: addingRecipe, replacing: replacing))
    }
}
struct PlanSheets: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var adding: Bool
    @Binding var addingRecipe: Bool
    @Binding var replacing: Slot.ID?
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $adding) { AddToGroceriesSheet(slotIDs: store.slots.map(\.id)) }
            .sheet(isPresented: $addingRecipe) { RecipePicker { store.add($0) } }
            .sheet(item: Binding(get: { replacing.map { IDBox(id: $0) } }, set: { replacing = $0?.id })) { box in
                RecipePicker { store.replace(box.id, with: $0) }
            }
    }
}
struct IDBox: Identifiable { let id: UUID }
