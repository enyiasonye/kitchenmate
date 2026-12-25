import Foundation

public enum PushState: String, Sendable {
    case pending, sent, failed
}

/// The groups of the Groceries screen, in the order they are shown.
public enum GrocerySection: CaseIterable, Sendable {
    case needsAttention, ready, sent
}

/// One thing that fed an entry: a recipe, a reminder, a Cookidoo share, the Assistant or the owner.
public struct GrocerySource: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable { case recipe, reminder, cookidoo, assistant, manual }
    public let id: UUID
    public let kind: Kind
    public let label: String?
    public let amountText: String?
    public let recipeRemoved: Bool
}

public struct GroceryEntry: Identifiable, Hashable, Sendable {
    public static let buyCounts = 1...20
    static func clamped(_ count: Int) -> Int { min(max(count, buyCounts.lowerBound), buyCounts.upperBound) }

    public let id: UUID
    /// Nil while unresolved.
    public let itemId: UUID?
    /// The Item's name, or the unresolved text.
    public let name: String
    public let buyCount: Int
    public let ticked: Bool
    public let pushState: PushState
    public let quantityLastSent: Int?
    public let sources: [GrocerySource]

    public var section: GrocerySection {
        if itemId == nil || pushState == .failed { return .needsAttention }
        return pushState == .sent ? .sent : .ready
    }

    public var isFromCookidoo: Bool { sources.contains { $0.kind == .cookidoo } }
    /// Nothing wants it any more: every source is a recipe since removed from the plan.
    public var isFromRemovedRecipe: Bool {
        !sources.isEmpty && sources.allSatisfy { $0.kind == .recipe && $0.recipeRemoved }
    }
}

/// A snapshot of the live Grocery List, sorted by section and then name.
public struct GroceryList: Sendable {
    public let entries: [GroceryEntry]

    public init(entries: [GroceryEntry] = []) {
        self.entries = entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Only the sections that have entries.
    public var sections: [(section: GrocerySection, entries: [GroceryEntry])] {
        GrocerySection.allCases.compactMap { section in
            let found = entries.filter { $0.section == section }
            return found.isEmpty ? nil : (section, found)
        }
    }

    public var unused: [GroceryEntry] { entries.filter(\.isFromRemovedRecipe) }
    public func entry(_ id: UUID) -> GroceryEntry? { entries.first { $0.id == id } }
}
