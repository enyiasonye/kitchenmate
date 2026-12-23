import Foundation

/// Grocery List reads and writes. Count, tick and removal are optimistic; adding, resolving and
/// Done shopping are atomic on the server.
public extension SyncEngine {
    func groceryList() async -> GroceryList {
        let items = Dictionary(uniqueKeysWithValues: await itemCatalog().items.map { ($0.id, $0.name) })
        var sources: [UUID: [GrocerySource]] = [:]
        for record in await liveRecords(.groceryEntrySources) {
            guard let entry = record.fields.uuid("entry_id"),
                  let kind = record.fields.string("kind").flatMap(GrocerySource.Kind.init) else { continue }
            sources[entry, default: []].append(GrocerySource(
                id: record.id, kind: kind, label: record.fields.string("label"),
                amountText: record.fields.string("amount_text"),
                recipeRemoved: record.fields["recipe_removed"] == .bool(true)))
        }
        let entries = await liveRecords(.groceryEntries).map { record in
            // An Item that is gone or not downloaded yet leaves its entry unresolved.
            let item = record.fields.uuid("item_id").flatMap { id in items[id].map { (id: id, name: $0) } }
            return GroceryEntry(
                id: record.id, itemId: item?.id,
                name: item?.name ?? record.fields.string("unresolved_text") ?? "Unknown Item",
                buyCount: record.fields.int("buy_count") ?? 1,
                ticked: record.fields["ticked"] == .bool(true),
                pushState: record.fields.string("push_state").flatMap(PushState.init) ?? .pending,
                quantityLastSent: record.fields.int("quantity_last_sent"),
                sources: (sources[record.id] ?? []).sorted { $0.id.uuidString < $1.id.uuidString })
        }
        return GroceryList(entries: entries)
    }

    /// Adds what the owner typed: the Item it names, else unresolved text.
    func addGroceryEntry(_ text: String) async throws {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ItemError.emptyName }
        var entry: Fields = ["sources": .array([.object([
            "id": .string(UUID().uuidString), "kind": .string(GrocerySource.Kind.manual.rawValue),
        ])])]
        if let item = await itemCatalog().match(text) {
            entry["item_id"] = .string(item.id.uuidString)
        } else {
            entry["text"] = .string(listedWording(of: text, in: await groceryList()))
        }
        try await perform("add_grocery_entries", params: ["p_entries": .array([.object(entry)])])
    }

    /// Confirm on the review sheet: adds the ticked rows, max-merging. Never Sends.
    func addToGroceries(_ review: ReviewSheet, from kind: GrocerySource.Kind) async throws {
        let catalog = await itemCatalog()
        let list = await groceryList()
        let entries = review.rows(in: catalog).filter(\.ticked).map { row -> JSONValue in
            var entry: Fields = [
                "count": .number(Double(row.buyCount)),
                "sources": .array(row.lines.map { line in
                    var source: Fields = ["id": .string(line.id.uuidString), "kind": .string(kind.rawValue)]
                    if let amount = line.ingredient.amountText { source["amount_text"] = .string(amount) }
                    return .object(source)
                }),
            ]
            if let item = row.itemId {
                entry["item_id"] = .string(item.uuidString)
            } else {
                entry["text"] = .string(listedWording(of: row.name, in: list))
            }
            return .object(entry)
        }
        guard !entries.isEmpty else { return }
        try await perform("add_grocery_entries", params: ["p_entries": .array(entries)])
    }

    /// Gives an unresolved entry its Item, max-merging into an entry that already lists it.
    func resolveEntry(_ id: UUID, to item: UUID) async throws {
        try await perform("resolve_grocery_entry", params: [
            "p_entry": .string(id.uuidString), "p_item": .string(item.uuidString),
        ])
    }

    /// Editing a sent (or failed) entry makes it pending again.
    func setBuyCount(_ count: Int, entry id: UUID) async {
        let count = min(max(count, GroceryEntry.buyCounts.lowerBound), GroceryEntry.buyCounts.upperBound)
        await edit(.groceryEntries, id: id, fields: [
            "buy_count": .number(Double(count)), "push_state": .string(PushState.pending.rawValue),
        ])
    }

    func setTicked(_ ticked: Bool, entry id: UUID) async {
        await edit(.groceryEntries, id: id, fields: ["ticked": .bool(ticked)])
    }

    func removeEntry(_ id: UUID) async { await softDelete(.groceryEntries, id: id) }

    func removeUnused() async {
        for entry in await groceryList().unused { await removeEntry(entry.id) }
    }

    /// Clears ticked and sent entries. Never touches the Store's cart.
    func doneShopping() async throws {
        try await perform("done_shopping")
    }
}

/// The server only compares case, so reuse the listed wording for plurals and punctuation.
private func listedWording(of text: String, in list: GroceryList) -> String {
    let key = PhraseMatcher.normalize(text)
    return list.entries.first {
        $0.itemId == nil && !key.isEmpty && PhraseMatcher.normalize($0.name) == key
    }?.name ?? text
}

private extension Fields {
    func string(_ key: String) -> String? {
        if case .string(let value)? = self[key] { value } else { nil }
    }
    func uuid(_ key: String) -> UUID? { string(key).flatMap(UUID.init(uuidString:)) }
    func int(_ key: String) -> Int? {
        if case .number(let value)? = self[key] { Int(value) } else { nil }
    }
}
