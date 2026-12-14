import Foundation

/// On launch, warms accounts a few at a time (default 2) to refresh sessions / unread
/// without selecting them or loading everything at once.
///
/// Pins (`alwaysWarm`) get live WebView slots first so the dock turns blue immediately.
/// The check queue then skips pins and probes Smart/Scheduled (and other non-pins).
@MainActor
final class StartupWarmCoordinator {
    private let accountStore: AccountStore
    private let webManager: AccountWebViewManager
    private var task: Task<Void, Never>?
    private var isPaused = false

    private(set) var completedCount = 0
    private(set) var isRunning = false
    /// How many always-warm slots were created in the pin-hydrate phase.
    private(set) var pinHydratedCount = 0

    /// Injectable for tests.
    var preferences: () -> AppPreferences = { PreferencesStore.shared.current }
    var selectedAccountID: () -> UUID? = { nil }

    init(accountStore: AccountStore, webManager: AccountWebViewManager) {
        self.accountStore = accountStore
        self.webManager = webManager
    }

    func start() {
        let prefs = preferences()
        guard prefs.startupWarmEnabled, task == nil else { return }
        task = Task { [weak self] in
            await self?.run()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    func pause() {
        isPaused = true
    }

    func resume() {
        isPaused = false
    }

    func run() async {
        let prefs = preferences()
        guard prefs.startupWarmEnabled else { return }
        isRunning = true
        completedCount = 0
        pinHydratedCount = 0
        defer {
            isRunning = false
            task = nil
        }

        await hydrateAlwaysWarmPins()

        let concurrency = prefs.startupWarmConcurrency
        // Pins already have slots from hydrate — skip them so Smart/Scheduled start immediately.
        // Pin unread catches up via page observers + WarmUnreadTicker.
        let ordered = Self.probeOrder(
            accounts: accountStore.orderedAccounts(),
            selectedAccountID: selectedAccountID()
        ).filter { $0.keepAlivePolicy != .alwaysWarm }
        let queue = ordered.map(\.id)
        guard !queue.isEmpty else { return }

        var index = 0
        while index < queue.count {
            guard !Task.isCancelled else { break }
            await awaitUnpaused()
            guard !Task.isCancelled else { break }

            let end = min(index + concurrency, queue.count)
            await runBatch(Array(queue[index ..< end]))
            index = end
        }
    }

    /// Create pin WebViews immediately (no unread wait) so the dock turns blue ASAP.
    private func hydrateAlwaysWarmPins() async {
        let pins = WebViewWarmPool.warmFillOrder(
            accountStore.orderedAccounts().filter { $0.keepAlivePolicy == .alwaysWarm }
        )
        for account in pins {
            guard !Task.isCancelled else { return }
            await awaitUnpaused()
            guard !Task.isCancelled else { return }
            if webManager.ensureWarm(accountID: account.id) {
                pinHydratedCount += 1
            }
        }
    }

    /// Pins first, then selected (if not already a pin), then remaining warm-fill order.
    static func probeOrder(accounts: [Account], selectedAccountID: UUID?) -> [Account] {
        var ordered = WebViewWarmPool.warmFillOrder(accounts)
        guard let selected = selectedAccountID,
              let idx = ordered.firstIndex(where: { $0.id == selected })
        else { return ordered }
        let account = ordered.remove(at: idx)
        if account.keepAlivePolicy == .alwaysWarm {
            ordered.insert(account, at: 0)
        } else {
            let pinCount = ordered.filter { $0.keepAlivePolicy == .alwaysWarm }.count
            ordered.insert(account, at: pinCount)
        }
        return ordered
    }

    /// Parallel batch via `async let` (keeps Swift 6 happy vs TaskGroup + MainActor self).
    private func runBatch(_ ids: [UUID]) async {
        switch ids.count {
        case 0:
            return
        case 1:
            await checkOne(ids[0])
        case 2:
            async let a: Void = checkOne(ids[0])
            async let b: Void = checkOne(ids[1])
            _ = await (a, b)
        case 3:
            async let a: Void = checkOne(ids[0])
            async let b: Void = checkOne(ids[1])
            async let c: Void = checkOne(ids[2])
            _ = await (a, b, c)
        default:
            async let a: Void = checkOne(ids[0])
            async let b: Void = checkOne(ids[1])
            async let c: Void = checkOne(ids[2])
            async let d: Void = checkOne(ids[3])
            _ = await (a, b, c, d)
            if ids.count > 4 {
                await runBatch(Array(ids.dropFirst(4)))
            }
        }
    }

    private func awaitUnpaused() async {
        while isPaused, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func checkOne(_ accountID: UUID) async {
        guard !Task.isCancelled else { return }
        await awaitUnpaused()
        guard !Task.isCancelled else { return }
        _ = await webManager.performBackgroundCheck(accountID: accountID)
        completedCount += 1
    }
}
