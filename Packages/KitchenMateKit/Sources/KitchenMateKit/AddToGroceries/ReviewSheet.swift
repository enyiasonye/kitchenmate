import Foundation

public enum ReviewSection: CaseIterable, Sendable {
    case needsItem, toBuy, usuallyHave
}

/// One Item, or one unmatched name, with every line that asked for it.
public struct ReviewRow: Identifiable, Hashable, Sendable {
    public let id: String
    public let itemId: UUID?
    public let name: String
    public let section: ReviewSection
    /// Each line's amount as written; lines without one add nothing.
    public let amounts: [String]
    public let ticked: Bool
    public let buyCount: Int
    let lines: [ReviewSheet.Line]
}

/// What Add to groceries is about to add. It takes parsed lines from any source and holds only the
/// owner's choices; rows are rebuilt from the catalog, so a new Alias takes effect at once.
public struct ReviewSheet: Sendable {
    struct Line: Hashable, Sendable {
        /// Recorded as the source's id, so a retried Confirm cannot record it twice.
        let id = UUID()
        let ingredient: ParsedIngredient
        /// The normalised name, else the name itself for text like "🎂".
        var textId: String { "text:\(key)" }
        var key: String {
            let normalized = PhraseMatcher.normalize(ingredient.name)
            return normalized.isEmpty ? ingredient.name : normalized
        }
    }

    private let lines: [Line]
    private var assigned: [String: UUID] = [:]
    private var ticks: [String: Bool] = [:]
    private var counts: [String: Int] = [:]

    public init(lines: [ParsedIngredient] = []) {
        self.lines = lines.map { Line(ingredient: $0) }
    }

    /// Sorted by section and then name.
    public func rows(in catalog: ItemCatalog) -> [ReviewRow] {
        var order: [String] = []
        var groups: [String: (item: Item?, lines: [Line])] = [:]
        for line in lines {
            let item = assigned[line.key].flatMap(catalog.item) ?? catalog.match(line.ingredient.name)
            let id = item?.id.uuidString ?? line.textId
            if groups[id] == nil { order.append(id) }
            groups[id, default: (item, [])].lines.append(line)
        }
        let rows = order.compactMap { id -> ReviewRow? in
            guard let (item, lines) = groups[id] else { return nil }
            // A choice made before the row had its Item is remembered under the line's name.
            let keys = [id] + lines.map(\.textId)
            let section: ReviewSection = if let item { item.usuallyHave ? .usuallyHave : .toBuy } else { .needsItem }
            return ReviewRow(
                id: id, itemId: item?.id, name: item?.name ?? lines[0].ingredient.name, section: section,
                amounts: lines.compactMap(\.ingredient.amountText),
                ticked: keys.lazy.compactMap { ticks[$0] }.first ?? (section != .usuallyHave),
                // The row's own count wins; else the largest set before its lines had this Item.
                buyCount: counts[id] ?? keys.compactMap { counts[$0] }.max() ?? GroceryEntry.buyCounts.lowerBound,
                lines: lines)
        }
        return ReviewSection.allCases.flatMap { section in
            rows.filter { $0.section == section }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    public mutating func setTicked(_ ticked: Bool, for row: ReviewRow) { ticks[row.id] = ticked }

    /// Back to the section's default, for a row about to change section.
    public mutating func resetTick(for row: ReviewRow) {
        for key in [row.id] + row.lines.map(\.textId) { ticks[key] = nil }
    }

    public mutating func setBuyCount(_ count: Int, for row: ReviewRow) {
        counts[row.id] = GroceryEntry.clamped(count)
    }

    /// The owner picked an Item for an unmatched row.
    public mutating func assign(_ item: UUID, to row: ReviewRow) {
        for line in row.lines { assigned[line.key] = item }
    }
}
