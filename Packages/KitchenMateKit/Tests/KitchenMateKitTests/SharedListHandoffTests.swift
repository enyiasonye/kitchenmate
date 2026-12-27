import Foundation
import Testing
@testable import KitchenMateKit

private func handoff() -> SharedListHandoff {
    SharedListHandoff(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
}

@Test func aSharedListWaitsUntilItIsRemoved() throws {
    let handoff = handoff()
    #expect(handoff.pending() == nil)
    try handoff.save("MEAT\n\n    1 lb beef\n")
    #expect(handoff.pending() == "MEAT\n\n    1 lb beef\n")
    #expect(handoff.pending() != nil)
    handoff.remove("MEAT\n\n    1 lb beef\n")
    #expect(handoff.pending() == nil)
}

@Test func aNewerShareSurvivesRemovingTheReviewedOne() throws {
    let handoff = handoff()
    try handoff.save("old")
    try handoff.save("new")
    handoff.remove("old")
    #expect(handoff.pending() == "new")
}
