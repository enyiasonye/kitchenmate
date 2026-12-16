import Foundation

/// Minimal JSON value so rows and field edits stay table-agnostic.
public enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
}

public typealias Fields = [String: JSONValue]

/// Every table mirrored on the device. Raw values are the Postgres table names.
public enum SyncTable: String, Codable, CaseIterable, Sendable {
    case households, householdMembers = "household_members", products, items, aliases
    case groceryEntries = "grocery_entries", groceryEntrySources = "grocery_entry_sources"
    case syncedListRuns = "synced_list_runs", settings, deviceTokens = "device_tokens"
}

/// One row as the server sent it. `fields` holds every column except the three below.
public struct RemoteRow: Equatable, Sendable {
    public var id: UUID
    public var updatedAt: String
    public var deletedAt: String?
    public var fields: Fields
    public init(id: UUID, updatedAt: String, deletedAt: String? = nil, fields: Fields = [:]) {
        self.id = id; self.updatedAt = updatedAt; self.deletedAt = deletedAt; self.fields = fields
    }
}

public enum RemoteError: Error, Equatable, Sendable {
    /// No connection, timeout or server trouble: keep the change and try again later.
    case transient
    /// The server refused the change (RLS, constraint, validation): it will never succeed.
    case rejected(String)
}

/// Seam over Supabase so sync logic is testable without a network.
public protocol RemoteBackend: Sendable {
    /// Rows with `updated_at >= since` (all rows when nil), oldest first, at most `limit`.
    func pull(_ table: SyncTable, since: String?, limit: Int) async throws -> [RemoteRow]
    func fetch(_ table: SyncTable, id: UUID) async throws -> RemoteRow?
    /// Idempotent: inserts the full row, or overwrites it when the id already exists.
    func upsert(_ table: SyncTable, id: UUID, fields: Fields) async throws
    /// Idempotent: sets exactly these columns on an existing row.
    func update(_ table: SyncTable, id: UUID, fields: Fields) async throws
    func rpc(_ name: String, params: Fields) async throws -> JSONValue
    /// Fires when the server reports a change while the app is foregrounded.
    func changes() -> AsyncStream<Void>
}

public struct MirrorRecord: Equatable, Sendable {
    public var table: SyncTable
    public var id: UUID
    public var fields: Fields
    public var updatedAt: String
    public var deletedAt: String?
    public init(table: SyncTable, id: UUID, fields: Fields, updatedAt: String, deletedAt: String? = nil) {
        self.table = table; self.id = id; self.fields = fields; self.updatedAt = updatedAt; self.deletedAt = deletedAt
    }
}

public enum OutboxOperation: Codable, Equatable, Sendable {
    case upsert(table: SyncTable, id: UUID, fields: Fields)
    case update(table: SyncTable, id: UUID, fields: Fields)

    public var table: SyncTable { switch self { case .upsert(let t, _, _), .update(let t, _, _): t } }
    public var rowId: UUID { switch self { case .upsert(_, let i, _), .update(_, let i, _): i } }
    public var fields: Fields { switch self { case .upsert(_, _, let f), .update(_, _, let f): f } }
}

public struct OutboxItem: Equatable, Sendable {
    /// Client-generated; re-enqueueing the same id is a no-op.
    public var id: UUID
    public var seq: Int
    public var operation: OutboxOperation
    public var attempts: Int
    public var nextAttemptAt: Date
}

/// Local persistence seam (SwiftData in the app, in memory in tests).
public protocol SyncStore: Sendable {
    func cursor(_ table: SyncTable) async -> String?
    func setCursor(_ table: SyncTable, _ value: String) async
    func record(_ table: SyncTable, id: UUID) async -> MirrorRecord?
    func save(_ record: MirrorRecord) async
    func remove(_ table: SyncTable, id: UUID) async
    func records(_ table: SyncTable) async -> [MirrorRecord]
    /// Hard-deletes tombstones whose `deletedAt` is before `date` (the server purges at 30 days).
    func purgeTombstones(before date: Date) async

    func enqueue(id: UUID, _ operation: OutboxOperation, now: Date) async
    /// Ordered by `seq`.
    func outbox() async -> [OutboxItem]
    func removeOutbox(id: UUID) async
    func scheduleRetry(id: UUID, attempts: Int, at: Date) async
}
