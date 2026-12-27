import KitchenMateKit
import UIKit
import UniformTypeIdentifiers

/// Classifies and hands off: a Cookidoo shopping list goes to the app through the app group.
/// Loads only the shared text, and uploads nothing.
final class ShareViewController: UIViewController {
    private var handled = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !handled else { return }
        handled = true
        Task { await handOff() }
    }

    private func handOff() async {
        guard let text = await sharedText(), CookidooList.recognises(text) else {
            return finish(saying: "KitchenMate can only take a Cookidoo shopping list.")
        }
        do {
            guard let handoff = SharedListHandoff() else { throw CocoaError(.fileNoSuchFile) }
            try handoff.save(text)
        } catch {
            return finish(saying: "Couldn't save the list. Copy it and paste it in Groceries instead.")
        }
        if await openApp() {
            extensionContext?.completeRequest(returningItems: nil)
        } else {
            finish(saying: "List saved. Open KitchenMate to review it.")
        }
    }

    /// Cookidoo's text arrives as the item's content: loading its plain-text attachment gives nothing
    /// (device, 2026-12-26). Other apps may only attach it.
    private func sharedText() async -> String? {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        if let content = items.lazy.compactMap({ $0.attributedContentText?.string }).first(where: { !$0.isEmpty }) {
            return content
        }
        let type = UTType.plainText.identifier
        let providers = items.flatMap { $0.attachments ?? [] }
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) else { return nil }
        return await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: String.self) { text, _ in continuation.resume(returning: text) }
        }
    }

    /// iOS has no supported way for a share extension to open its app, so this asks the
    /// `UIApplication` found up the responder chain. If that stops working the list still waits.
    private func openApp() async -> Bool {
        var responder: UIResponder? = self
        while let next = responder {
            if let application = next as? UIApplication {
                return await application.open(SharedListHandoff.openURL)
            }
            responder = next.next
        }
        return false
    }

    private func finish(saying message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })
        present(alert, animated: true)
    }
}
