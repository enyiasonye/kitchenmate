import KitchenMateKit
import SwiftUI

/// Blocks on the first full download; afterwards every screen reads the local mirror.
struct SyncGate<Content: View>: View {
    let sync: SyncEngine?
    @ViewBuilder var content: () -> Content

    var body: some View {
        if let sync {
            switch sync.state {
            case .ready:
                content()
                    .environment(sync)
                    .alert("Couldn't save that change.", isPresented: Binding(
                        get: { sync.lastError != nil }, set: { if !$0 { sync.clearError() } })) {
                        Button("OK", role: .cancel) {}
                    } message: { Text("Your last edit was undone.") }
            case .needsFirstDownload, .downloading:
                VStack(spacing: 16) {
                    if case .downloading(let done, let total) = sync.state {
                        ProgressView(value: Double(done), total: Double(total))
                            .frame(maxWidth: 240)
                    } else {
                        ProgressView()
                    }
                    Text("Downloading your kitchen…").foregroundStyle(.secondary)
                }
            case .downloadFailed:
                ContentUnavailableView {
                    Label("Couldn't download your data", systemImage: "wifi.slash")
                } description: {
                    Text("Check your connection and try again.")
                } actions: {
                    Button("Try again") { Task { await sync.retryFirstDownload() } }
                }
            }
        } else {
            ContentUnavailableView("Local storage unavailable", systemImage: "externaldrive.badge.xmark")
        }
    }
}
