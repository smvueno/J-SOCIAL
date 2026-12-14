import Foundation
import Testing
@testable import JSocial

@Suite("AccountStore")
@MainActor
struct AccountStoreTests {
    @Test
    func firstLaunchSeedsThreeAccounts() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)

        #expect(store.accounts.count == 3)
        #expect(store.orderedAccounts().map(\.shortLabel) == ["Client A", "Client B", "Bookings"])
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
    }

    @Test
    func secondLaunchDoesNotReseed() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")

        let first = try AccountStore(fileURL: fileURL)
        let originalIDs = first.accounts.map(\.id)

        var mutated = first.accounts[0]
        mutated.shortLabel = "Renamed"
        try first.update(mutated)

        let second = try AccountStore(fileURL: fileURL)
        #expect(second.accounts.map(\.id) == originalIDs)
        #expect(second.accounts[0].shortLabel == "Renamed")
    }

    @Test
    func saveLoadRoundTripPreservesAccounts() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let before = store.orderedAccounts()

        let reloaded = try AccountStore(fileURL: fileURL)
        #expect(reloaded.orderedAccounts().map(\.id) == before.map(\.id))
        #expect(reloaded.orderedAccounts().map(\.shortLabel) == before.map(\.shortLabel))
        #expect(reloaded.orderedAccounts().map(\.profileID) == before.map(\.profileID))
        #expect(reloaded.orderedAccounts().map(\.sortOrder) == before.map(\.sortOrder))
    }

    @Test
    func stableOrderingBySortOrder() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)

        var accounts = store.accounts
        accounts[0].sortOrder = 20
        accounts[1].sortOrder = 10
        accounts[2].sortOrder = 30
        try store.replaceAll(accounts)

        #expect(store.orderedAccounts().map(\.sortOrder) == [10, 20, 30])
    }

    @Test
    func corruptFileRecoversWithSeedAccounts() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        try Data("not-json".utf8).write(to: fileURL)

        let store = try AccountStore(fileURL: fileURL)
        let backups = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("accounts.json.corrupt-") }
        #expect(backups.count == 1)
        #expect(try Data(contentsOf: dir.appendingPathComponent(backups[0])) == Data("not-json".utf8))
        #expect(store.accounts.count == 3)
        #expect(store.accounts.map(\.shortLabel).sorted() == ["Bookings", "Client A", "Client B"])
    }

    @Test
    func missingFileSeedsOnFirstLoad() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("missing.json")
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))

        let store = try AccountStore(fileURL: fileURL)
        #expect(store.accounts.count == 3)
    }

    @Test
    func addAndDeleteAccount() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let originalCount = store.accounts.count

        let added = Account(
            recipeID: RecipeID.gmail,
            shortLabel: "Work",
            defaultURL: RecipeCatalog.shared.recipe(id: RecipeID.gmail).startURL,
            sortOrder: store.nextSortOrder()
        )
        try store.add(added)
        #expect(store.accounts.count == originalCount + 1)
        #expect(store.account(id: added.id)?.title() == "Gmail — Work")

        try store.delete(id: added.id)
        #expect(store.accounts.count == originalCount)
        #expect(store.account(id: added.id) == nil)
    }

    @Test
    func storeDoesNotPersistSecrets() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        _ = try AccountStore(fileURL: fileURL)
        let json = try String(contentsOf: fileURL, encoding: .utf8)
        let forbidden = ["password", "cookie", "secret", "token", "credential"]
        for word in forbidden {
            #expect(!json.lowercased().contains(word))
        }
    }

    @Test
    func reorderAccountsMiddleToEnd() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let before = store.orderedAccounts()
        #expect(before.map(\.shortLabel) == ["Client A", "Client B", "Bookings"])

        // Move middle (index 1) to end → [A, Bookings, B]
        try store.reorderAccounts(fromOffsets: IndexSet(integer: 1), toOffset: 3)

        let after = store.orderedAccounts()
        #expect(after.map(\.shortLabel) == ["Client A", "Bookings", "Client B"])
        #expect(after.map(\.sortOrder) == [0, 1, 2])
        #expect(after.map(\.id) == [before[0].id, before[2].id, before[1].id])
    }

    @Test
    func reorderAccountsEndToStart() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let before = store.orderedAccounts()

        // Move last (index 2) to start → [Bookings, A, B]
        try store.reorderAccounts(fromOffsets: IndexSet(integer: 2), toOffset: 0)

        let after = store.orderedAccounts()
        #expect(after.map(\.shortLabel) == ["Bookings", "Client A", "Client B"])
        #expect(after.map(\.sortOrder) == [0, 1, 2])
        #expect(after.map(\.id) == [before[2].id, before[0].id, before[1].id])
    }

    @Test
    func reorderAccountsNoOpSameIndexSkipsSave() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let before = store.orderedAccounts()
        let beforeIDs = before.map(\.id)
        let beforeOrders = before.map(\.sortOrder)
        let beforeUpdated = before.map(\.updatedAt)

        // Moving index 1 to offset 2 leaves order unchanged (B stays between A and Bookings).
        try store.reorderAccounts(fromOffsets: IndexSet(integer: 1), toOffset: 2)

        let after = store.orderedAccounts()
        #expect(after.map(\.id) == beforeIDs)
        #expect(after.map(\.sortOrder) == beforeOrders)
        #expect(after.map(\.updatedAt) == beforeUpdated)
    }

    @Test
    func reorderAccountsPersistsAfterReload() throws {
        let dir = try TestSupport.temporaryDirectory()
        let fileURL = dir.appendingPathComponent("accounts.json")
        let store = try AccountStore(fileURL: fileURL)
        let before = store.orderedAccounts()

        try store.reorderAccounts(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        let expectedLabels = ["Client B", "Bookings", "Client A"]
        #expect(store.orderedAccounts().map(\.shortLabel) == expectedLabels)
        #expect(store.orderedAccounts().map(\.sortOrder) == [0, 1, 2])

        let reloaded = try AccountStore(fileURL: fileURL)
        #expect(reloaded.orderedAccounts().map(\.shortLabel) == expectedLabels)
        #expect(reloaded.orderedAccounts().map(\.sortOrder) == [0, 1, 2])
        #expect(reloaded.orderedAccounts().map(\.id) == [before[1].id, before[2].id, before[0].id])
    }
}
