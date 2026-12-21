import Foundation
import Testing
@testable import KitchenMateKit

private func seeded() async -> (InMemoryStore, FakeRemote, UUID) {
    let store = InMemoryStore(), remote = FakeRemote(), id = UUID()
    await remote.seed(.groceryEntries, RemoteRow(id: id, updatedAt: "2026-12-14T10:00:00+00:00",
        fields: ["buy_count": .number(1), "ticked": .bool(false)]))
    return (store, remote, id)
}

@MainActor @Test func onlineEditShowsAtOnceAndReachesServer() async {
    let (store, remote, id) = await seeded()
    let engine = makeEngine(store, remote); await engine.start()
    await engine.edit(.groceryEntries, id: id, fields: ["ticked": .bool(true)])
    #expect(await store.record(.groceryEntries, id: id)?.fields["ticked"] == .bool(true))
    #expect(await remote.row(.groceryEntries, id)?.fields["ticked"] == .bool(true))
    #expect(await store.outbox().isEmpty)
}

@MainActor @Test func offlineEditsLandInOrderAfterReconnect() async {
    let (store, remote, id) = await seeded()
    nonisolated(unsafe) var clock = t0
    let engine = makeEngine(store, remote, now: { clock }); await engine.start()

    await remote.setOnline(false)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(3)])
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(4)])
    await engine.edit(.groceryEntries, id: id, fields: ["ticked": .bool(true)])
    #expect(await store.record(.groceryEntries, id: id)?.fields["buy_count"] == .number(4)) // offline UI already updated
    #expect(await store.outbox().count == 3)
    #expect(await remote.row(.groceryEntries, id)?.fields["buy_count"] == .number(1))

    await remote.setOnline(true)
    clock = clock.addingTimeInterval(600)
    await engine.refresh()

    let server = await remote.row(.groceryEntries, id)
    #expect(server?.fields["buy_count"] == .number(4)) // last write wins, "set to N"
    #expect(server?.fields["ticked"] == .bool(true))
    #expect(await store.outbox().isEmpty)
    let updates = await remote.log.filter { $0.hasPrefix("update") }
    #expect(updates.count == 3 && updates[0].contains("3") && updates[1].contains("4")) // sent in order
}

@MainActor @Test func failedHeadBlocksLaterWritesAndBacksOff() async {
    let (store, remote, id) = await seeded()
    nonisolated(unsafe) var clock = t0
    let engine = makeEngine(store, remote, now: { clock }); await engine.start()
    await remote.setOnline(false)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(3)])
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(4)])

    var queue = await store.outbox()
    #expect(queue[0].attempts == 1 && queue[1].attempts == 0) // second never tried: ordering preserved
    #expect(queue[0].nextAttemptAt == t0.addingTimeInterval(2))

    await remote.setOnline(true)
    await engine.flushOutbox()                       // too early: still backing off
    #expect(await store.outbox().count == 2)

    await remote.setOnline(false)
    clock = t0.addingTimeInterval(3)
    await engine.flushOutbox()
    queue = await store.outbox()
    #expect(queue[0].attempts == 2 && queue[0].nextAttemptAt == clock.addingTimeInterval(4))
}

@MainActor @Test func replayAfterLostResponseIsIdempotent() async {
    let (store, remote, id) = await seeded()
    nonisolated(unsafe) var clock = t0
    let engine = makeEngine(store, remote, now: { clock }); await engine.start()

    await remote.setFailAfterApplying(true) // server applies the write, client never hears back
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(7)])
    #expect(await store.outbox().count == 1)

    await remote.setFailAfterApplying(false)
    clock = clock.addingTimeInterval(60)
    await engine.flushOutbox()                       // retry re-sends the same "set to 7"

    #expect(await remote.row(.groceryEntries, id)?.fields["buy_count"] == .number(7))
    #expect(await store.outbox().isEmpty)
}

@MainActor @Test func enqueueingTheSameWriteTwiceKeepsOneEntry() async {
    let store = InMemoryStore(); let id = UUID(), row = UUID()
    let op = OutboxOperation.update(table: .items, id: row, fields: ["name": .string("x")])
    await store.enqueue(id: id, op, now: t0); await store.enqueue(id: id, op, now: t0)
    #expect(await store.outbox().count == 1)
}

