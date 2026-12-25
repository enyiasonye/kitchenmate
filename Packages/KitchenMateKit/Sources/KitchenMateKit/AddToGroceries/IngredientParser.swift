import Foundation

/// One ingredient line read into its parts.
public struct ParsedIngredient: Hashable, Sendable {
    /// The whole line, trimmed and unescaped.
    public let text: String
    public let quantity: Double?
    /// The top of a range.
    public let upperQuantity: Double?
    /// The standard spelling, or an unknown unit as written.
    public let unit: String?
    public let unitRecognized: Bool
    public let name: String
    public let note: String?
    /// Quantity and unit as written.
    public let amountText: String?

    /// A line that is nothing but a name.
    static func whole(_ text: String) -> ParsedIngredient {
        ParsedIngredient(text: text, quantity: nil, upperQuantity: nil, unit: nil, unitRecognized: false,
                         name: text, note: nil, amountText: nil)
    }
}

public enum IngredientParser {
    public static func parse(_ line: String) -> ParsedIngredient {
        let text = unescape(line).trimmingCharacters(in: .whitespacesAndNewlines)
        var rest = Substring(text)
        var quantity: Double?, upper: Double?
        if let found = rest.prefixMatch(of: quantityPattern), let low = number(found.1) {
            quantity = low
            upper = found.2.flatMap(number)
            rest = rest[found.range.upperBound...]
        }
        var notes: [String] = []
        var unit: String?, recognized = false, amountEnd = rest.startIndex
        if quantity != nil {
            rest = rest.drop(while: \.isWhitespace)
            if let size = rest.prefixMatch(of: /\(([^)]*)\)/) {
                notes.append(String(size.1))
                rest = rest[size.range.upperBound...].drop(while: \.isWhitespace)
            }
            let word = rest.prefixMatch(of: /(?:fl\.?|fluid)\s*(?:oz\.?|ounces?)(?![a-z])/.ignoresCase())?.output
                ?? rest.prefix { $0.isLetter || $0 == "." }
            var after = rest[word.endIndex...].drop(while: \.isWhitespace)
            var spelled = word.lowercased().trimmingCharacters(in: ["."])
            if word.contains(/^(?i:fl\.?|fluid)\s*(?i:o)/) { spelled = "fl oz" }
            let isOf = after.lowercased().hasPrefix("of ")
            if isOf { after = after.dropFirst(3) }
            // A unit needs something left over to be the name.
            if !after.isEmpty, !after.hasPrefix(",") {
                if let standard = units[spelled] {
                    (unit, recognized) = (standard, true)
                } else if !spelled.isEmpty, isOf || otherMeasures.contains(spelled) {
                    unit = String(word)
                }
            }
            if unit != nil {
                amountEnd = word.endIndex
                rest = after
            }
        }
        let amount = quantity == nil ? nil
            : String(text[..<amountEnd]).trimmingCharacters(in: .whitespaces)
        var name = String(rest)
        if let comma = noteComma(in: name) {
            notes.append(String(name[name.index(after: comma)...]).trimmingCharacters(in: .whitespaces))
            name = String(name[..<comma])
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return ParsedIngredient(
            text: text, quantity: quantity, upperQuantity: upper, unit: unit, unitRecognized: recognized,
            name: name.isEmpty ? text : name, note: notes.isEmpty ? nil : notes.joined(separator: ", "),
            amountText: amount)
    }

    /// Replaces HTML entities; anything unrecognised stays as written.
    public static func unescape(_ text: String) -> String {
        text.replacing(/&(#[xX][0-9a-fA-F]+|#[0-9]+|[a-zA-Z0-9]+);/) { found in
            let body = found.1
            if body.hasPrefix("#") {
                let hex = body.dropFirst().first?.lowercased() == "x"
                let code = UInt32(body.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10)
                if let scalar = code.flatMap(Unicode.Scalar.init) { return String(Character(scalar)) }
            }
            return entities[String(body)] ?? String(found.0)
        }.replacing("\u{a0}", with: " ")
    }

    private static let entities = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—",
        "frac12": "½", "frac14": "¼", "frac34": "¾", "deg": "°", "rsquo": "’", "lsquo": "‘",
        "eacute": "é", "egrave": "è", "ntilde": "ñ", "reg": "®", "trade": "™",
    ]

