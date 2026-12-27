import Foundation
import Testing
@testable import JSocial

@Suite("AccountWebViewManagerPool")
@MainActor
struct AccountWebViewManagerPoolTests {
    @Test
    func threeAccountsAllStayWarmWithNoEviction() async throws {
        // Fill exactly to the current warm cap so capacity eviction never runs.
        let count = AccountWebViewManager.maxWarmSlots
        let store = try makeDataURLStore(accountCount: count)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }

        #expect(manager.warmSlotCount == count)
        #expect(manager.coldLoadCount == count)
        for id in ids {
            #expect(manager.lifecycleState(for: id) == .warm || manager.lifecycleState(for: id) == .active)
            #expect(manager.lifecycleState(for: id) != .cold)
        }

        let first = ids[0]
        manager.select(accountID: first)
        #expect(manager.coldLoadCount == count)
        #expect(manager.lifecycleState(for: first) == .active)
        for id in ids.dropFirst() {
            #expect(manager.lifecycleState(for: id) == .warm)
        }
    }

    @Test
    func warmReselectSkipsColdLoad() async throws {
        let store = try makeDataURLStore(accountCount: 3)
        let manager = AccountWebViewManager(accountStore: store)
        let accounts = store.orderedAccounts()
        let a = accounts[0].id
        let b = accounts[1].id

        manager.select(accountID: a)
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 1)

        manager.select(accountID: b)
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 2)
        #expect(manager.lifecycleState(for: a) == .warm)

        manager.select(accountID: a)
        #expect(manager.coldLoadCount == 2)
        #expect(manager.loadState == .loaded)
        #expect(manager.lifecycleState(for: a) == .active)
        #expect(manager.lifecycleState(for: b) == .warm)
    }

    @Test
    func poolNeverExceedsMaxWarmSlots() async throws {
        let store = try makeDataURLStore(accountCount: 6)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
            #expect(manager.warmSlotCount <= AccountWebViewManager.maxWarmSlots)
        }

        #expect(manager.warmSlotCount == AccountWebViewManager.maxWarmSlots)
        #expect(manager.coldLoadCount == ids.count)
    }

    @Test
    func selectingBackgroundTabStillLoadingLetsItFinish() async throws {
        let store = try makeDataURLStore(accountCount: 2)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        manager.select(accountID: ids[0])
        try await waitForActiveLoad(manager)
        #expect(manager.ensureWarm(accountID: ids[1]))
        manager.select(accountID: ids[1])

        try await waitForActiveLoad(manager)
        #expect(manager.isContentRevealReady)
        #expect(manager.coldLoadCount == 2)
    }

    @Test
    func evictionDropsOldestWarmSlot() async throws {
        let store = try makeDataURLStore(accountCount: 5)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }

        let first = ids[0]
        #expect(manager.lifecycleState(for: first) == .cold)

        manager.select(accountID: first)
        #expect(manager.coldLoadCount == ids.count + 1)
        #expect(manager.lifecycleState(for: first) == .active)
    }

    @Test
    func warmReselectIsFasterThanColdStart() async throws {
        let store = try makeDataURLStore(accountCount: 6)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }

        let warmTarget = ids[3]
        let coldTarget = ids[0]

        let warmStart = ContinuousClock.now
        manager.select(accountID: warmTarget)
        let warmElapsed = ContinuousClock.now - warmStart

        manager.select(accountID: ids[5])
        try await waitForActiveLoad(manager)

        let coldStart = ContinuousClock.now
        manager.select(accountID: coldTarget)
        try await waitForActiveLoad(manager)
        let coldElapsed = ContinuousClock.now - coldStart

        #expect(warmElapsed < coldElapsed)
        #expect(milliseconds(warmElapsed) < 50)
    }

    @Test
    func coldOnLeaveDestroysSlot() async throws {
        let store = try makeDataURLStore(accountCount: 2, policies: [.scheduledCheck, .smartWarm])
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        manager.select(accountID: ids[0])
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 1)

        manager.select(accountID: ids[1])
        try await waitForActiveLoad(manager)
        #expect(manager.lifecycleState(for: ids[0]) == .cold)
        #expect(manager.coldLoadCount == 2)

        manager.select(accountID: ids[0])
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 3)
    }

    @Test
    func alwaysWarmSurvivesSmartLRUPressure() async throws {
        // One pin + exactly `maxWarmSlots` smart tabs: pin is free; all smart fit under the cap.
        let smartCount = AccountWebViewManager.maxWarmSlots
        let policies: [AccountKeepAlivePolicy] =
            [.alwaysWarm] + Array(repeating: .smartWarm, count: smartCount)
        let store = try makeDataURLStore(accountCount: policies.count, policies: policies)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }

        // Pin is free extra: 1 pin + N smart (= capacity) → warmSlotCount may exceed max.
        #expect(manager.warmSlotCount == AccountWebViewManager.maxWarmSlots + 1)
        #expect(manager.lifecycleState(for: ids[0]) != .cold)
        #expect(manager.isWarm(accountID: ids[0]))
        for smartID in ids.dropFirst() {
            #expect(manager.isWarm(accountID: smartID))
        }
    }

    @Test
    func multiplePinsCanExceedMaxWarmSlotsAndAllStayWarm() async throws {
        let pinCount = AccountWebViewManager.maxWarmSlots + 2
        let policies = Array(repeating: AccountKeepAlivePolicy.alwaysWarm, count: pinCount)
        let store = try makeDataURLStore(accountCount: pinCount, policies: policies)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)

        for id in ids {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }

        #expect(manager.warmSlotCount == pinCount)
        #expect(manager.warmSlotCount > AccountWebViewManager.maxWarmSlots)
        for id in ids {
            #expect(manager.isWarm(accountID: id))
            #expect(manager.lifecycleState(for: id) != .cold)
        }
    }

    @Test
    func scheduledCheckLoadsThenUnloads() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.scheduledCheck])
        let manager = AccountWebViewManager(accountStore: store)
        let id = store.orderedAccounts()[0].id

        let before = manager.coldLoadCount
        _ = await manager.performBackgroundCheck(accountID: id, purpose: .scheduledWake)
        #expect(manager.coldLoadCount == before + 1)
        #expect(manager.scheduledCheckCount == 1)
        #expect(manager.lifecycleState(for: id) == .cold)
        #expect(manager.warmSlotCount == 0)
    }

    @Test
    func checkKeepsSlotTheUserOpenedAndLeftDuringIt() async throws {
        let store = try makeDataURLStore(accountCount: 2)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)
        manager.select(accountID: ids[0])
        try await waitForActiveLoad(manager)

        async let check = manager.performBackgroundCheck(accountID: ids[1], purpose: .scheduledWake)
        while !manager.isWarm(accountID: ids[1]) {
            await Task.yield()
        }
        manager.select(accountID: ids[1])
        manager.select(accountID: ids[0])
        _ = await check

        #expect(manager.lifecycleState(for: ids[1]) == .warm)
    }

    @Test
    func editingAccountsUpdatesTheirPages() async throws {
        let store = try makeDataURLStore(accountCount: 2)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)
        manager.select(accountID: ids[1])
        try await waitForActiveLoad(manager)
        manager.select(accountID: ids[0])
        try await waitForActiveLoad(manager)

        var active = try #require(store.account(id: ids[0]))
        active.lastURL = URL(string: "https://example.com/old-chat")
        try store.update(active)
        let oldActive = active
        let oldView = manager.webView
        let generation = manager.webViewGeneration
        let html = "<html><body>moved</body></html>"
        active.defaultURL = URL(
            string: "data:text/html,\(html.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!)"
        )!
        try store.update(active)
        manager.applyAccountEdit(from: oldActive, to: active)
        try await waitForActiveLoad(manager)

        #expect(manager.activeAccountID == ids[0])
        #expect(manager.webView !== oldView)
        #expect(manager.webViewGeneration == generation + 1)
        #expect(store.account(id: ids[0])?.lastURL == nil)
        #expect(manager.webView?.url?.absoluteString == active.defaultURL.absoluteString)

        var background = try #require(store.account(id: ids[1]))
        let oldBackground = background
        background.keepAlivePolicy = .scheduledCheck
        try store.update(background)
        manager.applyAccountEdit(from: oldBackground, to: background)
        #expect(manager.lifecycleState(for: ids[1]) == .cold)
        #expect(manager.activeAccountID == ids[0])
    }

    @Test
    func parallelBackgroundChecksSameColdIDCreateAtMostOneSlot() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.smartWarm])
        let manager = AccountWebViewManager(accountStore: store)
        let id = store.orderedAccounts()[0].id

        async let first = manager.performBackgroundCheck(accountID: id, purpose: .startupWarm)
        async let second = manager.performBackgroundCheck(accountID: id, purpose: .startupWarm)
        _ = await (first, second)

        #expect(manager.coldLoadCount == 1)
        #expect(manager.warmSlotCount == 1)
        #expect(manager.isWarm(accountID: id))
        #expect(manager.scheduledCheckCount == 1)
    }

    @Test
    func backgroundSlotCreateDoesNotBumpActiveWebViewGeneration() async throws {
        let store = try makeDataURLStore(
            accountCount: 2,
            policies: [.alwaysWarm, .smartWarm]
        )
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)
        let active = ids[0]
        let background = ids[1]

        manager.select(accountID: active)
        try await waitForActiveLoad(manager)
        let generationAfterSelect = manager.webViewGeneration
        #expect(generationAfterSelect >= 1)

        #expect(manager.ensureWarm(accountID: background))
        #expect(manager.webViewGeneration == generationAfterSelect)
        #expect(manager.isWarm(accountID: background))
        #expect(manager.activeAccountID == active)

        manager.recoverDeadSlot(accountID: active, reason: "test")
        #expect(manager.webViewGeneration == generationAfterSelect + 1)
    }

    @Test
    func scheduledCoordinatorUsesFiveMinuteBackupForSleepingAlwaysWarm() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.alwaysWarm])
        var accounts = store.orderedAccounts()
        accounts[0].checkIntervalSeconds = 3_600
        try store.replaceAll(accounts)

        let manager = AccountWebViewManager(accountStore: store)
        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        let fakeNow = Date(timeIntervalSince1970: 8_000)
        coordinator.now = { fakeNow }
        coordinator.syncSchedule()

        let id = store.orderedAccounts()[0].id
        #expect(manager.lifecycleState(for: id) == .cold)
        coordinator.setNextWake(accountID: id, at: fakeNow.addingTimeInterval(-1))
        await coordinator.tick()

        #expect(coordinator.checkFireCount == 1)
        #expect(AccountKeepAliveLimits.alwaysWarmForcedSleepIntervalSeconds == 300)
        let next = try #require(coordinator.nextWakeDate(for: id))
        #expect(next.timeIntervalSince(fakeNow) == TimeInterval(
            AccountKeepAliveLimits.alwaysWarmForcedSleepIntervalSeconds
        ))
    }

    @Test
    func scheduledCoordinatorFiresWhenDue() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.scheduledCheck])
        let manager = AccountWebViewManager(accountStore: store)
        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        var fakeNow = Date(timeIntervalSince1970: 5_000)
        coordinator.now = { fakeNow }
        coordinator.tickInterval = .milliseconds(50)
        coordinator.syncSchedule()

        let id = store.orderedAccounts()[0].id
        coordinator.setNextWake(accountID: id, at: fakeNow.addingTimeInterval(-1))
        await coordinator.tick()

        #expect(coordinator.checkFireCount == 1)
        #expect(coordinator.lastCheckedAccountID == id)
        #expect(manager.scheduledCheckCount == 1)
        #expect(manager.lifecycleState(for: id) == .cold)

        fakeNow = fakeNow.addingTimeInterval(1)
        await coordinator.tick()
        #expect(coordinator.checkFireCount == 1)
    }

    @Test
    func idleCoolStartsWhenAccountIsLeftNotWhenOpened() async throws {
        let cool = AccountKeepAliveLimits.minIdleCoolSeconds
        let store = try makeDataURLStore(
            accountCount: 3,
            policies: [.alwaysWarm, .smartWarm, .smartWarm],
            idleCoolSeconds: cool
        )
        var accounts = store.orderedAccounts()
        for index in accounts.indices {
            accounts[index].lastSelectedAt = Date().addingTimeInterval(-10_000)
        }
        try store.replaceAll(accounts)

        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)
        for id in ids.prefix(2) {
            manager.select(accountID: id)
            try await waitForActiveLoad(manager)
        }
        let leftAt = Date()
        manager.select(accountID: ids[2])
        try await waitForActiveLoad(manager)
        #expect(manager.warmSlotCount == 3)

        _ = await manager.performBackgroundCheck(accountID: ids[1], purpose: .scheduledWake)
        manager.evictIdleSmartAccounts(now: leftAt.addingTimeInterval(TimeInterval(cool) - 5))
        #expect(manager.lifecycleState(for: ids[1]) == .warm)

        manager.evictIdleSmartAccounts(now: leftAt.addingTimeInterval(TimeInterval(cool) + 60))
        #expect(manager.lifecycleState(for: ids[0]) == .warm)
        #expect(manager.lifecycleState(for: ids[1]) == .cold)
        #expect(manager.lifecycleState(for: ids[2]) == .active)
        #expect(manager.warmSlotCount == 2)
    }

    @Test
    func scheduledCoordinatorSkipsWarmAndBumpsWake() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.scheduledCheck])
        let manager = AccountWebViewManager(accountStore: store)
        let id = store.orderedAccounts()[0].id

        manager.select(accountID: id)
        try await waitForActiveLoad(manager)
        #expect(manager.isWarm(accountID: id))

        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        let fakeNow = Date(timeIntervalSince1970: 6_000)
        coordinator.now = { fakeNow }
        coordinator.syncSchedule()
        coordinator.setNextWake(accountID: id, at: fakeNow.addingTimeInterval(-1))

        await coordinator.tick()

        #expect(coordinator.checkFireCount == 0)
        #expect(coordinator.lastCheckedAccountID == nil)
        #expect(manager.scheduledCheckCount == 0)
        let next = try #require(coordinator.nextWakeDate(for: id))
        #expect(next > fakeNow)
        #expect(manager.isWarm(accountID: id))
    }

    @Test
    func scheduledCoordinatorChecksCooledSmartWarmThenUnloads() async throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.smartWarm])
        let manager = AccountWebViewManager(accountStore: store)
        let id = store.orderedAccounts()[0].id
        #expect(manager.lifecycleState(for: id) == .cold)

        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        let fakeNow = Date(timeIntervalSince1970: 9_000)
        coordinator.now = { fakeNow }
        coordinator.syncSchedule()
        coordinator.setNextWake(accountID: id, at: fakeNow.addingTimeInterval(-1))

        await coordinator.tick()

        #expect(coordinator.checkFireCount == 1)
        #expect(coordinator.lastCheckedAccountID == id)
        #expect(manager.scheduledCheckCount == 1)
        #expect(manager.coldLoadCount == 1)
        #expect(manager.lifecycleState(for: id) == .cold)
        #expect(manager.warmSlotCount == 0)
        let next = try #require(coordinator.nextWakeDate(for: id))
        #expect(next.timeIntervalSince(fakeNow) == TimeInterval(
            store.orderedAccounts()[0].checkIntervalSeconds
        ))
    }

    @Test
    func shorterCheckIntervalPullsNextWakeIn() throws {
        let store = try makeDataURLStore(accountCount: 1, policies: [.scheduledCheck])
        var accounts = store.orderedAccounts()
        accounts[0].checkIntervalSeconds = 86_400
        try store.replaceAll(accounts)
        let id = accounts[0].id

        let manager = AccountWebViewManager(accountStore: store)
        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        var fakeNow = Date(timeIntervalSince1970: 10_000)
        coordinator.now = { fakeNow }
        coordinator.syncSchedule()
        #expect(coordinator.nextWakeDate(for: id) == fakeNow.addingTimeInterval(86_400))

        fakeNow = fakeNow.addingTimeInterval(60)
        accounts[0].checkIntervalSeconds = 300
        try store.replaceAll(accounts)
        coordinator.syncSchedule()
        #expect(coordinator.nextWakeDate(for: id) == fakeNow.addingTimeInterval(300))

        accounts[0].checkIntervalSeconds = 3_600
        try store.replaceAll(accounts)
        coordinator.syncSchedule()
        #expect(coordinator.nextWakeDate(for: id) == fakeNow.addingTimeInterval(300))
    }

    @Test
    func scheduledCoordinatorFiresOneDuePerTickByWarmFillOrder() async throws {
        let store = try makeDataURLStore(
            accountCount: 3,
            policies: [.scheduledCheck, .scheduledCheck, .scheduledCheck]
        )
        var accounts = store.orderedAccounts()
        let base = Date(timeIntervalSince1970: 1_000)
        accounts[0].lastSelectedAt = base.addingTimeInterval(100)
        accounts[1].lastSelectedAt = base.addingTimeInterval(500)
        accounts[2].lastSelectedAt = base.addingTimeInterval(200)
        try store.replaceAll(accounts)

        let winnerID = WebViewWarmPool.warmFillOrder(store.orderedAccounts()).first!.id
        #expect(winnerID == accounts[1].id)

        let manager = AccountWebViewManager(accountStore: store)
        let coordinator = ScheduledCheckCoordinator(accountStore: store, webManager: manager)
        let fakeNow = Date(timeIntervalSince1970: 7_000)
        coordinator.now = { fakeNow }
        coordinator.syncSchedule()

        for account in store.orderedAccounts() {
            coordinator.setNextWake(accountID: account.id, at: fakeNow.addingTimeInterval(-1))
        }

        await coordinator.tick()

        #expect(coordinator.checkFireCount == 1)
        #expect(coordinator.lastCheckedAccountID == winnerID)
        #expect(manager.scheduledCheckCount == 1)

        await coordinator.tick()
        #expect(coordinator.checkFireCount == 2)
        #expect(coordinator.lastCheckedAccountID != winnerID)
    }

    @Test
    func memoryProfileAcrossLifecycleStates() async throws {
        // Falsifiable create→evict→create: warmSlotCount must stay capped across K cycles;
        // optional RSS ceiling (generous slack) can fail on monotonic growth.
        let cycleCount = 6
        let store = try makeDataURLStore(accountCount: AccountWebViewManager.maxWarmSlots + 1)
        let manager = AccountWebViewManager(accountStore: store)
        let ids = store.orderedAccounts().map(\.id)
        let maxWarm = AccountWebViewManager.maxWarmSlots

        var createPhaseWarmCounts: [Int] = []
        var postCreateRSS: [Double] = []

        for _ in 0 ..< cycleCount {
            for id in ids {
                manager.select(accountID: id)
                try await waitForActiveLoad(manager)
            }
            let warm = manager.warmSlotCount
            #expect(warm <= maxWarm)
            createPhaseWarmCounts.append(warm)
            postCreateRSS.append(ProcessMemory.residentMegabytes())

            for id in ids {
                manager.removeAccount(id)
            }
            #expect(manager.warmSlotCount == 0)
        }

        #expect(createPhaseWarmCounts.count == cycleCount)
        #expect(createPhaseWarmCounts.allSatisfy { $0 <= maxWarm })
        #expect(createPhaseWarmCounts.max() == createPhaseWarmCounts.min())

        let earlyRSS = postCreateRSS[0]
        let lateRSS = postCreateRSS[cycleCount - 1]
        if earlyRSS > 0, lateRSS >= 0 {
            let slackFactor = 4.0
            let absoluteSlackMB = 100.0
            #expect(lateRSS <= earlyRSS * slackFactor + absoluteSlackMB)
        }
    }

    @Test
    func recoverDeadSlotRecreatesWarmView() async throws {
        let store = try makeDataURLStore(accountCount: 1)
        let manager = AccountWebViewManager(accountStore: store)
        let id = store.orderedAccounts()[0].id

        manager.select(accountID: id)
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 1)

        manager.recoverDeadSlot(accountID: id, reason: "test")
        try await waitForActiveLoad(manager)
        #expect(manager.coldLoadCount == 2)
        #expect(manager.lifecycleState(for: id) == .active)
        #expect(manager.loadState == .loaded)
    }

    private func makeDataURLStore(
        accountCount: Int,
        policies: [AccountKeepAlivePolicy]? = nil,
        idleCoolSeconds: Int = AccountKeepAliveLimits.defaultIdleCoolSeconds
    ) throws -> AccountStore {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)

        let accounts = (0 ..< accountCount).map { index in
            let html = "<html><body><h1>Account \(index)</h1></body></html>"
            let encoded = html.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? html
            let url = URL(string: "data:text/html,\(encoded)")!
            let policy = policies?[index] ?? .smartWarm
            return Account(
                recipeID: RecipeID.custom,
                shortLabel: "T\(index)",
                defaultURL: url,
                sortOrder: index,
                keepAlivePolicy: policy,
                checkIntervalSeconds: 300,
                idleCoolSeconds: idleCoolSeconds
            )
        }
        try store.replaceAll(accounts)
        return store
    }

    private func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000
    }

    private func waitForActiveLoad(
        _ manager: AccountWebViewManager,
        timeout: Duration = .seconds(8)
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            switch manager.loadState {
            case .loaded:
                return
            case .failed(let message):
                Issue.record("WebView load failed: \(message)")
                return
            default:
                try await Task.sleep(for: .milliseconds(50))
            }
        }
        Issue.record("Timed out waiting for WebView load (state: \(manager.loadState))")
    }
}