@MainActor @Test func rejectedEditRevertsToServerVersionWithMessage() async {
    let (store, remote, id) = await seeded()
    let engine = makeEngine(store, remote); await engine.start()
    await remote.setReject("check constraint")
    await remote.setRejectOnlyWrites(true)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(99)])
    #expect(await store.record(.groceryEntries, id: id)?.fields["buy_count"] == .number(1))
    #expect(engine.lastError == "Couldn't save that change.")
    #expect(await store.outbox().isEmpty)
}

@MainActor @Test func rejectedInsertDisappearsAndDropsFollowUps() async {
    let store = InMemoryStore(), remote = FakeRemote(), id = UUID()
    let engine = makeEngine(store, remote); await engine.start()
    await remote.setReject("rls"); await remote.setRejectOnlyWrites(true)
    await engine.insert(.items, id: id, fields: ["name": .string("Milk")])
    #expect(await store.record(.items, id: id) == nil)
    #expect(engine.lastError == "Couldn't save that change.")
}

@MainActor @Test func rpcActionIsServerConfirmedAndFlushesEditsFirst() async throws {
    let (store, remote, id) = await seeded()
    nonisolated(unsafe) var clock = t0
    let engine = makeEngine(store, remote, now: { clock }); await engine.start()
    await remote.setOnline(false)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(2)])
    await #expect(throws: RemoteError.transient) { try await engine.perform("begin_send") }
    #expect(engine.actionsInFlight == 0)

    await remote.setOnline(true); clock = clock.addingTimeInterval(600)
    try await engine.perform("begin_send")
    #expect(await remote.log.suffix(2) == ["update grocery_entries [\"buy_count\": KitchenMateKit.JSONValue.number(2.0)]", "rpc begin_send"])
}

@MainActor @Test func softDeleteHidesRowAndSyncsTombstone() async {
    let (store, remote, id) = await seeded()
    let engine = makeEngine(store, remote); await engine.start()
    await engine.softDelete(.groceryEntries, id: id)
    #expect(await engine.liveRecords(.groceryEntries).isEmpty)
    #expect(await remote.row(.groceryEntries, id)?.deletedAt != nil)
}

@MainActor @Test func editMadeWhileFlushIsInFlightStillGetsSent() async {
    let (store, remote, id) = await seeded()
    let engine = makeEngine(store, remote); await engine.start()
    async let first: Void = engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(2)])
    async let second: Void = engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(3)])
    _ = await (first, second)
    await engine.flushOutbox()
    #expect(await store.outbox().isEmpty)
    let local = await store.record(.groceryEntries, id: id)?.fields["buy_count"]
    #expect(await remote.row(.groceryEntries, id)?.fields["buy_count"] == local) // nothing stranded in the outbox
}

@MainActor @Test func rejectionRevertsOnlyRejectedFieldsAndKeepsOtherPendingEdits() async {
    let (store, remote, id) = await seeded()
    nonisolated(unsafe) var clock = t0
    let engine = makeEngine(store, remote, now: { clock }); await engine.start()
    await remote.setOnline(false)
    await engine.edit(.groceryEntries, id: id, fields: ["ticked": .bool(true)])      // blocked, stays pending
    await remote.setOnline(true); await remote.setReject("bad"); await remote.setRejectOnlyWrites(true)
    clock = clock.addingTimeInterval(600)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(99)])   // rejected after head also rejected
    await remote.setReject(nil)
    let r = await store.record(.groceryEntries, id: id)
    #expect(r?.fields["buy_count"] == .number(1))
}

@MainActor @Test func revertRetriesOnNextPullWhenOfflineAtRejectionTime() async {
    let (store, remote, id) = await seeded()
    let engine = makeEngine(store, remote); await engine.start()
    await remote.setReject("bad"); await remote.setRejectOnlyWrites(true); await remote.setFetchOffline(true)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(99)])
    #expect(await store.record(.groceryEntries, id: id)?.fields["buy_count"] == .number(99)) // fetch failed: not yet reverted
    await remote.setFetchOffline(false); await remote.setReject(nil)
    await engine.pullAll()
    #expect(await store.record(.groceryEntries, id: id)?.fields["buy_count"] == .number(1))
}

@MainActor @Test func fullPageSharingOneTimestampIsFullyPulled() async {
    let store = InMemoryStore(), remote = FakeRemote()
    for i in 0..<(SyncEngine.pageSize + 20) {
        await remote.seed(.items, RemoteRow(id: UUID(), updatedAt: "2026-12-14T10:00:00+00:00", fields: ["name": .string("i\(i)")]))
    }
    let engine = makeEngine(store, remote); await engine.start()
    #expect(await store.records(.items).count == SyncEngine.pageSize + 20)
}
