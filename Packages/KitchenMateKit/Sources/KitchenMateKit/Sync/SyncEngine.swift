import Foundation
import Observation

public enum SyncState: Equatable, Sendable {
    /// First launch: the blocking download screen shows until every table has been pulled once.
    case needsFirstDownload
    case downloading(done: Int, of: Int)
    case ready
    case downloadFailed
}

/// Local-first sync: SwiftData mirror, delta pulls, ordered idempotent outbox (ADR 6).
@MainActor @Observable
public final class SyncEngine {
    public static let epoch = "1970-01-01T00:00:00+00:00"
    public static let pageSize = 500
    public static let saveFailedMessage = "Couldn't save that change."

    public private(set) var state: SyncState = .needsFirstDownload
    public private(set) var lastError: String?
    public private(set) var isRefreshing = false
    /// Atomic rpc actions currently waiting for the server (drives the spinner).
    public private(set) var actionsInFlight = 0
    /// Bumped whenever the mirror changes, so views can reload.
    public private(set) var revision = 0

    let store: any SyncStore
    let remote: any RemoteBackend
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (TimeInterval) async -> Void
    private let backoff: Backoff
    private var isFlushing = false
    private var flushRequested = false
    private var failedReverts: [OutboxOperation] = []
    private var isPulling = false
    private var pullRequested = false
    private var retryTask: Task<Void, Never>?
    private var realtimeTask: Task<Void, Never>?

    public init(store: any SyncStore, remote: any RemoteBackend, backoff: Backoff = Backoff(),
                now: @escaping @Sendable () -> Date = { Date() },
                sleep: @escaping @Sendable (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.store = store; self.remote = remote; self.backoff = backoff; self.now = now; self.sleep = sleep
    }

    // MARK: Lifecycle

    /// Launch: block on the first download if needed, then refresh.
    public func start() async {
        if await isInitialDownloadComplete() {
            state = .ready
        } else {
            await firstDownload()
            guard state == .ready else { return }
        }
        await refresh()
    }

    /// Launch, foreground and pull-to-refresh all land here.
    public func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        await flushOutbox()
        await pullAll()
        await store.purgeTombstones(before: now().addingTimeInterval(-30 * 86_400))
    }

    /// Realtime only while foregrounded: any server change triggers a delta pull.
    public func startRealtime() {
        guard realtimeTask == nil else { return }
        let stream = remote.changes()
        realtimeTask = Task { [weak self] in
            for await _ in stream { await self?.pullAll() }
        }
    }

    public func stopRealtime() { realtimeTask?.cancel(); realtimeTask = nil }

    // MARK: Reads

    public func liveRecords(_ table: SyncTable) async -> [MirrorRecord] {
        await store.records(table).filter { $0.deletedAt == nil }
    }

    // MARK: Pull

    func isInitialDownloadComplete() async -> Bool {
        for t in SyncTable.allCases where await store.cursor(t) == nil { return false }
        return true
    }

    private func firstDownload() async {
        let tables = SyncTable.allCases
        state = .downloading(done: 0, of: tables.count)
        for (i, table) in tables.enumerated() where await store.cursor(table) == nil {
            do { try await pull(table) } catch { state = .downloadFailed; return }
            state = .downloading(done: i + 1, of: tables.count)
        }
        state = .ready
    }

    /// App entry after sign-in: make sure the Household exists (idempotent), then sync.
    public func bootstrapAndStart() async {
        _ = try? await remote.rpc("bootstrap_household", params: [:])
        await start()
    }

    /// Retry after `.downloadFailed`.
    public func retryFirstDownload() async { await start() }

    public func pullAll() async {
        if isPulling { pullRequested = true; return }
        isPulling = true
        defer { isPulling = false }
        let reverts = failedReverts
        failedReverts = []
        for op in reverts { await restore(op) }
        repeat {
            pullRequested = false
            for table in SyncTable.allCases { try? await pull(table) }
        } while pullRequested
    }

    private func pull(_ table: SyncTable) async throws {
        var cursor = await store.cursor(table)
        let pending = await pendingFields()
        var limit = Self.pageSize
        while true {
            let page = try await remote.pull(table, since: cursor, limit: limit)
            var maxStamp = cursor ?? Self.epoch
            for incoming in page {
                await merge(incoming, into: table, pending: pending[Key(table, incoming.id)] ?? [])
                if PGTimestamp.isLater(incoming.updatedAt, than: maxStamp) { maxStamp = incoming.updatedAt }
            }
            let advanced = maxStamp != (cursor ?? Self.epoch)
            await store.setCursor(table, maxStamp)
            cursor = maxStamp
            revision += 1
            if page.count < limit { break }
            // `since` is inclusive: a full page sharing one timestamp cannot move the cursor, so widen it.
            if !advanced { limit *= 2 } else { limit = Self.pageSize }
        }
    }

    /// Server wins, except for fields with an unsent local edit, which keep the optimistic value.
    private func merge(_ incoming: RemoteRow, into table: SyncTable, pending: Set<String>) async {
        var fields = incoming.fields
        var deletedAt = incoming.deletedAt
        if !pending.isEmpty, let local = await store.record(table, id: incoming.id) {
            for f in pending {
                if f == "deleted_at" { deletedAt = local.deletedAt }
                else if let v = local.fields[f] { fields[f] = v }
            }
        }
        await store.save(MirrorRecord(table: table, id: incoming.id, fields: fields,
                                      updatedAt: incoming.updatedAt, deletedAt: deletedAt))
    }

