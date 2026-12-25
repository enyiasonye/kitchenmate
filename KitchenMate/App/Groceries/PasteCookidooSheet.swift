import KitchenMateKit
import SwiftUI

/// Groceries → ⋯ → Paste Cookidoo list: paste the shared text, then review it.
struct PasteCookidooSheet: View {
    @State private var review: ReviewSheet?
    @State private var nothingFound = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            if let review {
                AddToGroceriesView(review: review, source: .cookidoo)
            } else {
                ContentUnavailableView {
                    Label("Paste Cookidoo list", systemImage: "doc.on.clipboard")
                } description: {
                    Text(nothingFound
                        ? "No items found. Share the shopping list in Cookidoo, copy it and paste again."
                        : "In Cookidoo, share the shopping list and copy it.")
                } actions: {
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in
                            let lines = CookidooList.parse(strings.joined(separator: "\n"))
                            if lines.isEmpty { nothingFound = true } else { review = ReviewSheet(lines: lines) }
                        }
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                }
            }
        }
    }
}
