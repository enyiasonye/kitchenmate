import Foundation
import Testing
@testable import KitchenMateKit

let t0 = Date(timeIntervalSince1970: 1_797_336_000)

@MainActor func makeEngine(_ store: InMemoryStore, _ remote: FakeRemote, now: @escaping @Sendable () -> Date = { t0 }) -> SyncEngine {
    SyncEngine(store: store, remote: remote, now: now, sleep: { _ in try? await Task.sleep(for: .seconds(3600)) })
}

private func row(_ id: UUID, _ at: PGTimestamp, deleted: PGTimestamp? = nil, _ fields: Fields = [:]) -> RemoteRow {
    RemoteRow(id: id, updatedAt: at, deletedAt: deleted, fields: fields)
}

@MainActor @Test func firstDownloadMirrorsEveryTableAndMarksComplete() async {
    let store = InMemoryStore(), remote = FakeRemote()
    let a = UUID(), b = UUID()
    await remote.seed(.items, row(a, "2026-12-14T10:00:00.100000+00:00", ["name": .string("Milk")]))
    await remote.seed(.aliases, row(b, "2026-12-14T11:00:00+00:00", ["phrase": .string("whole milk")]))
    let engine = makeEngine(store, remote)
    #expect(engine.state == .needsFirstDownload)

    await engine.start()

    #expect(engine.state == .ready)
    #expect(await store.record(.items, id: a)?.fields["name"] == .string("Milk"))
    #expect(await store.record(.aliases, id: b)?.fields["phrase"] == .string("whole milk"))
    for table in SyncTable.allCases { #expect(await store.cursor(table) != nil) } // empty tables are complete too
}

@MainActor @Test func deltaPullOnlyFetchesChangesAndAppliesTombstones() async {
    let store = InMemoryStore(), remote = FakeRemote()
    let a = UUID(), b = UUID()
    await remote.seed(.items, row(a, "2026-12-14T10:00:00+00:00", ["name": .string("Milk")]))
    await remote.seed(.items, row(b, "2026-12-14T10:00:01+00:00", ["name": .string("Eggs")]))
    let engine = makeEngine(store, remote)
    await engine.start()

    await remote.seed(.items, row(a, "2026-12-14T12:00:00+00:00", deleted: "2026-12-14T12:00:00+00:00", ["name": .string("Milk")]))
    await remote.seed(.items, row(b, "2026-12-14T10:00:01+00:00", ["name": .string("Changed but not newer")]))
    await engine.refresh()

    #expect(await store.record(.items, id: a)?.deletedAt != nil)          // tombstone kept, hidden from readers
    #expect(await engine.liveRecords(.items).map(\.id) == [b])
    #expect(await store.cursor(.items) == "2026-12-14T12:00:00+00:00")
}

@MainActor @Test func pulledRowsDoNotClobberFieldsWithPendingEdits() async {
    let store = InMemoryStore(), remote = FakeRemote()
    let id = UUID()
    await remote.seed(.groceryEntries, row(id, "2026-12-14T10:00:00+00:00", ["buy_count": .number(1), "ticked": .bool(false)]))
    let engine = makeEngine(store, remote)
    await engine.start()

    await remote.setOnline(false)
    await engine.edit(.groceryEntries, id: id, fields: ["buy_count": .number(5)])
    await remote.setOnline(true)
    await remote.seed(.groceryEntries, row(id, "2026-12-14T13:00:00+00:00", ["buy_count": .number(2), "ticked": .bool(true)]))
    // Pull only (no flush) to see merge behaviour with the edit still queued.
    await engine.pullAll()

    let r = await store.record(.groceryEntries, id: id)
    #expect(r?.fields["buy_count"] == .number(5)) // pending local edit wins until it lands
    #expect(r?.fields["ticked"] == .bool(true))   // everything else follows the server
}
