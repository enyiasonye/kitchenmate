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

    /// Whether shared text has the list's layout: a category header first, then only headers and
    /// indented item lines.
    public static func recognises(_ text: String) -> Bool {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { IngredientParser.unescape(String($0)) }
            .filter { !$0.allSatisfy(\.isWhitespace) }
        func isItem(_ line: String) -> Bool { line.first?.isWhitespace == true }
        guard let first = lines.first, !isItem(first), isHeader(first), lines.contains(where: isItem) else { return false }
        return lines.allSatisfy { isItem($0) || isHeader($0) }
    }

    private static func isHeader(_ line: String) -> Bool {
        line.contains(where: \.isLetter) && !line.contains { $0.isLowercase || $0.isNumber }
    }
}
