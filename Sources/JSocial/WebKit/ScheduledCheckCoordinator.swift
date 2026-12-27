import Foundation

/// Wakes sleeping accounts on a per-account interval (skips already-warm).
/// Always warm uses a fixed backup when forced out of memory; others use `checkIntervalSeconds`.
/// A cooled Smart warm account is checked like a Scheduled one: load, probe, unload.
@MainActor
@Observable
final class ScheduledCheckCoordinator {
    private let accountStore: AccountStore
    private let webManager: AccountWebViewManager
    private var nextWakeAt: [UUID: Date] = [:]
    private var loopTask: Task<Void, Never>?
    private var isPaused = false
    private var isChecking = false

    /// Injectable clock for tests.
    var now: () -> Date = { Date() }
    /// Poll interval for the coordinator loop.
    var tickInterval: Duration = .seconds(15)

    private(set) var lastCheckedAccountID: UUID?
    private(set) var checkFireCount = 0

    init(accountStore: AccountStore, webManager: AccountWebViewManager) {
        self.accountStore = accountStore
        self.webManager = webManager
    }

    func start() {
        guard loopTask == nil else { return }
        syncSchedule()
        loopTask = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.tick()
                try? await Task.sleep(for: self.tickInterval)
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
    }

    func pause() {
        isPaused = true
    }

    func resume() {
        isPaused = false
        syncSchedule()
    }

    func syncSchedule() {
        let accounts = accountStore.accounts
        let ids = Set(accounts.map(\.id))
        for id in nextWakeAt.keys where !ids.contains(id) {
            nextWakeAt.removeValue(forKey: id)
        }
        let current = now()
        for account in accounts {
            // Never later than one interval from now, so a shortened Check every applies at once.
            let latest = current.addingTimeInterval(TimeInterval(wakeIntervalSeconds(for: account)))
            if let next = nextWakeAt[account.id], next <= latest { continue }
            nextWakeAt[account.id] = latest
        }
    }

    /// Force the next wake time for tests.
    func setNextWake(accountID: UUID, at date: Date) {
        nextWakeAt[accountID] = date
    }

    func nextWakeDate(for accountID: UUID) -> Date? {
        nextWakeAt[accountID]
    }

    func tick() async {
        guard !isPaused, !isChecking else { return }
        syncSchedule()
        let current = now()
        let dueIDs = nextWakeAt.filter { $0.value <= current }.map(\.key)
        guard !dueIDs.isEmpty else { return }

        let sleeping = dueIDs.compactMap { id -> Account? in
            guard let account = accountStore.account(id: id),
                  !webManager.isWarm(accountID: id)
            else { return nil }
            return account
        }

        // Already-warm accounts still need their wake clock advanced
        // or every 15s tick re-lists them as due.
        for id in dueIDs where sleeping.contains(where: { $0.id == id }) == false {
            bumpWake(id)
        }

        if sleeping.isEmpty {
            return
        }

        let account = WebViewWarmPool.warmFillOrder(sleeping).first!
        isChecking = true
        defer { isChecking = false }

        _ = await webManager.performBackgroundCheck(accountID: account.id, purpose: .scheduledWake)
        checkFireCount += 1
        lastCheckedAccountID = account.id
        bumpWake(account.id)
    }

    private func bumpWake(_ accountID: UUID) {
        let interval: Int
        if let account = accountStore.account(id: accountID) {
            interval = wakeIntervalSeconds(for: account)
        } else {
            interval = AccountKeepAliveLimits.defaultIntervalSeconds
        }
        nextWakeAt[accountID] = now().addingTimeInterval(TimeInterval(interval))
    }

    /// Always warm: fixed 5-minute backup when sleeping. Others: stored Check every.
    private func wakeIntervalSeconds(for account: Account) -> Int {
        if account.keepAlivePolicy == .alwaysWarm {
            return AccountKeepAliveLimits.alwaysWarmForcedSleepIntervalSeconds
        }
        return account.checkIntervalSeconds
    }
}
