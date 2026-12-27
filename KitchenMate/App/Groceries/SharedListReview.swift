import KitchenMateKit
import SwiftUI

extension View {
    /// Opens the Add to groceries review for a list the Share extension handed over.
    func reviewsSharedLists() -> some View { modifier(SharedListReview()) }
}

private struct SharedListReview: ViewModifier {
    private struct Shared: Identifiable {
        let text: String
        var id: String { text }
    }

    @State private var shared: Shared?
    /// `shared` is already nil by `onDismiss`, so this remembers what was reviewed.
    @State private var reviewing: String?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear(perform: check)
            .onChange(of: scenePhase) { _, phase in if phase == .active { check() } }
            .onOpenURL { url in if url == SharedListHandoff.openURL { check() } }
            .sheet(item: $shared, onDismiss: reviewed) { list in
                NavigationStack {
                    AddToGroceriesView(review: ReviewSheet(lines: CookidooList.parse(list.text)), source: .cookidoo)
                }
            }
    }

    private func check() {
        guard shared == nil, let text = SharedListHandoff()?.pending() else { return }
        reviewing = text
        shared = Shared(text: text)
    }

    /// Added or cancelled. A list shared meanwhile comes next.
    private func reviewed() {
        if let reviewing { SharedListHandoff()?.remove(reviewing) }
        reviewing = nil
        check()
    }
}
