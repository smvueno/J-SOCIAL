import Foundation
import WebKit

@MainActor
final class WebProfileStore {
    /// Retained: WebKit’s `_delegate` is weak.
    private let cryptoDelegate: WebsiteDataStoreCryptoDelegate
    /// One Swift wrapper per profile — recreating `WKWebsiteDataStore(forIdentifier:)` on every
    /// slot churn re-opens AlternativeServices SQLite handles in Networking (FD exhaustion).
    private var stores: [UUID: WKWebsiteDataStore] = [:]

    init(cryptoDelegate: WebsiteDataStoreCryptoDelegate = WebsiteDataStoreCryptoDelegate()) {
        self.cryptoDelegate = cryptoDelegate
    }

    func dataStore(for profileID: UUID) -> WKWebsiteDataStore {
        if let existing = stores[profileID] {
            return existing
        }
        let store = WKWebsiteDataStore(forIdentifier: profileID)
        store.attachWebCryptoDelegate(cryptoDelegate)
        stores[profileID] = store
        return store
    }
}