    struct Key: Hashable { let table: SyncTable; let id: UUID; init(_ t: SyncTable, _ i: UUID) { table = t; id = i } }

    private func pendingFields() async -> [Key: Set<String>] {
        var out: [Key: Set<String>] = [:]
        for item in await store.outbox() {
            out[Key(item.operation.table, item.operation.rowId), default: []].formUnion(item.operation.fields.keys)
        }
        return out
    }

    // MARK: Optimistic edits and the outbox

    /// Field edit: shown immediately, queued, sent in order. `deleted_at` makes it a soft delete.
    public func edit(_ table: SyncTable, id: UUID, fields: Fields) async {
        guard var record = await store.record(table, id: id) else { return }
        applyLocally(fields, to: &record)
        await store.save(record)
        revision += 1
        await store.enqueue(id: UUID(), .update(table: table, id: id, fields: fields), now: now())
        await flushOutbox()
    }

    /// New row, visible at once. `fields` must be the full row (household_id etc.).
    public func insert(_ table: SyncTable, id: UUID = UUID(), fields: Fields) async {
        let local = MirrorRecord(table: table, id: id, fields: fields, updatedAt: SyncEngine.epoch)
        await store.save(local)
        revision += 1
        await store.enqueue(id: UUID(), .upsert(table: table, id: id, fields: fields), now: now())
        await flushOutbox()
    }

    public func softDelete(_ table: SyncTable, id: UUID) async {
        let stamp = ISO8601DateFormatter().string(from: now())
        await edit(table, id: id, fields: ["deleted_at": .string(stamp)])
    }

    private func applyLocally(_ fields: Fields, to record: inout MirrorRecord) {
        for (k, v) in fields {
            if k == "deleted_at" { if case .string(let s) = v { record.deletedAt = s } else { record.deletedAt = nil } }
            else { record.fields[k] = v }
        }
    }

    /// Sends queued writes strictly in order. A transient failure stops the run (later writes may
    /// depend on it) and schedules a retry with backoff; a rejection drops the write and reverts it.
    public func flushOutbox() async {
        if isFlushing { flushRequested = true; return } // picked up by the running flush's next pass
        isFlushing = true
        defer { isFlushing = false }
        retryTask?.cancel(); retryTask = nil
        repeat {
            flushRequested = false
            guard await flushPass() else { return }
        } while flushRequested
    }

    /// One ordered pass over the outbox. Returns false when blocked on a failed write.
    private func flushPass() async -> Bool {
        for item in await store.outbox() {
            if item.nextAttemptAt > now() { scheduleRetry(at: item.nextAttemptAt); return false }
            do {
                try await send(item.operation)
                await store.removeOutbox(id: item.id)
            } catch RemoteError.rejected {
                await store.removeOutbox(id: item.id)
                await revert(item.operation)
            } catch {
                let attempts = item.attempts + 1
                let at = now().addingTimeInterval(backoff.delay(afterFailures: attempts))
                await store.scheduleRetry(id: item.id, attempts: attempts, at: at)
                scheduleRetry(at: at)
                return false
            }
        }
        return true
    }

    private func send(_ op: OutboxOperation) async throws {
        switch op {
        case .upsert(let t, let id, let f): try await remote.upsert(t, id: id, fields: f)
        case .update(let t, let id, let f): try await remote.update(t, id: id, fields: f)
        }
    }

    private func scheduleRetry(at date: Date) {
        retryTask?.cancel()
        let delay = max(0, date.timeIntervalSince(now()))
        retryTask = Task { [weak self, sleep] in
            await sleep(delay)
            guard !Task.isCancelled else { return }
            await self?.flushOutbox()
        }
    }

    /// The server said no: show its version again (or remove a row it never accepted).
    private func revert(_ op: OutboxOperation) async {
        lastError = Self.saveFailedMessage
        // Later queued writes to a row the server never accepted can only fail too.
        if case .upsert = op {
            for later in await store.outbox() where later.operation.rowId == op.rowId && later.operation.table == op.table {
                await store.removeOutbox(id: later.id)
            }
        }
        await restore(op)
    }

    /// Puts the server's values back for the rejected fields only, so other pending edits on the row survive.
    private func restore(_ op: OutboxOperation) async {
        let server: RemoteRow?
        do { server = try await remote.fetch(op.table, id: op.rowId) } catch {
            failedReverts.append(op) // offline right now: retried on the next pull
            return
        }
        guard let server else {
            if case .upsert = op { await store.remove(op.table, id: op.rowId) }
            revision += 1
            return
        }
        let stillPending = await pendingFields()[Key(op.table, op.rowId)] ?? []
        guard var local = await store.record(op.table, id: op.rowId) else { return }
        for f in op.fields.keys where !stillPending.contains(f) {
            if f == "deleted_at" { local.deletedAt = server.deletedAt }
            else { local.fields[f] = server.fields[f] }
        }
        await store.save(local)
        revision += 1
    }

    public func clearError() { lastError = nil }

    // MARK: Atomic rpc actions

    /// Item merge, accept Weekly Picks, Add to groceries, Send: confirmed by the server, never
    /// optimistic. Queued edits go first so the server sees them; if they cannot be sent, neither can this.
    @discardableResult
    public func perform(_ rpc: String, params: Fields = [:]) async throws -> JSONValue {
        actionsInFlight += 1
        defer { actionsInFlight -= 1 }
        await flushOutbox()
        if !(await store.outbox()).isEmpty { throw RemoteError.transient }
        let result = try await remote.rpc(rpc, params: params)
        await pullAll()
        return result
    }
}
