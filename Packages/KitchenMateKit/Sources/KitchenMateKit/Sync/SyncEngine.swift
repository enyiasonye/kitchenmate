import Foundation
import Observation
import OSLog

private let syncLog = Logger(subsystem: "com.roehaus.kitchenmate", category: "sync")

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
    public static let pageSize = 500
    public static let saveFailedMessage = "Couldn't save that change."

    public private(set) var state: SyncState = .needsFirstDownload
    public private(set) var lastError: String?
    public private(set) var isRefreshing = false
    /// True when the last pull could not reach the server for at least one table (offline, server trouble).
    public private(set) var lastPullFailed = false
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
    private var flushWaiters: [CheckedContinuation<Void, Never>] = []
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

    /// Launch (and retry after `.downloadFailed`): on the first download make sure the Household exists
    /// (idempotent) and block on the full download, then refresh.
    public func start() async {
        if await isInitialDownloadComplete() {
            state = .ready
        } else {
            _ = try? await remote.rpc("bootstrap_household", params: [:])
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

    public func pullAll() async {
        if isPulling { pullRequested = true; return }
        isPulling = true
        defer { isPulling = false }
        let reverts = failedReverts
        failedReverts = []
        for op in reverts { await restore(op) }
        repeat {
            pullRequested = false
            var failed = false
            for table in SyncTable.allCases {
                do { try await pull(table) } catch {
                    failed = true
                    syncLog.info("pull of \(table.rawValue, privacy: .public) failed: \(String(describing: error), privacy: .public)")
                }
            }
            lastPullFailed = failed
        } while pullRequested
    }

    private func pull(_ table: SyncTable) async throws {
        var cursor = await store.cursor(table)
        let pending = await pendingFields()
        var limit = Self.pageSize
        while true {
            let page = try await remote.pull(table, since: cursor, limit: limit)
            let next = await apply(page, to: table, after: cursor, pending: pending)
            let advanced = next != (cursor ?? .epoch)
            cursor = next
            if page.count < limit { break }
            // `since` is inclusive: a full page sharing one timestamp cannot move the cursor, so widen it.
            limit = advanced ? Self.pageSize : limit * 2
        }
    }

    /// Merges one page and stores the new cursor (the latest `updated_at` seen).
    private func apply(_ page: [RemoteRow], to table: SyncTable, after cursor: PGTimestamp?,
                       pending: [RowID: Set<String>]) async -> PGTimestamp {
        var latest = cursor ?? .epoch
        for incoming in page {
            await merge(incoming, into: table, pending: pending[RowID(table, incoming.id)] ?? [])
            latest = max(latest, incoming.updatedAt)
        }
        await store.setCursor(table, latest)
        revision += 1
        return latest
    }

    /// Server wins, except for fields with an unsent local edit, which keep the optimistic value.
    private func merge(_ incoming: RemoteRow, into table: SyncTable, pending: Set<String>) async {
        var record = MirrorRecord(table, from: incoming)
        if !pending.isEmpty, let local = await store.record(record.row) { record.copy(pending, from: local) }
        await store.save(record)
    }

    private func pendingFields() async -> [RowID: Set<String>] {
        var out: [RowID: Set<String>] = [:]
        for item in await store.outbox() { out[item.operation.row, default: []].formUnion(item.operation.fields.keys) }
        return out
    }

    // MARK: Optimistic edits and the outbox

    /// Field edit: shown immediately, queued, sent in order. `deleted_at` makes it a soft delete.
    public func edit(_ table: SyncTable, id: UUID, fields: Fields) async {
        guard var record = await store.record(table, id: id) else { return }
        record.apply(fields)
        await store.save(record)
        revision += 1
        await store.enqueue(id: UUID(), .update(table: table, id: id, fields: fields), now: now())
        await flushOutbox()
    }

    /// New row, visible at once. `fields` must be the full row (household_id etc.).
    public func insert(_ table: SyncTable, id: UUID = UUID(), fields: Fields) async {
        let local = MirrorRecord(table: table, id: id, fields: fields, updatedAt: .epoch)
        await store.save(local)
        revision += 1
        await store.enqueue(id: UUID(), .upsert(table: table, id: id, fields: fields), now: now())
        await flushOutbox()
    }

    public func softDelete(_ table: SyncTable, id: UUID) async {
        await edit(table, id: id, fields: [Column.deletedAt: .string(PGTimestamp(date: now()).text)])
    }

    /// Sends queued writes strictly in order. A transient failure stops the run (later writes may
    /// depend on it) and schedules a retry with backoff; a rejection drops the write and reverts it.
    public func flushOutbox() async {
        if isFlushing {
            // Picked up by the running flush's next pass; wait for it, so `perform` sees the result.
            flushRequested = true
            await withCheckedContinuation { flushWaiters.append($0) }
            return
        }
        isFlushing = true
        defer {
            isFlushing = false
            flushWaiters.forEach { $0.resume() }
            flushWaiters = []
        }
        retryTask?.cancel(); retryTask = nil
        repeat {
            flushRequested = false
            guard await flushPass() else { return }
        } while flushRequested
    }

    /// One ordered pass over the outbox. Returns false when blocked on a failed write.
    private func flushPass() async -> Bool {
        for item in await store.outbox() {
            if item.nextAttemptAt > now() { armRetryTimer(at: item.nextAttemptAt); return false }
            do {
                try await item.operation.send(to: remote)
                await store.removeOutbox(id: item.id)
            } catch RemoteError.rejected {
                await store.removeOutbox(id: item.id)
                await revert(item.operation)
            } catch {
                let attempts = item.attempts + 1
                let at = now().addingTimeInterval(backoff.delay(afterFailures: attempts))
                await store.recordFailure(id: item.id, attempts: attempts, nextAttemptAt: at)
                armRetryTimer(at: at)
                return false
            }
        }
        return true
    }

    private func armRetryTimer(at date: Date) {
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
        if op.kind == .upsert {
            for later in await store.outbox() where later.operation.row == op.row {
                await store.removeOutbox(id: later.id)
            }
        }
        await restore(op)
    }

    /// Puts the server's values back for the rejected fields only, so other pending edits on the row survive.
    private func restore(_ op: OutboxOperation) async {
        let server: RemoteRow?
        do { server = try await remote.fetch(op.row) } catch {
            failedReverts.append(op) // offline right now: retried on the next pull
            return
        }
        defer { revision += 1 }
        guard let server else {
            if op.kind == .upsert { await store.remove(op.row) }
            return
        }
        let stillPending = await pendingFields()[op.row] ?? []
        guard var local = await store.record(op.row) else { return }
        local.copy(op.fields.keys.filter { !stillPending.contains($0) }, from: MirrorRecord(op.table, from: server))
        await store.save(local)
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
