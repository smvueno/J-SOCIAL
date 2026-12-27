import Foundation

/// Light unread probes for already-warm WebViews (backup if page observers miss) + idle cool.
@MainActor
final class WarmUnreadTicker {
    private let accountStore: AccountStore
    private let webManager: AccountWebViewManager
    private var task: Task<Void, Never>?
    private var isPaused = false

    /// Backup JS probe interval for warm tabs (live observers should beat this).
    var interval: Duration = .seconds(45)

    init(accountStore: AccountStore, webManager: AccountWebViewManager) {
        self.accountStore = accountStore
        self.webManager = webManager
    }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.tick()
                try? await Task.sleep(for: self.interval)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    func pause() { isPaused = true }
    func resume() { isPaused = false }

    private func tick() async {
        guard !isPaused else { return }
        webManager.evictIdleSmartAccounts()
        for account in accountStore.accounts {
            guard webManager.isWarm(accountID: account.id) else { continue }
            switch account.keepAlivePolicy {
            case .alwaysWarm, .smartWarm:
                _ = await webManager.probeLoadedAccount(account.id, followsFreshLoad: false)
                // Re-freeze after probe — evaluateJS / SPA timers can restart animations.
                if webManager.activeAccountID != account.id {
                    webManager.freezeIfBackground(accountID: account.id)
                }
            case .scheduledCheck:
                if webManager.activeAccountID == account.id {
                    _ = await webManager.probeLoadedAccount(account.id, followsFreshLoad: false)
                }
            }
        }
    }
}
