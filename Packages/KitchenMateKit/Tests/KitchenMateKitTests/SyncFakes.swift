import Foundation
@testable import KitchenMateKit

actor InMemoryStore: SyncStore {
    var cursors: [SyncTable: String] = [:]
    var rows: [String: MirrorRecord] = [:]
    var items: [OutboxItem] = []
    private var nextSeq = 1
    private func key(_ t: SyncTable, _ id: UUID) -> String { "\(t.rawValue)/\(id)" }

    func cursor(_ table: SyncTable) -> String? { cursors[table] }
    func setCursor(_ table: SyncTable, _ value: String) { cursors[table] = value }
    func record(_ table: SyncTable, id: UUID) -> MirrorRecord? { rows[key(table, id)] }
    func save(_ record: MirrorRecord) { rows[key(record.table, record.id)] = record }
    func remove(_ table: SyncTable, id: UUID) { rows[key(table, id)] = nil }
    func records(_ table: SyncTable) -> [MirrorRecord] { rows.values.filter { $0.table == table } }
    func purgeTombstones(before date: Date) {
        rows = rows.filter { _, r in
            guard let d = r.deletedAt, let t = PGTimestamp.parse(d) else { return true }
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
    func scheduleRetry(id: UUID, attempts: Int, at: Date) {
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
    var failAfterApplying = false // simulate a lost response: the write lands but the client sees a failure
    var log: [String] = []
    var clock = 0
    private var continuation: AsyncStream<Void>.Continuation?

    func setOnline(_ v: Bool) { online = v }
    func setReject(_ m: String?) { rejectWith = m }
    func setFetchOffline(_ v: Bool) { fetchOffline = v }
    func setRejectOnlyWrites(_ v: Bool) { rejectOnlyWrites = v }
    func setFailAfterApplying(_ v: Bool) { failAfterApplying = v }
    func seed(_ table: SyncTable, _ row: RemoteRow) { tables[table, default: [:]][row.id] = row }
    func row(_ table: SyncTable, _ id: UUID) -> RemoteRow? { tables[table]?[id] }
    func ping() { continuation?.yield() }

    private func stamp() -> String { clock += 1; return String(format: "2026-12-15T10:00:%02d.000000+00:00", clock) }
    private func gate(write: Bool = false) throws {
        if !online { throw RemoteError.transient }
        if let rejectWith, write || !rejectOnlyWrites { throw RemoteError.rejected(rejectWith) }
    }

    func pull(_ table: SyncTable, since: String?, limit: Int) throws -> [RemoteRow] {
        try gate()
        let all = (tables[table] ?? [:]).values.sorted { $0.updatedAt < $1.updatedAt }
        return Array(all.filter { since == nil || $0.updatedAt >= since! }.prefix(limit))
    }
    func fetch(_ table: SyncTable, id: UUID) throws -> RemoteRow? { try gate(); if fetchOffline { throw RemoteError.transient }; return tables[table]?[id] }
    func upsert(_ table: SyncTable, id: UUID, fields: Fields) throws {
        try gate(write: true)
        log.append("upsert \(table.rawValue) \(fields)")
        tables[table, default: [:]][id] = RemoteRow(id: id, updatedAt: stamp(), fields: fields)
        if failAfterApplying { throw RemoteError.transient }
    }
    func update(_ table: SyncTable, id: UUID, fields: Fields) throws {
        try gate(write: true)
        log.append("update \(table.rawValue) \(fields)")
        guard var r = tables[table]?[id] else { throw RemoteError.rejected("no such row") }
        for (k, v) in fields {
            if k == "deleted_at" { if case .string(let s) = v { r.deletedAt = s } else { r.deletedAt = nil } }
            else { r.fields[k] = v }
        }
        r.updatedAt = stamp()
        tables[table]![id] = r
        if failAfterApplying { throw RemoteError.transient }
    }
    func rpc(_ name: String, params: Fields) throws -> JSONValue {
        try gate(); log.append("rpc \(name)"); return .string("ok")
    }
    nonisolated func changes() -> AsyncStream<Void> {
        AsyncStream { c in Task { await self.setContinuation(c) } }
    }
    private func setContinuation(_ c: AsyncStream<Void>.Continuation) { continuation = c }
}
