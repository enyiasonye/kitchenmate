import Foundation

/// Parses Postgres `timestamptz` text ("2026-12-15T10:00:00.123456+00:00") keeping microseconds,
/// so cursor comparison does not depend on how many fraction digits the server printed.
enum PGTimestamp {
    static func parse(_ s: String) -> TimeInterval? {
        var base = s
        var fraction = 0.0
        if let dot = s.firstIndex(of: ".") {
            let rest = s[s.index(after: dot)...]
            let digits = rest.prefix { $0.isNumber }
            fraction = Double("0." + digits) ?? 0
            base = String(s[..<dot]) + String(rest.dropFirst(digits.count))
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: base).map { $0.timeIntervalSince1970 + fraction }
    }

    static func isLater(_ a: String, than b: String) -> Bool {
        guard let x = parse(a), let y = parse(b) else { return a > b }
        return x > y
    }
}
