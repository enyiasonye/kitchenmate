import Foundation

/// The one normalisation behind Item matching. `aliases.phrase` stores its output.
public enum PhraseMatcher {
    /// Lowercased, punctuation stripped, whitespace collapsed, each word singularised.
    public static func normalize(_ phrase: String) -> String {
        var text = ""
        for character in phrase.lowercased() {
            if character == "'" || character == "’" { continue } // "frank's" is one word
            text.append(character.isLetter || character.isNumber ? character : " ")
        }
        return text.split(separator: " ").map { singular(String($0)) }.joined(separator: " ")
    }

    private static let irregular = [
        "leaves": "leaf", "halves": "half", "loaves": "loaf",
        "chilies": "chili", "chilis": "chili", "kiwis": "kiwi",
    ]
    /// Singulars ending in "e" that the suffix rules below would cut too short.
    private static let endsInE: Set<String> = [
        "pie", "cookie", "brownie", "veggie", "smoothie", "quiche", "brioche", "ganache", "mousse",
    ]

    private static func singular(_ word: String) -> String {
        if let known = irregular[word] { return known }
        guard word.count > 3, word.hasSuffix("s") else { return word }
        let stem = String(word.dropLast())
        if endsInE.contains(stem) { return stem }
        if ["ss", "us", "is"].contains(where: word.hasSuffix) { return word }
        if word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if ["oes", "ches", "shes", "xes", "sses", "zzes"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        return stem
    }
}
