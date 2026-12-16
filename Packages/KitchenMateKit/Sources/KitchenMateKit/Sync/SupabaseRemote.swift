import Foundation
import Supabase

/// `RemoteBackend` over supabase-swift: PostgREST under RLS, Postgres rpc, Realtime for change nudges.
public final class SupabaseRemote: RemoteBackend, @unchecked Sendable {
    private let client: SupabaseClient
    public init(client: SupabaseClient) { self.client = client }

    public func pull(_ table: SyncTable, since: String?, limit: Int) async throws -> [RemoteRow] {
        try await mapped {
            var query = client.from(table.rawValue).select()
            if let since { query = query.gte("updated_at", value: since) }
            let data = try await query.order("updated_at", ascending: true).order("id").limit(limit).execute().data
            return try Self.decodeRows(data)
        }
    }

    public func fetch(_ table: SyncTable, id: UUID) async throws -> RemoteRow? {
        try await mapped {
            let data = try await client.from(table.rawValue).select().eq("id", value: id.uuidString).limit(1).execute().data
            return try Self.decodeRows(data).first
        }
    }

    public func upsert(_ table: SyncTable, id: UUID, fields: Fields) async throws {
        var row = fields
        row["id"] = .string(id.uuidString)
        try await mapped { _ = try await client.from(table.rawValue).upsert(row, onConflict: "id").execute() }
    }

    public func update(_ table: SyncTable, id: UUID, fields: Fields) async throws {
        try await mapped { _ = try await client.from(table.rawValue).update(fields).eq("id", value: id.uuidString).execute() }
    }

    public func rpc(_ name: String, params: Fields) async throws -> JSONValue {
        try await mapped {
            let data = try await client.rpc(name, params: params).execute().data
            return (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .null
        }
    }

    public func changes() -> AsyncStream<Void> {
        let client = client
        return AsyncStream { continuation in
            let task = Task {
                let channel = client.channel("kitchenmate-sync")
                let stream = channel.postgresChange(AnyAction.self, schema: "public")
                do { try await channel.subscribeWithError() } catch { continuation.finish(); return }
                for await _ in stream { continuation.yield() }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                Task { await client.removeChannel(client.channel("kitchenmate-sync")) }
            }
        }
    }

    // MARK: -

    static func decodeRows(_ data: Data) throws -> [RemoteRow] {
        try JSONDecoder().decode([Fields].self, from: data).compactMap { raw in
            var fields = raw
            guard case .string(let idText)? = fields.removeValue(forKey: "id"), let id = UUID(uuidString: idText),
                  case .string(let updatedAt)? = fields.removeValue(forKey: "updated_at") else { return nil }
            var deletedAt: String?
            if case .string(let d)? = fields.removeValue(forKey: "deleted_at") { deletedAt = d }
            return RemoteRow(id: id, updatedAt: updatedAt, deletedAt: deletedAt, fields: fields)
        }
    }

    /// Postgres answered with an error code → the write is refused for good. Anything else
    /// (no network, gateway trouble, expired JWT being refreshed) is worth retrying.
    /// JWT trouble (PGRST3xx), connection (08), resource limits (53), operator intervention/timeouts (57), rollbacks (40).
    private static let transientCodePrefixes = ["PGRST3", "08", "53", "57", "40"]

    static func classify(_ error: Error) -> RemoteError {
        if let e = error as? RemoteError { return e }
        if let e = error as? PostgrestError, let code = e.code, !transientCodePrefixes.contains(where: code.hasPrefix) {
            return .rejected(e.message)
        }
        return .transient
    }

    private func mapped<T>(_ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch { throw Self.classify(error) }
    }
}
