import Testing
@testable import KitchenMateKit

/// The recorded layout (research/cookidoo-export, device test 2026-12-01) with made-up contents.
private let sample = """
MEAT

    16 - 17.5 oz boneless chicken thighs
SPICES &amp; SEASONINGS

    1 tsp salt
    grated Parmesan cheese

OTHERS

    0.5 oz olive oil
    1 tbsp olive oil
    2 cloves garlic, peeled
    1 can coconut milk

ADDITIONAL ITEMS

    Uncrustables
    M&amp;MS
    2 bags of chips, salted
"""

@Test func headersAndBlankLinesAreSkipped() {
    let lines = CookidooList.parse(sample)
    #expect(lines.map(\.name) == [
        "boneless chicken thighs", "salt", "grated Parmesan cheese", "olive oil", "olive oil", "garlic",
        "coconut milk", "Uncrustables", "M&MS", "2 bags of chips, salted",
    ])
}

@Test func additionalItemsAreMatchedWhole() throws {
    let last = try #require(CookidooList.parse(sample).last)
    #expect(last.quantity == nil && last.unit == nil && last.note == nil && last.amountText == nil)
}

@Test func windowsLineEndingsAndAnEmptyPaste() {
    #expect(CookidooList.parse("MEAT\r\n\r\n    1 lb beef\r\n").map(\.name) == ["beef"])
    #expect(CookidooList.parse("  \n\n").isEmpty)
}
