import Foundation

/// What a process that must not refresh (share extension, App Intent) finds in the shared session.
public enum SharedSession: Equatable, Sendable {
    case valid(accessToken: String)
    /// Token expired: save the capture to the outbox and ask the owner to open the app.
    case expired
    case none
}

public enum SharedSessionReader {
    public static func resolve(accessToken: String?, expiresAt: Date?, now: Date = .now, leeway: TimeInterval = 30) -> SharedSession {
        guard let accessToken, let expiresAt else { return .none }
        return expiresAt.timeIntervalSince(now) > leeway ? .valid(accessToken: accessToken) : .expired
    }
}
