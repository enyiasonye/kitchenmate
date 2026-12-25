import Testing
@testable import KitchenMateKit

private func parse(_ line: String) -> ParsedIngredient { IngredientParser.parse(line) }

@Test func quantityUnitNameAndNote() {
    let found = parse("  2 tbsp olive oil, extra virgin, divided ")
    #expect(found.quantity == 2 && found.upperQuantity == nil)
    #expect(found.unit == "tbsp" && found.unitRecognized)
    #expect(found.name == "olive oil")
    #expect(found.note == "extra virgin, divided")
    #expect(found.amountText == "2 tbsp")
    #expect(found.text == "2 tbsp olive oil, extra virgin, divided")
}

@Test(arguments: [
    ("16 - 17.5 oz chicken broth", 16.0, 17.5, "oz", "chicken broth", "16 - 17.5 oz"),
    ("1–2 cloves garlic", 1, 2, "clove", "garlic", "1–2 cloves"),
    ("1 to 2 Tablespoons butter", 1, 2, "tbsp", "butter", "1 to 2 Tablespoons"),
])
func ranges(line: String, low: Double, high: Double, unit: String, name: String, amount: String) {
    let found = parse(line)
    #expect(found.quantity == low && found.upperQuantity == high)
    #expect(found.unit == unit && found.name == name && found.amountText == amount)
}

@Test(arguments: [("½ tsp salt", 0.5), ("1 ½ tsp salt", 1.5), ("1½ tsp salt", 1.5), ("1 1/2 tsp salt", 1.5), ("3/4 tsp salt", 0.75)])
func fractions(line: String, quantity: Double) {
    let found = parse(line)
    #expect(found.quantity == quantity && found.unit == "tsp" && found.name == "salt")
}

@Test(arguments: [
    ("1 can diced tomatoes", "can", "diced tomatoes"),
    ("3 sprigs fresh thyme", "sprig", "fresh thyme"),
    ("2 large eggs", "large", "eggs"),
    ("8 ounces mushrooms", "oz", "mushrooms"),
    ("2 lbs. potatoes", "lb", "potatoes"),
    ("1 tsp cloves", "tsp", "cloves"),
    ("1 pinch of salt", "pinch", "salt"),
])
func standardUnits(line: String, unit: String, name: String) {
    let found = parse(line)
    #expect(found.unit == unit && found.unitRecognized && found.name == name)
}

@Test func unknownUnitsAreKeptAndMarked() {
    let knob = parse("1 knob ginger")
    #expect(knob.unit == "knob" && !knob.unitRecognized && knob.name == "ginger")
    let other = parse("2 glugs of wine")
    #expect(other.unit == "glugs" && !other.unitRecognized && other.name == "wine")
}

@Test func linesWithoutAQuantityOrUnit() {
    let cheese = parse("grated Parmesan cheese")
    #expect(cheese.quantity == nil && cheese.unit == nil && cheese.amountText == nil)
    #expect(cheese.name == "grated Parmesan cheese")
    let onions = parse("2 red onions")
    #expect(onions.quantity == 2 && onions.unit == nil && onions.name == "red onions")
    #expect(parse("2 cloves").name == "cloves") // nothing left to be the name
}

@Test func aParenthesisedSizeGoesToTheNote() {
    let found = parse("1 (14.5 oz) can tomatoes, drained")
    #expect(found.unit == "can" && found.name == "tomatoes")
    #expect(found.note == "14.5 oz, drained")
}

@Test func htmlEntitiesAreUnescaped() {
    let found = parse("&frac12; tsp salt &amp; pepper, Frank&#39;s&nbsp;style &#x26; more")
    #expect(found.quantity == 0.5 && found.name == "salt & pepper")
    #expect(found.note == "Frank's style & more")
    #expect(IngredientParser.unescape("a &bogus; b & c") == "a &bogus; b & c")
}

@Test(arguments: ["8 fl oz milk", "8 fl. oz. milk", "8 fluid ounces milk"])
func fluidOuncesAreOneUnit(line: String) {
    let found = parse(line)
    #expect(found.unit == "fl oz" && found.unitRecognized && found.name == "milk")
}

@Test func aCommaBetweenAdjectivesIsNotANote() {
    let found = parse("16 oz boneless, skinless chicken breasts, cubed")
    #expect(found.name == "boneless, skinless chicken breasts" && found.note == "cubed")
}
