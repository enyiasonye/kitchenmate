// PROTOTYPE — throwaway. In-memory stub data for issue #25. No persistence, no backend.
import SwiftUI

struct Recipe: Identifiable, Hashable {
    let id = UUID()
    var title: String
    var minutes: Int
    var color: Color
    var favorite = false
    var ingredients: [(text: String, item: String?)] = []
    static func == (a: Recipe, b: Recipe) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

struct Slot: Identifiable {
    let id = UUID()
    var recipe: Recipe.ID
    var servings: Int
    var addedToGroceries = false
}

enum PushState: String { case pending = "Pending", sent = "Sent", failed = "Failed" }

struct Entry: Identifiable {
    let id = UUID()
    var item: String?            // nil = unresolved text
    var text: String
    var count = 1
    var sources: [String]
    var product: String?
    var oneTimeProduct: String?
    var aisle: Int?
    var push: PushState = .pending
    var lastSent = 0
    var inCart: Int? = nil
    var ticked = false
    var unavailable = false
    var fromRemoved = false
    var displayProduct: String? { oneTimeProduct ?? product }
}

struct SheetRow: Identifiable {
    let id = UUID()
    var item: String?
    var name: String
    var amounts: [String]
    var count = 1
    var ticked: Bool
    var usuallyHave: Bool
    var onList: Int?
}

@Observable final class Store {
    var recipes: [Recipe] = [
        Recipe(title: "Lemon Orzo with Spinach", minutes: 30, color: .yellow, favorite: true,
               ingredients: [("1 cup orzo", "Orzo"), ("2 cups spinach", "Spinach"), ("1 lemon", "Lemons"), ("2 tbsp olive oil", "Olive oil")]),
        Recipe(title: "Chickpea Curry", minutes: 40, color: .orange,
               ingredients: [("1 can chickpeas", "Chickpeas"), ("1 bag spinach", "Spinach"), ("1 can coconut milk", "Coconut milk"), ("2 tsp garam masala", nil)]),
        Recipe(title: "Sheet-pan Chicken Thighs", minutes: 50, color: .brown, favorite: true,
               ingredients: [("6 chicken thighs", "Chicken thighs"), ("1 lb baby potatoes", "Baby potatoes"), ("1 lemon", "Lemons"), ("salt", "Salt")]),
        Recipe(title: "Black Bean Tacos", minutes: 25, color: .green,
               ingredients: [("1 can black beans", "Black beans"), ("8 corn tortillas", "Corn tortillas"), ("1 avocado", "Avocados"), ("cotija", nil)]),
        Recipe(title: "Miso Salmon", minutes: 20, color: .pink, ingredients: [("2 salmon fillets", "Salmon"), ("2 tbsp white miso", "Miso")]),
        Recipe(title: "Tomato Basil Soup", minutes: 35, color: .red, ingredients: [("2 cans tomatoes", "Crushed tomatoes"), ("basil", "Basil")]),
        Recipe(title: "Beef Bulgogi Bowls", minutes: 45, color: .indigo, ingredients: [("1 lb ribeye", "Ribeye"), ("rice", "Rice")]),
    ]
    var picksAccepted = false
    var slots: [Slot] = []
    var rejected: Set<Recipe.ID> = []
    var weekLabel = "Week of Nov 23"

    var entries: [Entry] = [
        Entry(item: "Eggs", text: "Eggs", count: 1, sources: ["Reminders"], product: "H-E-B Large Grade A Eggs, 12 ct", aisle: 3, push: .sent, lastSent: 1),
        Entry(item: "Bananas", text: "Bananas", count: 2, sources: ["Reminders"], product: "Fresh Bananas, each", aisle: 1, push: .pending, inCart: 4),
        Entry(item: nil, text: "that good hot sauce", sources: ["Reminders"]),
        Entry(item: "Oat milk", text: "Oat milk", sources: ["Reminders"], product: "Oatly Oat Milk, 64 oz", aisle: 5, push: .failed),
        Entry(item: "Coffee", text: "Coffee", sources: ["Tomato Basil Soup"], product: "H-E-B Cafe Ole Taste of San Antonio, 12 oz", aisle: 9, push: .sent, lastSent: 1, ticked: true, fromRemoved: true),
    ]
    var usuallyHave: Set<String> = ["Olive oil", "Salt"]
    let aisles: [String: Int] = ["Orzo": 7, "Spinach": 1, "Lemons": 1, "Olive oil": 7, "Chickpeas": 8, "Coconut milk": 8,
                                 "Chicken thighs": 12, "Baby potatoes": 1, "Salt": 7, "Black beans": 8, "Corn tortillas": 4,
                                 "Avocados": 1, "Salmon": 12, "Miso": 6, "Crushed tomatoes": 8, "Basil": 1, "Ribeye": 12, "Rice": 7]
    let products: [String: [String]] = [
        "Spinach": ["H-E-B Organics Baby Spinach, 5 oz", "Fresh Express Spinach, 10 oz", "Bunch Spinach, each"],
        "Lemons": ["Fresh Lemons, each", "H-E-B Lemons, 2 lb bag"],
    ]
    var sendLog: [String] = []

