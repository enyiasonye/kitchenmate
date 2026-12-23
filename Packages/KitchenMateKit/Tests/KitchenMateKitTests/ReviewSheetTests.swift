import Foundation
import Testing
@testable import KitchenMateKit

private let oil = Item(id: UUID(), name: "Olive Oil", usuallyHave: false)
private let salt = Item(id: UUID(), name: "Salt", usuallyHave: true)
private let chicken = Item(id: UUID(), name: "Chicken", usuallyHave: false)

private let catalog = ItemCatalog(items: [oil, salt, chicken], aliases: [
    Alias(id: UUID(), itemId: oil.id, phrase: "olive oil"),
    Alias(id: UUID(), itemId: salt.id, phrase: "salt"),
    Alias(id: UUID(), itemId: chicken.id, phrase: "chicken thigh"),
])

private func sheet(_ lines: String...) -> ReviewSheet { ReviewSheet(lines: lines.map(IngredientParser.parse)) }

@Test func linesForOneItemCombineWithEveryAmountAsContext() throws {
    let rows = sheet("0.5 oz olive oil", "1 tbsp olive oil, divided", "olive oils").rows(in: catalog)
    let row = try #require(rows.first)
    #expect(rows.count == 1)
    #expect(row.itemId == oil.id && row.name == "Olive Oil")
    #expect(row.amounts == ["0.5 oz", "1 tbsp"])
    #expect(row.buyCount == 1 && row.ticked)
}

@Test func rowsAreSectionedByWhatTheCatalogKnows() {
    let rows = sheet("1 tsp salt", "2 chicken thighs", "1 knob ginger", "2 Gingers").rows(in: catalog)
    #expect(rows.map(\.section) == [.needsItem, .toBuy, .usuallyHave])
    #expect(rows.map(\.name) == ["ginger", "Chicken", "Salt"])
    #expect(rows.map(\.ticked) == [true, true, false])
}

@Test func tickAndCountSurviveTheRowGettingAnItem() throws {
    var review = sheet("1 lb ground bird")
    let row = try #require(review.rows(in: catalog).first)
    review.setBuyCount(99, for: row)
    review.assign(chicken.id, to: row)
    let assigned = try #require(review.rows(in: catalog).first)
    #expect(assigned.itemId == chicken.id && assigned.buyCount == 20 && assigned.section == .toBuy)
}

@Test func aRowGivenAnotherRowsItemJoinsIt() throws {
    var review = sheet("1 lb chicken thighs", "2 ground bird")
    let unmatched = try #require(review.rows(in: catalog).first { $0.itemId == nil })
    review.assign(chicken.id, to: unmatched)
    let rows = review.rows(in: catalog)
    #expect(rows.map(\.amounts) == [["1 lb", "2"]])
}

@Test func changingSectionResetsTheTickToThatSectionsDefault() throws {
    var review = sheet("1 tsp salt")
    let row = try #require(review.rows(in: catalog).first)
    review.setTicked(true, for: row)
    review.resetTick(for: row)
    var updated = salt
    updated.usuallyHave = false
    let moved = ItemCatalog(items: [updated], aliases: catalog.aliases)
    #expect(review.rows(in: moved).map(\.ticked) == [true])
}

@Test func aCountCanBeLoweredAfterTheRowGetsItsItem() throws {
    var review = sheet("1 lb ground bird")
    review.setBuyCount(5, for: try #require(review.rows(in: catalog).first))
    review.assign(chicken.id, to: try #require(review.rows(in: catalog).first))
    review.setBuyCount(4, for: try #require(review.rows(in: catalog).first))
    #expect(review.rows(in: catalog).map(\.buyCount) == [4])
}
