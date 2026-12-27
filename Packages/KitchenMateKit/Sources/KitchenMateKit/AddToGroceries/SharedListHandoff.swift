import Foundation

/// The hand-off from the Share extension to the app: the latest shared list, kept until the owner
/// has reviewed it.
public struct SharedListHandoff: Sendable {
    /// The extension opens this to bring the app forward.
    public static let openURL = URL(string: "kitchenmate://shared-list")!

    private let file: URL

    public init(directory: URL) {
        file = directory.appending(path: "shared-list.txt")
    }

    /// `nil` when the app group isn't provisioned.
    public init?() {
        guard let directory = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SharedIdentifiers.appGroup) else { return nil }
        self.init(directory: directory)
    }

    public func save(_ text: String) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    public func pending() -> String? {
        try? String(contentsOf: file, encoding: .utf8)
    }

    /// Leaves a newer share in place.
    public func remove(_ text: String) {
        if pending() == text { try? FileManager.default.removeItem(at: file) }
    }
}