    init() { pickNow() }

    func recipe(_ id: Recipe.ID) -> Recipe? { recipes.first { $0.id == id } }

    func draw(excluding: Set<Recipe.ID>) -> Recipe? {
        let pool = recipes.filter { !excluding.contains($0.id) }
        let weighted = pool.flatMap { $0.favorite ? [$0, $0] : [$0] }
        return weighted.randomElement()
    }
    func pickNow() {
        rejected = []; picksAccepted = false; slots = []
        for _ in 0..<4 { if let r = draw(excluding: Set(slots.map(\.recipe))) { slots.append(Slot(recipe: r.id, servings: 4)) } }
    }
    func swap(_ slot: Slot.ID) {
        guard let i = slots.firstIndex(where: { $0.id == slot }) else { return }
        rejected.insert(slots[i].recipe)
        if let r = draw(excluding: rejected.union(slots.map(\.recipe))) { slots[i] = Slot(recipe: r.id, servings: slots[i].servings) }
    }
    func replace(_ slot: Slot.ID, with r: Recipe.ID) {
        if let i = slots.firstIndex(where: { $0.id == slot }) { slots[i] = Slot(recipe: r, servings: slots[i].servings) }
    }
    func remove(_ slot: Slot.ID) {
        if let s = slots.first(where: { $0.id == slot }), let r = recipe(s.recipe) {
            for i in entries.indices where entries[i].sources == [r.title] { entries[i].fromRemoved = true }
        }
        slots.removeAll { $0.id == slot }
    }
    func add(_ r: Recipe.ID) { slots.append(Slot(recipe: r, servings: 4)) }

    /// Build Add-to-groceries rows for the given slots (combined by Item).
    func sheetRows(for slotIDs: [Slot.ID]) -> [SheetRow] {
        var byItem: [String: SheetRow] = [:]; var order: [String] = []; var unmatched: [SheetRow] = []
        for s in slots where slotIDs.contains(s.id) {
            guard let r = recipe(s.recipe) else { continue }
            for ing in r.ingredients {
                if let item = ing.item {
                    let ctx = "\(ing.text) (\(r.title.components(separatedBy: " ").first!))"
                    if byItem[item] == nil {
                        order.append(item)
                        let have = usuallyHave.contains(item)
                        byItem[item] = SheetRow(item: item, name: item, amounts: [], ticked: !have, usuallyHave: have,
                                                onList: entries.first { $0.item == item }?.count)
                    }
                    byItem[item]!.amounts.append(ctx)
                } else {
                    unmatched.append(SheetRow(item: nil, name: ing.text, amounts: ["from \(r.title)"], ticked: true, usuallyHave: false))
                }
            }
        }
        return unmatched + order.map { byItem[$0]! }
    }

    func confirm(rows: [SheetRow], slotIDs: [Slot.ID]) {
        for row in rows where row.ticked {
            let src = row.amounts.map { $0 }
            if let item = row.item, let i = entries.firstIndex(where: { $0.item == item }) {
                if row.count > entries[i].count { entries[i].count = row.count; entries[i].push = .pending }
            } else {
                entries.append(Entry(item: row.item, text: row.name, count: row.count, sources: src,
                                     product: row.item.flatMap { products[$0]?.first } ?? row.item.map { "H-E-B \($0)" },
                                     aisle: row.item.flatMap { aisles[$0] }))
            }
        }
        for i in slots.indices where slotIDs.contains(slots[i].id) { slots[i].addedToGroceries = true }
    }

    var pending: [Entry] { entries.filter { $0.push != .sent && $0.item != nil } }

    func send() {
        sendLog = []
        for i in entries.indices where entries[i].push != .sent && entries[i].item != nil {
            let cart = entries[i].inCart ?? entries[i].lastSent
            let diff = max(0, entries[i].count - entries[i].lastSent)
            sendLog.append("\(entries[i].text): cart \(cart) → \(cart + diff)")
            entries[i].lastSent = entries[i].count; entries[i].push = .sent; entries[i].inCart = nil
        }
    }
    func doneShopping() { entries.removeAll { $0.ticked && $0.push == .sent } }
    func removeUnused() { entries.removeAll { $0.fromRemoved } }
}
