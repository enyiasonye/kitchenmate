import Foundation
import OSLog
import SwiftData

private let syncLog = Logger(subsystem: "com.roehaus.kitchenmate", category: "sync")

@Model final class MirrorRecordModel {
    @Attribute(.unique) var key: String
    var table: String
    var rowId: UUID
    var fieldsJSON: Data
    var updatedAt: String
    var deletedAt: String?
    init(key: String, table: String, rowId: UUID, fieldsJSON: Data, updatedAt: String, deletedAt: String?) {
        self.key = key; self.table = table; self.rowId = rowId
        self.fieldsJSON = fieldsJSON; self.updatedAt = updatedAt; self.deletedAt = deletedAt
    }
}

@Model final class OutboxModel {
    @Attribute(.unique) var id: UUID
    var seq: Int
    var operationJSON: Data
    var attempts: Int
    var nextAttemptAt: Date
    init(id: UUID, seq: Int, operationJSON: Data, attempts: Int, nextAttemptAt: Date) {
        self.id = id; self.seq = seq; self.operationJSON = operationJSON
        self.attempts = attempts; self.nextAttemptAt = nextAttemptAt
    }
}

@Model final class CursorModel {
    @Attribute(.unique) var table: String
    var value: String
    init(table: String, value: String) { self.table = table; self.value = value }
}

public enum SyncStoreFactory {
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try ModelContainer(
            for: MirrorRecordModel.self, OutboxModel.self, CursorModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory))
    }
}

/// SwiftData-backed mirror, cursors and outbox. Runs on its own actor, off the main thread.
/// Storage errors are logged (category "sync") rather than thrown: the mirror is a cache, and the
/// next pull repairs a lost write.
@ModelActor
public actor SwiftDataSyncStore: SyncStore {
    // MARK: Lookups

    private func fetch<M: PersistentModel>(_ descriptor: FetchDescriptor<M>) -> [M] {
        do { return try modelContext.fetch(descriptor) } catch {
            syncLog.error("fetch failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func commit() {
        do { try modelContext.save() } catch { syncLog.error("save failed: \(error.localizedDescription, privacy: .public)") }
    }

    private func mirrorModel(_ row: RowID) -> MirrorRecordModel? {
        let k = Self.key(row)
        return fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.key == k })).first
    }

    private func cursorModel(_ table: SyncTable) -> CursorModel? {
        let t = table.rawValue
        return fetch(FetchDescriptor<CursorModel>(predicate: #Predicate { $0.table == t })).first
    }

    private func outboxModel(id: UUID) -> OutboxModel? {
        fetch(FetchDescriptor<OutboxModel>(predicate: #Predicate { $0.id == id })).first
    }

    private static func key(_ row: RowID) -> String { "\(row.table.rawValue)/\(row.id.uuidString)" }

    // MARK: Cursors and mirror

    public func cursor(_ table: SyncTable) -> PGTimestamp? { cursorModel(table).map { PGTimestamp($0.value) } }

    public func setCursor(_ table: SyncTable, _ value: PGTimestamp) {
        if let m = cursorModel(table) { m.value = value.text } else {
            modelContext.insert(CursorModel(table: table.rawValue, value: value.text))
        }
        commit()
    }

    public func record(_ row: RowID) -> MirrorRecord? { mirrorModel(row).flatMap(Self.record) }

    public func save(_ record: MirrorRecord) {
        let data: Data
        do { data = try JSONEncoder().encode(record.fields) } catch {
            syncLog.error("encode failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        if let m = mirrorModel(record.row) {
            m.fieldsJSON = data; m.updatedAt = record.updatedAt.text; m.deletedAt = record.deletedAt?.text
        } else {
            modelContext.insert(MirrorRecordModel(
                key: Self.key(record.row), table: record.table.rawValue, rowId: record.id, fieldsJSON: data,
                updatedAt: record.updatedAt.text, deletedAt: record.deletedAt?.text))
        }
        commit()
    }

    public func remove(_ row: RowID) {
        if let m = mirrorModel(row) { modelContext.delete(m); commit() }
    }

    public func records(_ table: SyncTable) -> [MirrorRecord] {
        let t = table.rawValue
        return fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.table == t })).compactMap(Self.record)
    }

    public func purgeTombstones(before date: Date) {
        for m in fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.deletedAt != nil })) {
            if let d = m.deletedAt, let t = PGTimestamp(d).seconds, t < date.timeIntervalSince1970 { modelContext.delete(m) }
        }
        commit()
    }

    // MARK: Outbox

    public func enqueue(id: UUID, _ operation: OutboxOperation, now: Date) {
        guard outboxModel(id: id) == nil else { return }
        let data: Data
        do { data = try JSONEncoder().encode(operation) } catch {
            syncLog.error("encode failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        var last = FetchDescriptor<OutboxModel>(sortBy: [SortDescriptor(\.seq, order: .reverse)])
        last.fetchLimit = 1
        let seq = (fetch(last).first?.seq ?? 0) + 1
        modelContext.insert(OutboxModel(id: id, seq: seq, operationJSON: data, attempts: 0, nextAttemptAt: now))
        commit()
    }

    public func outbox() -> [OutboxItem] {
        fetch(FetchDescriptor<OutboxModel>(sortBy: [SortDescriptor(\.seq)])).compactMap { m in
            guard let op = try? JSONDecoder().decode(OutboxOperation.self, from: m.operationJSON) else {
                syncLog.error("undecodable outbox entry \(m.id.uuidString, privacy: .public)")
                return nil
            }
            return OutboxItem(id: m.id, seq: m.seq, operation: op, attempts: m.attempts, nextAttemptAt: m.nextAttemptAt)
        }
    }

    public func removeOutbox(id: UUID) {
        if let m = outboxModel(id: id) { modelContext.delete(m); commit() }
    }

    public func recordFailure(id: UUID, attempts: Int, nextAttemptAt: Date) {
        if let m = outboxModel(id: id) { m.attempts = attempts; m.nextAttemptAt = nextAttemptAt; commit() }
    }

    private static func record(_ m: MirrorRecordModel) -> MirrorRecord? {
        guard let table = SyncTable(rawValue: m.table), let fields = try? JSONDecoder().decode(Fields.self, from: m.fieldsJSON) else {
            syncLog.error("undecodable mirror row \(m.key, privacy: .public)")
            return nil
        }
        return MirrorRecord(table: table, id: m.rowId, fields: fields,
                            updatedAt: PGTimestamp(m.updatedAt), deletedAt: m.deletedAt.map { PGTimestamp($0) })
    }
}
