import Foundation

public enum ItemError: Error, Equatable, LocalizedError {
    case emptyName, emptyPhrase
    /// Each Alias names exactly one Item.
    case phraseTaken(by: String)
    /// The Household has not been downloaded yet.
    case noHousehold

    public var errorDescription: String? {
        switch self {
        case .emptyName: "Enter a name."
        case .emptyPhrase: "Enter a phrase."
        case .phraseTaken(let name): "“\(name)” already uses that phrase."
        case .noHousehold: "Your data hasn't finished downloading."
        }
    }
}

/// Item and Alias reads and writes. Field edits are optimistic; merge and delete are server-confirmed.
public extension SyncEngine {
    func itemCatalog() async -> ItemCatalog {
        let items = await liveRecords(.items).compactMap { record -> Item? in
            guard case .string(let name)? = record.fields["name"] else { return nil }
            return Item(id: record.id, name: name, usuallyHave: record.fields["usually_have"] == .bool(true))
        }
        let aliases = await liveRecords(.aliases).compactMap { record -> Alias? in
            guard case .string(let phrase)? = record.fields["phrase"],
                  case .string(let itemText)? = record.fields["item_id"], let item = UUID(uuidString: itemText)
            else { return nil }
            return Alias(id: record.id, itemId: item, phrase: phrase)
        }
        return ItemCatalog(items: items, aliases: aliases)
    }

    /// The Item called `name`, created if nothing matches it, with `phrase` saved as an Alias.
    @discardableResult
    func createItem(named name: String, phrase: String? = nil) async throws -> UUID {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = PhraseMatcher.normalize(name)
        guard !key.isEmpty else { throw ItemError.emptyName }
        let id: UUID
        if let existing = await itemCatalog().match(name) {
            id = existing.id
        } else {
            let household = try await householdId()
            id = UUID()
            await insert(.items, id: id, fields: [
                "household_id": .string(household), "name": .string(name), "usually_have": .bool(false),
            ])
            try await saveAlias(key, for: id)
        }
        if let phrase, !PhraseMatcher.normalize(phrase).isEmpty { try await saveAlias(phrase, for: id) }
        return id
    }

    /// The owner picked `item` for `phrase`: it now names that Item, even if it named another.
    func saveAlias(_ phrase: String, for item: UUID) async throws {
        let key = PhraseMatcher.normalize(phrase)
        guard !key.isEmpty else { throw ItemError.emptyPhrase }
        if let existing = await itemCatalog().alias(for: key) {
            if existing.itemId != item { await moveAlias(existing.id, to: item) }
            return
        }
        let household = try await householdId()
        await insert(.aliases, fields: [
            "household_id": .string(household), "item_id": .string(item.uuidString), "phrase": .string(key),
        ])
    }

    /// Like `saveAlias`, but refuses a phrase another Item already uses.
    func addAlias(_ phrase: String, to item: UUID) async throws {
        try await requireFree(phrase, for: item)
        try await saveAlias(phrase, for: item)
    }

    func editAlias(_ id: UUID, phrase: String) async throws {
        let catalog = await itemCatalog()
        guard let alias = catalog.aliases.first(where: { $0.id == id }) else { return }
        let key = PhraseMatcher.normalize(phrase)
        guard !key.isEmpty else { throw ItemError.emptyPhrase }
        guard key != alias.phrase else { return }
        try await requireFree(key, for: alias.itemId)
        // Anything still holding it belongs to a deleted Item.
        if let stale = catalog.alias(for: key), stale.id != id { await deleteAlias(stale.id) }
        await edit(.aliases, id: id, fields: ["phrase": .string(key)])
    }

    func moveAlias(_ id: UUID, to item: UUID) async {
        await edit(.aliases, id: id, fields: ["item_id": .string(item.uuidString)])
    }

    func deleteAlias(_ id: UUID) async { await softDelete(.aliases, id: id) }

    /// The new name also becomes an Alias; earlier phrases keep working.
    func renameItem(_ id: UUID, to name: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !PhraseMatcher.normalize(name).isEmpty else { throw ItemError.emptyName }
        try await requireFree(name, for: id)
        await edit(.items, id: id, fields: ["name": .string(name)])
        try await saveAlias(name, for: id)
    }

    func setUsuallyHave(_ value: Bool, item: UUID) async {
        await edit(.items, id: item, fields: ["usually_have": .bool(value)])
    }

    func mergeItem(_ source: UUID, into target: UUID) async throws {
        try await perform("merge_items", params: [
            "p_source": .string(source.uuidString), "p_target": .string(target.uuidString),
        ])
    }

    func deleteItem(_ id: UUID) async throws {
        try await perform("delete_item", params: ["p_item": .string(id.uuidString)])
    }

    private func requireFree(_ phrase: String, for item: UUID) async throws {
        let catalog = await itemCatalog()
        if let alias = catalog.alias(for: PhraseMatcher.normalize(phrase)), alias.itemId != item,
           let holder = catalog.item(alias.itemId) {
            throw ItemError.phraseTaken(by: holder.name)
        }
    }

    private func householdId() async throws -> String {
        guard let household = await liveRecords(.households).first else { throw ItemError.noHousehold }
        return household.id.uuidString
    }
}
