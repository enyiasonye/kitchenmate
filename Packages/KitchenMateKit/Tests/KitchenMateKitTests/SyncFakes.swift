import Foundation
@testable import KitchenMateKit

actor InMemoryStore: SyncStore {
    var cursors: [SyncTable: PGTimestamp] = [:]
    var rows: [String: MirrorRecord] = [:]
    var items: [OutboxItem] = []
    private var nextSeq = 1
    private func key(_ r: RowID) -> String { "\(r.table.rawValue)/\(r.id)" }

    func cursor(_ table: SyncTable) -> PGTimestamp? { cursors[table] }
    func setCursor(_ table: SyncTable, _ value: PGTimestamp) { cursors[table] = value }
    func record(_ row: RowID) -> MirrorRecord? { rows[key(row)] }
    func save(_ record: MirrorRecord) { rows[key(record.row)] = record }
    func remove(_ row: RowID) { rows[key(row)] = nil }
    func records(_ table: SyncTable) -> [MirrorRecord] { rows.values.filter { $0.table == table } }
    func purgeTombstones(before date: Date) {
        rows = rows.filter { _, r in
            guard let t = r.deletedAt?.seconds else { return true }
            return t >= date.timeIntervalSince1970
        }
    }
    func enqueue(id: UUID, _ operation: OutboxOperation, now: Date) {
        guard !items.contains(where: { $0.id == id }) else { return }
        items.append(OutboxItem(id: id, seq: nextSeq, operation: operation, attempts: 0, nextAttemptAt: now))
        nextSeq += 1
    }
    func outbox() -> [OutboxItem] { items.sorted { $0.seq < $1.seq } }
    func removeOutbox(id: UUID) { items.removeAll { $0.id == id } }
    func recordFailure(id: UUID, attempts: Int, nextAttemptAt at: Date) {
        if let i = items.firstIndex(where: { $0.id == id }) { items[i].attempts = attempts; items[i].nextAttemptAt = at }
    }
}

/// A tiny server: stores rows per table, applies writes, can be taken offline or told to reject.
actor FakeRemote: RemoteBackend {
    var tables: [SyncTable: [UUID: RemoteRow]] = [:]
    var online = true
    var rejectWith: String?
    var rejectOnlyWrites = false
    var fetchOffline = false
    var holdWrites = false
    var failAfterApplying = false // simulate a lost response: the write lands but the client sees a failure
    var log: [String] = []
    private var rpcCalls: [(name: String, params: Fields)] = []
    var clock = 0
    private var continuation: AsyncStream<Void>.Continuation?

    func setOnline(_ v: Bool) { online = v }
    func setReject(_ m: String?) { rejectWith = m }
    func setHoldWrites(_ v: Bool) { holdWrites = v }
    func setFetchOffline(_ v: Bool) { fetchOffline = v }
    func setRejectOnlyWrites(_ v: Bool) { rejectOnlyWrites = v }
    func setFailAfterApplying(_ v: Bool) { failAfterApplying = v }
    func seed(_ table: SyncTable, _ row: RemoteRow) { tables[table, default: [:]][row.id] = row }
    func row(_ table: SyncTable, _ id: UUID) -> RemoteRow? { tables[table]?[id] }
    func ping() { continuation?.yield() }

    private func stamp() -> PGTimestamp { clock += 1; return PGTimestamp(String(format: "2026-12-15T10:00:%02d.000000+00:00", clock)) }
    private func gate(write: Bool = false) throws {
        if !online { throw RemoteError.transient }
        if let rejectWith, write || !rejectOnlyWrites { throw RemoteError.rejected }
    }

    func pull(_ table: SyncTable, since: PGTimestamp?, limit: Int) throws -> [RemoteRow] {
        try gate()
        let all = (tables[table] ?? [:]).values.sorted { $0.updatedAt < $1.updatedAt }
        return Array(all.filter { since == nil || $0.updatedAt >= since! }.prefix(limit))
    }
    func fetch(_ row: RowID) throws -> RemoteRow? { try gate(); if fetchOffline { throw RemoteError.transient }; return tables[row.table]?[row.id] }
    func upsert(_ row: RowID, fields: Fields) throws {
        try gate(write: true)
        log.append("upsert \(row.table.rawValue) \(fields)")
        tables[row.table, default: [:]][row.id] = RemoteRow(id: row.id, updatedAt: stamp(), fields: fields)
        if failAfterApplying { throw RemoteError.transient }
    }
    func update(_ row: RowID, fields: Fields) async throws {
        while holdWrites { await Task.yield() }
        try gate(write: true)
        log.append("update \(row.table.rawValue) \(fields)")
        guard var r = tables[row.table]?[row.id] else { throw RemoteError.rejected }
        for (k, v) in fields {
            if k == "deleted_at" { if case .string(let s) = v { r.deletedAt = PGTimestamp(s) } else { r.deletedAt = nil } }
            else { r.fields[k] = v }
        }
        r.updatedAt = stamp()
        tables[row.table]![row.id] = r
        if failAfterApplying { throw RemoteError.transient }
    }
    func rpc(_ name: String, params: Fields) throws -> JSONValue {
        try gate(); log.append("rpc \(name)"); rpcCalls.append((name, params)); return .string("ok")
    }
    func calls(to name: String) -> [Fields] { rpcCalls.filter { $0.name == name }.map(\.params) }
    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream { c in Task { await self.setContinuation(c) } }
    }
    private func setContinuation(_ c: AsyncStream<Void>.Continuation) { continuation = c }
}
