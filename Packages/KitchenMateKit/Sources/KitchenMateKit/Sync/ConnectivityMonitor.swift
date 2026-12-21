import Foundation
import Network

/// Calls `onReconnect` whenever the network comes back, so queued edits do not wait out a backoff timer.
public final class ConnectivityMonitor: @unchecked Sendable {
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "kitchenmate.connectivity")

    public init() {}

    public func start(onReconnect: @escaping @Sendable () -> Void) {
        stop()
        let monitor = NWPathMonitor()
        self.monitor = monitor
        let wasSatisfied = Mutex(true)
        monitor.pathUpdateHandler = { path in
            let ok = path.status == .satisfied
            if ok && !wasSatisfied.swap(ok) { onReconnect() } else { _ = wasSatisfied.swap(ok) }
        }
        monitor.start(queue: queue)
    }

    public func stop() { monitor?.cancel(); monitor = nil }
}

private final class Mutex<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ v: T) { value = v }
    func swap(_ new: T) -> T { lock.lock(); defer { lock.unlock() }; let old = value; value = new; return old }
}
