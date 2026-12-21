import Foundation

public struct Item: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var usuallyHave: Bool
    public init(id: UUID, name: String, usuallyHave: Bool) {
        self.id = id; self.name = name; self.usuallyHave = usuallyHave
    }
}

/// A phrase that names exactly one Item. `phrase` is normalised.
public struct Alias: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var itemId: UUID
    public var phrase: String
    public init(id: UUID, itemId: UUID, phrase: String) {
        self.id = id; self.itemId = itemId; self.phrase = phrase
    }
}

/// A snapshot of the live Items and Aliases, sorted for display.
public struct ItemCatalog: Sendable {
    public let items: [Item]
    public let aliases: [Alias]

    public init(items: [Item] = [], aliases: [Alias] = []) {
        self.items = items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        self.aliases = aliases.sorted { $0.phrase < $1.phrase }
    }

    public func item(_ id: UUID) -> Item? { items.first { $0.id == id } }
    public func aliases(of item: UUID) -> [Alias] { aliases.filter { $0.itemId == item } }

    /// Exact match on the normalised phrase; nil means unresolved.
    public func match(_ phrase: String) -> Item? {
        alias(for: PhraseMatcher.normalize(phrase)).flatMap { item($0.itemId) }
    }

    /// Picker list: Items sharing a word with `phrase` first, narrowed by the typed `query`.
    /// Suggestions only; nothing here resolves a phrase.
    public func suggestions(for phrase: String, matching query: String) -> [Item] {
        let words = Set(PhraseMatcher.normalize(phrase).split(separator: " "))
        let typed = PhraseMatcher.normalize(query)
        let raw = query.trimmingCharacters(in: .whitespaces)
        let shown = items.filter { item in
            raw.isEmpty || item.name.localizedCaseInsensitiveContains(raw)
                || (!typed.isEmpty && aliases(of: item.id).contains { $0.phrase.contains(typed) })
        }
        let related = shown.filter { !words.isDisjoint(with: PhraseMatcher.normalize($0.name).split(separator: " ")) }
        return related + shown.filter { !related.contains($0) }
    }

    /// The live alias row holding an already normalised phrase, even one left pointing at a deleted
    /// Item: it still owns the phrase in the database, so it has to be moved rather than duplicated.
    func alias(for normalized: String) -> Alias? {
        aliases.first { $0.phrase == normalized }
    }
}
