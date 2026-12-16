import KitchenMateKit
import UIKit

/// Shell; capture handling arrives in the share-extension ticket. Reads the shared session but never refreshes.
final class ShareViewController: UIViewController {
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        Task {
            // `.expired`/`.none`: the capture will go to the outbox and ask the owner to open the app.
            _ = await sharedSession()
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func sharedSession() async -> SharedSession {
        guard let config = SupabaseConfig() else { return .none }
        let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String ?? ""
        return await config.readSharedSession(appIdentifierPrefix: prefix)
    }
}
