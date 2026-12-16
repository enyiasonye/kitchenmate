import Testing
@testable import KitchenMateKit

@Test func backoffDoublesFromBaseAndCaps() {
    let b = Backoff(base: 2, cap: 30)
    #expect([1, 2, 3, 4, 5, 6].map { b.delay(afterFailures: $0) } == [2, 4, 8, 16, 30, 30])
    #expect(b.delay(afterFailures: 0) == 0)
    #expect(b.delay(afterFailures: 500) == 30)
}
