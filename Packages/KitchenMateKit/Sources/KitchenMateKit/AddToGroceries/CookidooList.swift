import Foundation

/// The shopping list Cookidoo shares: all-caps category headers over item lines, then the
/// owner's own `ADDITIONAL ITEMS`.
public enum CookidooList {
    public static func parse(_ text: String) -> [ParsedIngredient] {
        var additional = false
        return text.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = IngredientParser.unescape(String(raw)).trimmingCharacters(in: .whitespaces)
            if line.isEmpty { return nil }
            // The last section: nothing under it is a header, whatever its case.
            if additional { return .whole(line) }
            if line == "ADDITIONAL ITEMS" { additional = true; return nil }
            return isHeader(line) ? nil : IngredientParser.parse(String(raw))
        }
    }

    private static func isHeader(_ line: String) -> Bool {
        line.contains(where: \.isLetter) && !line.contains { $0.isLowercase || $0.isNumber }
    }
}
