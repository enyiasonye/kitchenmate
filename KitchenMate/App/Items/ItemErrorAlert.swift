import KitchenMateKit
import SwiftUI

extension View {
    /// Says why an Item or Alias change did not happen.
    func itemErrorAlert(_ message: Binding<String?>) -> some View {
        alert("Couldn't save that change.", isPresented: Binding(
            get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message.wrappedValue ?? "") }
    }
}

/// Runs a change and turns a failure into the alert's message.
@MainActor
func attempt(_ message: Binding<String?>, _ change: () async throws -> Void) async -> Bool {
    do { try await change(); return true } catch let error as ItemError {
        message.wrappedValue = error.errorDescription
    } catch RemoteError.transient {
        message.wrappedValue = "Check your connection and try again."
    } catch {
        message.wrappedValue = "Pull to refresh and try again."
    }
    return false
}
