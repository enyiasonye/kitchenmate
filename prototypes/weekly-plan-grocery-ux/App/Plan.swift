// PROTOTYPE — throwaway. Plan tab variants for issue #25.
import SwiftUI

// MARK: A — Pick list (compact rows, swipe actions; two panes unfolded)

struct PlanA: View {
    @Environment(Store.self) private var store
    @State private var selection: Slot.ID?
    @State private var adding = false
    @State private var addingRecipe = false
    @State private var replacing: Slot.ID?
    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                PlanHeader(adding: $adding).listRowSeparator(.hidden)
                Section("\(store.slots.count) recipes") {
                    ForEach(store.slots) { s in
                        if let r = store.recipe(s.recipe) {
                            HStack(spacing: 12) {
                                Photo(color: r.color).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.title).font(.body.weight(.medium)).lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text("\(r.minutes) min · serves \(s.servings)")
                                        if s.addedToGroceries { Label("On list", systemImage: "cart.fill").labelStyle(.titleAndIcon).foregroundStyle(.green) }
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                SlotMenu(slot: s, replacing: $replacing)
                            }
                            .tag(s.id)
                            .swipeActions(edge: .leading) { Button("Swap", systemImage: "shuffle") { withAnimation { store.swap(s.id) } }.tint(.blue) }
                            .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { withAnimation { store.remove(s.id) } } }
                        }
                    }
                }
            }
            .navigationTitle("Plan")
            .toolbar { PlanToolbar(addingRecipe: $addingRecipe) }
        } detail: {
            if let id = selection, let s = store.slots.first(where: { $0.id == id }), let r = store.recipe(s.recipe) {
                RecipePreview(recipe: r)
            } else {
                ContentUnavailableView("Choose a recipe", systemImage: "calendar")
            }
        }
        .planSheets(adding: $adding, addingRecipe: $addingRecipe, replacing: $replacing)
    }
}

struct RecipePreview: View {
    var recipe: Recipe
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Photo(color: recipe.color).frame(height: 220).clipShape(.rect(cornerRadius: 14))
                Text(recipe.title).font(.system(.largeTitle, design: .serif, weight: .semibold))
                Text("\(recipe.minutes) min").foregroundStyle(.secondary)
                Text("Ingredients").font(.headline)
                ForEach(recipe.ingredients, id: \.text) { Text("• \($0.text)").font(.title3) }
            }.padding()
        }.navigationTitle(recipe.title).navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: B — Week board (photo cards with inline actions)

struct PlanB: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var adding = false
    @State private var addingRecipe = false
    @State private var replacing: Slot.ID?
    var body: some View {
        NavigationStack {
            ScrollView {
                PlanHeader(adding: $adding).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: hSize == .regular ? 2 : 1), spacing: 16) {
                    ForEach(store.slots) { s in
                        if let r = store.recipe(s.recipe) { BoardCard(slot: s, recipe: r, replacing: $replacing) }
                    }
                    Button { addingRecipe = true } label: {
                        RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6]))
                            .frame(height: 120).overlay { Label("Add recipe", systemImage: "plus") }
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                }.padding()
            }
            .navigationTitle("Plan").navigationBarTitleDisplayMode(.inline)
        }
        .planSheets(adding: $adding, addingRecipe: $addingRecipe, replacing: $replacing)
    }
}

struct BoardCard: View {
    @Environment(Store.self) private var store
    var slot: Slot
    var recipe: Recipe
    @Binding var replacing: Slot.ID?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Photo(color: recipe.color).frame(height: 150)
                .overlay(alignment: .topLeading) {
                    if slot.addedToGroceries { Label("On list", systemImage: "cart.fill").font(.caption.bold()).padding(6).background(.thinMaterial, in: Capsule()).padding(8) }
                }
            VStack(alignment: .leading, spacing: 8) {
                Text(recipe.title).font(.system(.title3, design: .serif, weight: .semibold))
                Text("\(recipe.minutes) min · serves \(slot.servings)").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Swap", systemImage: "shuffle") { withAnimation { store.swap(slot.id) } }
                    Button("Replace", systemImage: "arrow.left.arrow.right") { replacing = slot.id }
                    Spacer()
                    Button("Remove", systemImage: "xmark", role: .destructive) { withAnimation { store.remove(slot.id) } }.labelStyle(.iconOnly)
                }.buttonStyle(.bordered).controlSize(.small)
            }.padding(12)
        }
        .background(.background.secondary, in: .rect(cornerRadius: 16)).clipShape(.rect(cornerRadius: 16))
    }
}

// MARK: C — One at a time (paged decisions, then plan)

struct PlanC: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var adding = false
    @State private var addingRecipe = false
    @State private var replacing: Slot.ID?
    @State private var page: Slot.ID?
    var body: some View {
        NavigationStack {
            Group {
                if hSize == .regular {
                    HStack(alignment: .top, spacing: 0) {
                        pager.frame(maxWidth: .infinity)
                        Divider()
                        summary.frame(width: 280)
                    }
                } else {
                    VStack(spacing: 0) { pager; summaryStrip }
                }
            }
            .navigationTitle(store.picksAccepted ? "Weekly Plan" : "This week's picks")
            .toolbar { PlanToolbar(addingRecipe: $addingRecipe) }
        }
        .planSheets(adding: $adding, addingRecipe: $addingRecipe, replacing: $replacing)
    }

    var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(store.slots) { s in
                    if let r = store.recipe(s.recipe) {
                        VStack(alignment: .leading, spacing: 14) {
                            Photo(color: r.color).clipShape(.rect(cornerRadius: 20)).frame(maxHeight: .infinity)
                            Text(r.title).font(.system(.title, design: .serif, weight: .semibold))
                            Text("\(r.minutes) min · serves \(s.servings)\(r.favorite ? " · Favorite" : "")").foregroundStyle(.secondary)
                            HStack(spacing: 12) {
                                Button { withAnimation { store.swap(s.id) } } label: { Label("Swap", systemImage: "shuffle").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                                Button { replacing = s.id } label: { Label("Replace", systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                                Button(role: .destructive) { withAnimation { store.remove(s.id) } } label: { Image(systemName: "trash") }.buttonStyle(.bordered)
                            }.controlSize(.large)
                        }
                        .padding(20).padding(.bottom, 40)
                        .containerRelativeFrame(.horizontal)
                    }
                }
            }.scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $page)
    }

    var summaryStrip: some View {
        HStack {
            Text("\(store.slots.count) recipes").font(.subheadline)
            Spacer()
            if store.picksAccepted { Button("Add to groceries", systemImage: "cart.badge.plus") { adding = true }.buttonStyle(.borderedProminent) }
            else { Button("Accept all") { store.picksAccepted = true }.buttonStyle(.borderedProminent) }
        }.padding().padding(.bottom, 50).background(.bar)
    }

    var summary: some View {
        List {
            PlanHeader(adding: $adding).listRowSeparator(.hidden)
            ForEach(store.slots) { s in
                if let r = store.recipe(s.recipe) {
                    Button { withAnimation { page = s.id } } label: {
                        HStack { Text(r.title).fontWeight(page == s.id ? .bold : .regular); Spacer(); if s.addedToGroceries { Image(systemName: "cart.fill").foregroundStyle(.green) } }
                    }.buttonStyle(.plain)
                }
            }
        }.listStyle(.plain)
    }
}
