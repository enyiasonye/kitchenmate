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

/// Names of the three bookkeeping columns every synced table carries.
public enum Column {
    public static let id = "id"
    public static let updatedAt = "updated_at"
    public static let deletedAt = "deleted_at"
}

/// Every table mirrored on the device. Raw values are the Postgres table names.
public enum SyncTable: String, Codable, CaseIterable, Sendable {
    case households, householdMembers = "household_members", products, items, aliases
    case groceryEntries = "grocery_entries", groceryEntrySources = "grocery_entry_sources"
    case syncedListRuns = "synced_list_runs", settings, deviceTokens = "device_tokens"
}

/// A row's address: table plus id.
public struct RowID: Hashable, Codable, Sendable {
    public let table: SyncTable
    public let id: UUID
    public init(_ table: SyncTable, _ id: UUID) { self.table = table; self.id = id }
}

/// Postgres `timestamptz` text ("2026-12-15T10:00:00.123456+00:00"). Keeps the server's exact text for
/// cursors, and compares by instant (microseconds included) so it never depends on how many fraction
/// digits the server printed.
public struct PGTimestamp: Hashable, Comparable, Codable, Sendable, ExpressibleByStringLiteral {
    public static let epoch: PGTimestamp = "1970-01-01T00:00:00+00:00"

    public let text: String
    /// Seconds since 1970, or nil if the text is not a timestamp.
    public let seconds: TimeInterval?

    public init(_ text: String) { self.text = text; self.seconds = Self.parse(text) }
    public init(stringLiteral value: String) { self.init(value) }
    public init(date: Date) { self.init(ISO8601DateFormatter().string(from: date)) }
    public init(from decoder: Decoder) throws { self.init(try decoder.singleValueContainer().decode(String.self)) }
    public func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(text) }

    public static func == (a: Self, b: Self) -> Bool { a.seconds != nil && b.seconds != nil ? a.seconds == b.seconds : a.text == b.text }
    public static func < (a: Self, b: Self) -> Bool {
        if let x = a.seconds, let y = b.seconds { return x < y }
        return a.text < b.text
    }
    public func hash(into h: inout Hasher) { if let seconds { h.combine(seconds) } else { h.combine(text) } }

    private static func parse(_ s: String) -> TimeInterval? {
        var base = s
        var fraction = 0.0
        if let dot = s.firstIndex(of: ".") {
            let rest = s[s.index(after: dot)...]
            let digits = rest.prefix { $0.isNumber }
            fraction = Double("0." + digits) ?? 0
            base = String(s[..<dot]) + String(rest.dropFirst(digits.count))
        }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: base).map { $0.timeIntervalSince1970 + fraction }
    }
}

/// One row as the server sent it. `fields` holds every column except the three bookkeeping ones.
public struct RemoteRow: Equatable, Sendable {
    public var id: UUID
    public var updatedAt: PGTimestamp
    public var deletedAt: PGTimestamp?
    public var fields: Fields
    public init(id: UUID, updatedAt: PGTimestamp, deletedAt: PGTimestamp? = nil, fields: Fields = [:]) {
        self.id = id; self.updatedAt = updatedAt; self.deletedAt = deletedAt; self.fields = fields
    }
}

public enum RemoteError: Error, Equatable, Sendable {
    /// No connection, timeout or server trouble: keep the change and try again later.
    case transient
    /// The server refused the change (RLS, constraint, validation): it will never succeed.
    case rejected
}

/// Seam over Supabase so sync logic is testable without a network.
public protocol RemoteBackend: Sendable {
    /// Rows with `updated_at >= since` (all rows when nil), oldest first, at most `limit`.
    func pull(_ table: SyncTable, since: PGTimestamp?, limit: Int) async throws -> [RemoteRow]
    func fetch(_ row: RowID) async throws -> RemoteRow?
    /// Idempotent: inserts the full row, or overwrites it when the id already exists.
    func upsert(_ row: RowID, fields: Fields) async throws
    /// Idempotent: sets exactly these columns on an existing row.
    func update(_ row: RowID, fields: Fields) async throws
    func rpc(_ name: String, params: Fields) async throws -> JSONValue
    /// Fires when the server reports a change while the app is foregrounded.
    func changes() -> AsyncStream<Void>
}

public struct MirrorRecord: Equatable, Sendable {
    public var row: RowID
    public var fields: Fields
    public var updatedAt: PGTimestamp
    public var deletedAt: PGTimestamp?

    public var table: SyncTable { row.table }
    public var id: UUID { row.id }

    public init(table: SyncTable, id: UUID, fields: Fields, updatedAt: PGTimestamp, deletedAt: PGTimestamp? = nil) {
        self.row = RowID(table, id); self.fields = fields; self.updatedAt = updatedAt; self.deletedAt = deletedAt
    }

    public init(_ table: SyncTable, from remote: RemoteRow) {
        self.init(table: table, id: remote.id, fields: remote.fields, updatedAt: remote.updatedAt, deletedAt: remote.deletedAt)
    }

    /// Sets columns by name; `deleted_at` is the tombstone, everything else a field.
    public mutating func apply(_ edits: Fields) {
        for (name, value) in edits {
            if name == Column.deletedAt {
                if case .string(let s) = value { deletedAt = PGTimestamp(s) } else { deletedAt = nil }
            } else {
                fields[name] = value
            }
        }
    }

    /// Takes the named columns from `other`.
    public mutating func copy<S: Sequence>(_ names: S, from other: MirrorRecord) where S.Element == String {
        for name in names {
            if name == Column.deletedAt { deletedAt = other.deletedAt }
            else if let v = other.fields[name] { fields[name] = v }
        }
    }
}

public struct OutboxOperation: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case upsert, update }
    public let kind: Kind
    public let row: RowID
    public let fields: Fields

    public static func upsert(table: SyncTable, id: UUID, fields: Fields) -> Self {
        Self(kind: .upsert, row: RowID(table, id), fields: fields)
    }
    public static func update(table: SyncTable, id: UUID, fields: Fields) -> Self {
        Self(kind: .update, row: RowID(table, id), fields: fields)
    }

    public var table: SyncTable { row.table }
    public var rowId: UUID { row.id }

    func send(to remote: any RemoteBackend) async throws {
        switch kind {
        case .upsert: try await remote.upsert(row, fields: fields)
        case .update: try await remote.update(row, fields: fields)
        }
    }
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
    func cursor(_ table: SyncTable) async -> PGTimestamp?
    func setCursor(_ table: SyncTable, _ value: PGTimestamp) async
    func record(_ row: RowID) async -> MirrorRecord?
    func save(_ record: MirrorRecord) async
    func remove(_ row: RowID) async
    func records(_ table: SyncTable) async -> [MirrorRecord]
    /// Hard-deletes tombstones whose `deletedAt` is before `date` (the server purges at 30 days).
    func purgeTombstones(before date: Date) async

    func enqueue(id: UUID, _ operation: OutboxOperation, now: Date) async
    /// Ordered by `seq`.
    func outbox() async -> [OutboxItem]
    func removeOutbox(id: UUID) async
    /// Persists a failed attempt: how many so far, and when the next one may run.
    func recordFailure(id: UUID, attempts: Int, nextAttemptAt: Date) async
}

public extension SyncStore {
    func record(_ table: SyncTable, id: UUID) async -> MirrorRecord? { await record(RowID(table, id)) }
    func remove(_ table: SyncTable, id: UUID) async { await remove(RowID(table, id)) }
}
