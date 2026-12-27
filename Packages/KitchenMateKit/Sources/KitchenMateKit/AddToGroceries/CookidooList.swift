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

    /// Whether shared text has the list's layout: a category header first, and every other line
    /// either a header or indented deeper than the header above it.
    public static func recognises(_ text: String) -> Bool {
        var headerIndent: Int?
        var hasItem = false
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = IngredientParser.unescape(String(raw))
            if line.allSatisfy(\.isWhitespace) { continue }
            let indent = line.prefix(while: \.isWhitespace).count
            if let headerIndent, indent > headerIndent {
                hasItem = true
            } else if isHeader(line) {
                headerIndent = indent
            } else {
                return false
            }
        }
        return hasItem
    }

    private static func isHeader(_ line: String) -> Bool {
        line.contains(where: \.isLetter) && !line.contains { $0.isLowercase || $0.isNumber }
    }
}
