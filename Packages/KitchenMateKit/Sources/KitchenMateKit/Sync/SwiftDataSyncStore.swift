import Foundation
import SwiftData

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
@ModelActor
public actor SwiftDataSyncStore: SyncStore {
    private func key(_ t: SyncTable, _ id: UUID) -> String { "\(t.rawValue)/\(id.uuidString)" }

    private func model(_ t: SyncTable, _ id: UUID) -> MirrorRecordModel? {
        let k = key(t, id)
        return try? modelContext.fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.key == k })).first
    }

    private func commit() { try? modelContext.save() }

    public func cursor(_ table: SyncTable) -> String? {
        let t = table.rawValue
        return try? modelContext.fetch(FetchDescriptor<CursorModel>(predicate: #Predicate { $0.table == t })).first?.value
    }

    public func setCursor(_ table: SyncTable, _ value: String) {
        let t = table.rawValue
        if let m = try? modelContext.fetch(FetchDescriptor<CursorModel>(predicate: #Predicate { $0.table == t })).first {
            m.value = value
        } else {
            modelContext.insert(CursorModel(table: t, value: value))
        }
        commit()
    }

    public func record(_ table: SyncTable, id: UUID) -> MirrorRecord? { model(table, id).flatMap(Self.record) }

    public func save(_ record: MirrorRecord) {
        let data = (try? JSONEncoder().encode(record.fields)) ?? Data("{}".utf8)
        if let m = model(record.table, record.id) {
            m.fieldsJSON = data; m.updatedAt = record.updatedAt; m.deletedAt = record.deletedAt
        } else {
            modelContext.insert(MirrorRecordModel(key: key(record.table, record.id), table: record.table.rawValue,
                rowId: record.id, fieldsJSON: data, updatedAt: record.updatedAt, deletedAt: record.deletedAt))
        }
        commit()
    }

    public func remove(_ table: SyncTable, id: UUID) {
        if let m = model(table, id) { modelContext.delete(m); commit() }
    }

    public func records(_ table: SyncTable) -> [MirrorRecord] {
        let t = table.rawValue
        let models = (try? modelContext.fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.table == t }))) ?? []
        return models.compactMap(Self.record)
    }

    public func purgeTombstones(before date: Date) {
        let all = (try? modelContext.fetch(FetchDescriptor<MirrorRecordModel>(predicate: #Predicate { $0.deletedAt != nil }))) ?? []
        for m in all {
            if let d = m.deletedAt, let t = PGTimestamp.parse(d), t < date.timeIntervalSince1970 { modelContext.delete(m) }
        }
        commit()
    }

    public func enqueue(id: UUID, _ operation: OutboxOperation, now: Date) {
        let existing = (try? modelContext.fetch(FetchDescriptor<OutboxModel>(predicate: #Predicate { $0.id == id }))) ?? []
        guard existing.isEmpty, let data = try? JSONEncoder().encode(operation) else { return }
        var last = FetchDescriptor<OutboxModel>(sortBy: [SortDescriptor(\.seq, order: .reverse)])
        last.fetchLimit = 1
        let seq = ((try? modelContext.fetch(last).first?.seq) ?? 0) + 1
        modelContext.insert(OutboxModel(id: id, seq: seq, operationJSON: data, attempts: 0, nextAttemptAt: now))
        commit()
    }

    public func outbox() -> [OutboxItem] {
        let models = (try? modelContext.fetch(FetchDescriptor<OutboxModel>(sortBy: [SortDescriptor(\.seq)]))) ?? []
        return models.compactMap { m in
            guard let op = try? JSONDecoder().decode(OutboxOperation.self, from: m.operationJSON) else { return nil }
            return OutboxItem(id: m.id, seq: m.seq, operation: op, attempts: m.attempts, nextAttemptAt: m.nextAttemptAt)
        }
    }

    public func removeOutbox(id: UUID) {
        for m in (try? modelContext.fetch(FetchDescriptor<OutboxModel>(predicate: #Predicate { $0.id == id }))) ?? [] {
            modelContext.delete(m)
        }
        commit()
    }

    public func scheduleRetry(id: UUID, attempts: Int, at: Date) {
        if let m = (try? modelContext.fetch(FetchDescriptor<OutboxModel>(predicate: #Predicate { $0.id == id })))?.first {
            m.attempts = attempts; m.nextAttemptAt = at; commit()
        }
    }

    private static func record(_ m: MirrorRecordModel) -> MirrorRecord? {
        guard let table = SyncTable(rawValue: m.table),
              let fields = try? JSONDecoder().decode(Fields.self, from: m.fieldsJSON) else { return nil }
        return MirrorRecord(table: table, id: m.rowId, fields: fields, updatedAt: m.updatedAt, deletedAt: m.deletedAt)
    }
}
