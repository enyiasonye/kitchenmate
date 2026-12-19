import Foundation
import SwiftData
import Testing
@testable import KitchenMateKit

@Test func swiftDataStoreKeepsOutboxOrderAndRecordsAcrossReopen() async throws {
    let container = try SyncStoreFactory.makeContainer(inMemory: true)
    let store = SwiftDataSyncStore(modelContainer: container)
    let row = UUID()
    await store.enqueue(id: UUID(), .update(table: .items, id: row, fields: ["name": .string("a")]), now: t0)
    await store.enqueue(id: UUID(), .update(table: .items, id: row, fields: ["name": .string("b")]), now: t0)
    let queue = await store.outbox()
    #expect(queue.map { $0.operation.fields["name"] } == [.string("a"), .string("b")])

    await store.recordFailure(id: queue[0].id, attempts: 2, nextAttemptAt: t0.addingTimeInterval(8))
    await store.removeOutbox(id: queue[1].id)
    // A second store on the same container sees what the first persisted.
    let reopened = SwiftDataSyncStore(modelContainer: container)
    let after = await reopened.outbox()
    #expect(after.count == 1 && after[0].attempts == 2 && after[0].nextAttemptAt == t0.addingTimeInterval(8))

    await store.save(MirrorRecord(table: .items, id: row, fields: ["name": .string("Milk")], updatedAt: "2026-12-14T10:00:00+00:00"))
    await store.save(MirrorRecord(table: .items, id: row, fields: ["name": .string("Oat milk")], updatedAt: "2026-12-14T11:00:00+00:00"))
    #expect(await reopened.records(.items).count == 1)
    #expect(await reopened.record(.items, id: row)?.fields["name"] == .string("Oat milk"))
    await store.setCursor(.items, "x")
    #expect(await reopened.cursor(.items) == "x")
    #expect(await reopened.cursor(.aliases) == nil)
}

@Test func swiftDataStorePurgesOldTombstonesOnly() async throws {
    let store = SwiftDataSyncStore(modelContainer: try SyncStoreFactory.makeContainer(inMemory: true))
    let old = UUID(), recent = UUID(), live = UUID()
    await store.save(MirrorRecord(table: .items, id: old, fields: [:], updatedAt: "x", deletedAt: "2026-10-01T00:00:00+00:00"))
    await store.save(MirrorRecord(table: .items, id: recent, fields: [:], updatedAt: "x", deletedAt: "2026-12-10T00:00:00+00:00"))
    await store.save(MirrorRecord(table: .items, id: live, fields: [:], updatedAt: "x"))
    await store.purgeTombstones(before: t0.addingTimeInterval(-30 * 86_400))
    #expect(Set(await store.records(.items).map(\.id)) == [recent, live])
}