    private static let fractions: [Character: Double] = [
        "½": 0.5, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "¼": 0.25, "¾": 0.75, "⅛": 0.125, "⅜": 0.375, "⅝": 0.625, "⅞": 0.875,
    ]

    /// A number or a range: "16 - 17.5", "1 1/2", "1½".
    private static var quantityPattern: Regex<(Substring, Substring, Substring?)> {
        /((?:[0-9]+\s+[0-9]+\/[0-9]+|[0-9]+\/[0-9]+|[0-9]+(?:\.[0-9]+)?\s?[½⅓⅔¼¾⅛⅜⅝⅞]?|[½⅓⅔¼¾⅛⅜⅝⅞]))(?:\s*(?:-|–|—|to\s)\s*([0-9]+\s+[0-9]+\/[0-9]+|[0-9]+\/[0-9]+|[0-9]+(?:\.[0-9]+)?\s?[½⅓⅔¼¾⅛⅜⅝⅞]?|[½⅓⅔¼¾⅛⅜⅝⅞]))?(?![0-9%\/])/
    }

    private static func number(_ text: Substring) -> Double? {
        var total = 0.0
        var digits = text
        if let last = digits.last, let fraction = fractions[last] {
            total = fraction
            digits = digits.dropLast()
        }
        for part in digits.split(whereSeparator: \.isWhitespace) {
            let pieces = part.split(separator: "/")
            if pieces.count == 2, let top = Double(pieces[0]), let bottom = Double(pieces[1]), bottom != 0 {
                total += top / bottom
            } else if let value = Double(part) {
                total += value
            } else {
                return nil
            }
        }
        return total
    }

    /// The first comma that separates a note: not inside parentheses or a number.
    private static func noteComma(in name: String) -> String.Index? {
        var depth = 0
        for index in name.indices {
            switch name[index] {
            case "(": depth += 1
            case ")": depth -= 1
            case "," where depth <= 0:
                let next = name.index(after: index)
                if index > name.startIndex, name[name.index(before: index)].isNumber,
                   next < name.endIndex, name[next].isNumber { continue }
                // "boneless, skinless chicken" is one name.
                if let word = name[..<index].split(separator: " ").last, joined.contains(word.lowercased()) { continue }
                return index
            default: break
            }
        }
        return nil
    }

    private static let joined: Set<String> = ["boneless", "skinless"]

    /// US units and the counting words Cookidoo uses, by every spelling.
    private static let units: [String: String] = {
        let spellings: [String: [String]] = [
            "tsp": ["teaspoon", "teaspoons", "tsps"], "tbsp": ["tablespoon", "tablespoons", "tbsps", "tbs"],
            "cup": ["cups"], "fl oz": [], "pint": ["pints", "pt"], "quart": ["quarts", "qt"],
            "gallon": ["gallons", "gal"], "oz": ["ounce", "ounces"], "lb": ["lbs", "pound", "pounds"],
            "g": ["gram", "grams"], "kg": ["kilogram", "kilograms"], "ml": ["milliliter", "milliliters"],
            "l": ["liter", "liters"], "can": ["cans"], "jar": ["jars"], "package": ["packages", "pkg"],
            "bag": ["bags"], "box": ["boxes"], "bottle": ["bottles"], "bunch": ["bunches"], "sprig": ["sprigs"],
            "clove": ["cloves"], "stalk": ["stalks"], "head": ["heads"], "ear": ["ears"], "slice": ["slices"],
            "piece": ["pieces"], "stick": ["sticks"], "leaf": ["leaves"], "pinch": ["pinches"],
            "dash": ["dashes"], "small": [], "medium": [], "large": [],
        ]
        return spellings.reduce(into: [:]) { found, unit in
            for spelling in unit.value + [unit.key] { found[spelling] = unit.key }
        }
    }()

    /// Measures that are not standard units, so they are kept as written.
    private static let otherMeasures: Set<String> = [
        "knob", "knobs", "handful", "handfuls", "sachet", "sachets", "cube", "cubes", "envelope", "envelopes",
        "packet", "packets", "tin", "tins", "tub", "tubs", "rasher", "rashers", "drop", "drops", "splash", "splashes", "container", "containers", "sheet", "sheets",
    ]
}
