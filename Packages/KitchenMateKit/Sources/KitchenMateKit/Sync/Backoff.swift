import Foundation

/// Exponential retry delay for the outbox: base × 2^attempts, capped.
public struct Backoff: Sendable {
    public var base: TimeInterval
    public var cap: TimeInterval
    public init(base: TimeInterval = 2, cap: TimeInterval = 300) { self.base = base; self.cap = cap }

    /// Delay before retry number `attempts` (1 = after the first failure).
    public func delay(afterFailures attempts: Int) -> TimeInterval {
        guard attempts > 0 else { return 0 }
        return min(cap, base * pow(2, Double(min(attempts - 1, 30))))
    }
}
