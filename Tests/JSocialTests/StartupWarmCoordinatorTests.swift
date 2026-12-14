import Foundation
import Testing
@testable import JSocial

@Suite("StartupWarmCoordinator")
@MainActor
struct StartupWarmCoordinatorTests {
    @Test
    func warmsAllAccountsWithLimitedConcurrency() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try AccountStore(fileURL: dir.appendingPathComponent("accounts.json"))
        let accounts = (0 ..< 3).map { index -> Account in
            let html = "<html><body>A\(index)</body></html>"
            let encoded = html.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? html
            return Account(
                recipeID: RecipeID.custom,
                shortLabel: "A\(index)",
                defaultURL: URL(string: "data:text/html,\(encoded)")!,
                sortOrder: index,
                keepAlivePolicy: .scheduledCheck
            )
        }
        try store.replaceAll(accounts)

        let manager = AccountWebViewManager(accountStore: store)
        let warm = StartupWarmCoordinator(accountStore: store, webManager: manager)
        var prefs = AppPreferences.default
        prefs.startupWarmEnabled = true
        prefs.startupWarmConcurrency = 2
        warm.preferences = { prefs }
        warm.selectedAccountID = { accounts[0].id }

        await warm.run()
        #expect(warm.completedCount == 3)
        // scheduledCheck should not leave background slots after checks
        #expect(manager.warmSlotCount == 0)
    }

    @Test
    func disabledSkipsWork() async throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try AccountStore(fileURL: dir.appendingPathComponent("accounts.json"))
        try store.replaceAll([
            Account(
                recipeID: RecipeID.custom,
                shortLabel: "A",
                defaultURL: URL(string: "https://example.com")!,
                keepAlivePolicy: .scheduledCheck
            )
        ])
        let manager = AccountWebViewManager(accountStore: store)
        let warm = StartupWarmCoordinator(accountStore: store, webManager: manager)
        var prefs = AppPreferences.default
        prefs.startupWarmEnabled = false
        warm.preferences = { prefs }
        await warm.run()
        #expect(warm.completedCount == 0)
        #expect(warm.pinHydratedCount == 0)
    }

    @Test
    func ensureWarmCreatesPinSlotsWithoutProbe() throws {
        let dir = try TestSupport.temporaryDirectory()
        let store = try AccountStore(fileURL: dir.appendingPathComponent("accounts.json"))
        let pinA = Account(
            recipeID: RecipeID.custom,
            shortLabel: "PinA",
            defaultURL: URL(string: "data:text/html,<title>A</title>")!,
            sortOrder: 1,
            keepAlivePolicy: .alwaysWarm
        )
        let pinB = Account(
            recipeID: RecipeID.custom,
            shortLabel: "PinB",
            defaultURL: URL(string: "data:text/html,<title>B</title>")!,
            sortOrder: 2,
            keepAlivePolicy: .alwaysWarm
        )
        try store.replaceAll([pinA, pinB])
        let manager = AccountWebViewManager(accountStore: store)

        #expect(manager.ensureWarm(accountID: pinA.id))
        #expect(manager.ensureWarm(accountID: pinB.id))
        #expect(manager.isWarm(accountID: pinA.id))
        #expect(manager.isWarm(accountID: pinB.id))
        #expect(manager.warmSlotCount == 2)
        // Second call is a no-op (still warm).
        #expect(manager.ensureWarm(accountID: pinA.id))
        #expect(manager.warmSlotCount == 2)
    }

    @Test
    func probeOrderKeepsSelectedNonPinAheadOfSmart() {
        let selected = Account(
            recipeID: RecipeID.custom,
            shortLabel: "Sel",
            defaultURL: URL(string: "https://example.com/s")!,
            sortOrder: 0,
            keepAlivePolicy: .scheduledCheck
        )
        let pin = Account(
            recipeID: RecipeID.custom,
            shortLabel: "Pin",
            defaultURL: URL(string: "https://example.com/p")!,
            sortOrder: 1,
            keepAlivePolicy: .alwaysWarm
        )
        let smart = Account(
            recipeID: RecipeID.custom,
            shortLabel: "Smart",
            defaultURL: URL(string: "https://example.com/m")!,
            sortOrder: 2,
            keepAlivePolicy: .smartWarm
        )
        let ordered = StartupWarmCoordinator.probeOrder(
            accounts: [selected, pin, smart],
            selectedAccountID: selected.id
        )
        #expect(ordered.map(\.shortLabel) == ["Pin", "Sel", "Smart"])

        let checkQueue = ordered.filter { $0.keepAlivePolicy != .alwaysWarm }
        #expect(checkQueue.map(\.shortLabel) == ["Sel", "Smart"])
    }
}
