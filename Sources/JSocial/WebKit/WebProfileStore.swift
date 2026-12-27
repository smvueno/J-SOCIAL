import Foundation
import WebKit

@MainActor
final class WebProfileStore {
    /// Retained: WebKit’s `_delegate` is weak.
    private let cryptoDelegate: WebsiteDataStoreCryptoDelegate
    /// One Swift wrapper per profile — recreating `WKWebsiteDataStore(forIdentifier:)` on every
    /// slot churn re-opens AlternativeServices SQLite handles in Networking (FD exhaustion).
    private var stores: [UUID: WKWebsiteDataStore] = [:]
    private let removeData: @MainActor (UUID) async throws -> Void
    private let sleep: @MainActor (Duration) async -> Void

    /// Waits before each new delete attempt. WebKit refuses while anything still holds the
    /// data store (the on-screen host, a pending script completion), which can take a while.
    static let deleteRetryDelays: [Duration] = [.seconds(1), .seconds(5), .seconds(20)]

    init(
        cryptoDelegate: WebsiteDataStoreCryptoDelegate = WebsiteDataStoreCryptoDelegate(),
        removeData: @escaping @MainActor (UUID) async throws -> Void = { profileID in
            try await WKWebsiteDataStore.remove(forIdentifier: profileID)
        },
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.cryptoDelegate = cryptoDelegate
        self.removeData = removeData
        self.sleep = sleep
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

    /// Deletes everything the profile saved, logins included, retrying while WebKit refuses.
    /// Stops without deleting as soon as `isStillUsed` says an account uses the profile.
    /// Only a refusal after the last retry is logged; the data then stays on disk.
    func deleteProfile(_ profileID: UUID, isStillUsed: () -> Bool) async {
        var delays = Self.deleteRetryDelays[...]
        while !isStillUsed() {
            stores[profileID] = nil
            do {
                try await removeData(profileID)
                return
            } catch {
                guard let delay = delays.popFirst() else {
                    let nsError = error as NSError
                    AccountWebViewManager.appendSharedDebugLog(
                        "profile-delete failed domain=\(nsError.domain) code=\(nsError.code)"
                    )
                    return
                }
                await sleep(delay)
            }
        }
    }
}
